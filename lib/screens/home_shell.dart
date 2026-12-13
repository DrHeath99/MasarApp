import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/flow_task.dart';
import '../painters/timer_math.dart';
import '../theme/masar_theme.dart';
import '../widgets/masar_ui.dart';
import '../widgets/smooth_timer_face.dart';
import 'flow_screen.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _bridge = MethodChannel('org.masar.focus/session');

  final _task = TextEditingController();
  final _minutes = TextEditingController(text: '25');
  final _interval = TextEditingController(text: '0');
  final _firstStep = TextEditingController();
  final _sessionResumeNote = TextEditingController();
  final _breakMinutesController = TextEditingController(text: '5');

  Timer? _completionSync;
  Timer? _flowTimer;
  Timer? _breakSnoozeTimer;
  Timer? _fallbackTickTimer;
  DateTime? _breakSnoozeDue;

  List<FlowTask> _flowTasks = [];
  List<SessionRecord> _sessionRecords = [];
  DateTime _flowNow = DateTime.now();

  int _tabIndex = 0;
  bool _fullScreen = false;
  bool _shapeOnly = false;
  final Stopwatch _syncElapsed = Stopwatch();

  int get _liveLeft =>
      _state == 1 ? remainingAt(_left, _syncElapsed.elapsedMilliseconds) : _left;

  bool _loaded = false;
  bool _syncing = false;
  bool _syncAgain = false;
  bool _usingFallbackEngine = false;

  int _state = 0;
  int _left = 0;
  int _total = 0;
  int _visual = 14; // Default to the new Pulse Expansion style
  int _sound = 0;
  int _themeIndex = 0, _visualSpeed = 1, _startTone = 0, _endTone = 1;
  bool _reverseVisual = false, _reduceMotion = false, _haptic = true;
  bool _highContrast = false;
  bool _darkMode = false;
  bool _tick = false;
  bool _focus = false;
  int _focusExitLevel = 0;
  bool _ambientSound = false;
  bool _interruptionActive = false;
  bool _breakPromptShown = false;
  int _breakMinutes = 5;
  int _suggestedMinutes = 0;
  int _suggestionSampleCount = 0;
  int _interruptionCount = 0;
  int _templateWeekday = DateTime.now().weekday;
  String _activeTask = '';
  String _activeFirstStep = '';
  String _activeResumeNote = '';
  bool _consumingWidgetStart = false;
  bool _hasLocalFlowBackup = false;

  @override
  void initState() {
    super.initState();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    _applySystemUiStyle();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initializeHome());
    _flowTimer =
        Timer.periodic(const Duration(seconds: 1), (_) => _refreshFlow());
  }

  void _applySystemUiStyle() {
    final dark = isDarkActive;
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      systemNavigationBarIconBrightness:
          dark ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
    ));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshHomeAfterResume());
      _refreshFlow();
    }
  }

  Future<void> _initializeHome() async {
    await _syncFromEngine();
    await _loadFlowTasks();
    await _consumeWidgetStart();
  }

  Future<void> _refreshHomeAfterResume() async {
    await _syncFromEngine();
    await _loadFlowTasks();
    await _consumeWidgetStart();
    _maybeShowSnoozedBreak();
  }

  Future<void> _refreshLocalFlowBackupStatus() async {
    try {
      final available =
          await _bridge.invokeMethod<bool>('flowBackupAvailable');
      if (mounted) setState(() => _hasLocalFlowBackup = available ?? false);
    } on PlatformException {
      if (mounted) setState(() => _hasLocalFlowBackup = false);
    } on MissingPluginException {
      if (mounted) setState(() => _hasLocalFlowBackup = false);
    }
  }

  Future<void> _loadFlowTasks() async {
    try {
      final raw = await _bridge.invokeMethod<String>('flowList');
      final decoded = jsonDecode(raw ?? '[]');
      if (!mounted || decoded is! List) return;
      final tasks = decoded
          .whereType<Map>()
          .map((e) => FlowTask.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (validFlowTasks(tasks)) setState(() => _flowTasks = tasks);
      await _refreshLocalFlowBackupStatus();
    } on PlatformException {
      if (mounted) _showMessage('تعذر تحميل مهام فلو المحفوظة');
    } on MissingPluginException {
      // Fallback keeps in-memory _flowTasks
    } on FormatException {
      if (mounted) setState(() => _flowTasks = []);
    }
  }

  Future<void> _consumeWidgetStart() async {
    if (_consumingWidgetStart || !mounted) return;
    _consumingWidgetStart = true;
    try {
      final request = await _bridge
          .invokeMapMethod<String, dynamic>('widgetPendingStart');
      if (!mounted || request == null) return;
      final title = request['task'] as String? ?? '';
      final startMinute = request['startMinute'] as int? ?? -1;
      final endMinute = request['endMinute'] as int? ?? -1;
      final now = DateTime.now();
      final minuteOfDay = now.hour * 60 + now.minute;
      FlowTask? currentTask;
      for (final task in _flowTasks) {
        if (task.title == title &&
            task.startMinute == startMinute &&
            task.endMinute == endMinute &&
            minuteOfDay >= task.startMinute &&
            minuteOfDay < task.endMinute) {
          currentTask = task;
          break;
        }
      }
      if (currentTask == null) {
        _showMessage(
            'تغيّرت الخطة أو انتهى وقت المهمة؛ افتح فلو لاختيار المهمة الحالية');
        return;
      }
      final state = await _bridge.invokeMapMethod<String, dynamic>('state');
      if (!mounted) return;
      if ((state?['state'] as int? ?? 0) != 0) {
        _showMessage('هناك جلسة مفتوحة بالفعل؛ لم أستبدلها');
        await _syncFromEngine();
        return;
      }
      final minutes = remainingFlowMinutes(currentTask, minuteOfDay);
      if (minutes < 1) return;
      await _bridge.invokeMethod<void>('start', {
        'task': currentTask.title,
        'minutes': minutes,
        'firstStep': firstIncompleteFlowStep(currentTask),
        'resumeNote': currentTask.resumeNote,
      });
      if (!mounted) return;
      await _syncFromEngine();
      if (mounted) _showMessage('بدأت جلسة فلو: ${currentTask.title}');
    } on PlatformException catch (error) {
      if (mounted) {
        _showMessage('تعذر بدء جلسة فلو: ${error.message ?? 'خطأ غير معروف'}');
      }
    } on MissingPluginException {
      // Ignore on non-Android platforms
    } finally {
      _consumingWidgetStart = false;
    }
  }

  Future<bool> _saveFlowTasks(List<FlowTask> tasks) async {
    try {
      await _bridge.invokeMethod<void>('flowSave',
          {'json': jsonEncode(tasks.map((t) => t.toJson()).toList())});
      if (mounted) setState(() => _flowTasks = [...tasks]);
      await _refreshLocalFlowBackupStatus();
      return true;
    } on PlatformException {
      if (mounted) _showMessage('تعذر حفظ خطة فلو على هذا الجهاز');
      return false;
    } on MissingPluginException {
      if (mounted) setState(() => _flowTasks = [...tasks]);
      return true;
    }
  }

  void _refreshFlow() {
    if (mounted) setState(() => _flowNow = DateTime.now());
  }

  Future<void> _saveWeeklyTemplate(int weekday) async {
    if (_flowTasks.isEmpty) {
      _showMessage('أضف مهمة قبل حفظ القالب');
      return;
    }
    try {
      await _bridge.invokeMethod<void>('flowTemplateSave', {
        'weekday': weekday,
        'json': jsonEncode(_flowTasks.map((t) => t.toJson()).toList()),
      });
      if (mounted) _showMessage('حُفظ قالب ${weekdayNames[weekday - 1]}');
    } on MissingPluginException {
      _showMessage('القوالب تُحفظ محلياً على Android');
    }
  }

  Future<void> _applyWeeklyTemplate(int weekday) async {
    try {
      final raw = await _bridge
          .invokeMethod<String>('flowTemplateLoad', {'weekday': weekday});
      if (raw == null || raw.isEmpty) {
        _showMessage('لا يوجد قالب محفوظ لهذا اليوم');
        return;
      }
      final data = jsonDecode(raw) as List;
      final tasks = data
          .whereType<Map>()
          .map((e) => FlowTask.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (!validFlowTasks(tasks)) {
        _showMessage('القالب غير صالح أو يحتوي على تداخل');
        return;
      }
      await _saveFlowTasks(tasks);
      _showMessage('طُبق قالب ${weekdayNames[weekday - 1]}');
    } on FormatException {
      _showMessage('تعذر قراءة القالب');
    } on MissingPluginException {
      _showMessage('لا يوجد قالب محفوظ');
    }
  }

  Future<void> _importFlowText(String text, {bool fromLocalBackup = false}) async {
    late final List<FlowTask> tasks;
    try {
      tasks = parseFlowImport(text);
    } on FormatException catch (error) {
      _showMessage(error.message.toString());
      return;
    } on Object {
      _showMessage('تعذر استيراد البيانات؛ تحقق من JSON');
      return;
    }
    final stepCount =
        tasks.fold<int>(0, (sum, task) => sum + task.subtasks.length);
    final replace = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
            fromLocalBackup ? 'مراجعة استعادة نسخة فلو' : 'مراجعة استيراد فلو'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(fromLocalBackup
                    ? 'النسخة المحلية تحتوي على ${tasks.length} مهمة و$stepCount خطوة. سيُستبدل الجدول الحالي الذي يحتوي على ${_flowTasks.length} مهمة بعد التأكيد.'
                    : 'الملف يحتوي على ${tasks.length} مهمة و$stepCount خطوة. سيُستبدل الجدول الحالي الذي يحتوي على ${_flowTasks.length} مهمة بعد التأكيد.'),
                if (fromLocalBackup) ...[
                  const SizedBox(height: 10),
                  const Text('معاينة الخطة السابقة',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  ...List<Widget>.generate(tasks.length, (index) {
                    final task = tasks[index];
                    final stepSummary = task.subtasks.isEmpty
                        ? 'بلا خطوات فرعية'
                        : '${task.completedSubtaskCount}/${task.subtasks.length} خطوات مكتملة';
                    return Container(
                      key: ValueKey<String>('flow-restore-preview-task-$index'),
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: softSurfaceColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: outlineColor.withAlpha(55)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(task.title,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                  color: ink, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 3),
                          Text(
                            '${formatFlowMinute(task.startMinute)} – ${formatFlowMinute(task.endMinute)} · $stepSummary',
                            textAlign: TextAlign.right,
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(fromLocalBackup ? 'استعادة النسخة' : 'استبدال الخطة')),
        ],
      ),
    );
    if (replace != true || !mounted) return;
    final previous = [..._flowTasks];
    final saved = await _saveFlowTasks(tasks);
    if (!saved || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(fromLocalBackup
          ? 'استُعيدت الخطة السابقة (${tasks.length} مهمة)'
          : 'تم استيراد ${tasks.length} مهمة إلى فلو'),
      duration: const Duration(seconds: 8),
      action: SnackBarAction(
        label: 'تراجع',
        onPressed: () {
          unawaited(_saveFlowTasks(previous).then<void>((_) {}));
        },
      ),
    ));
  }

  Future<void> _openFlowImport() async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => const FlowImportDialog(),
    );
    if (text != null && mounted) await _importFlowText(text);
  }

  Future<void> _exportFlowFile() async {
    try {
      final json = jsonEncode(_flowTasks.map((task) => task.toJson()).toList());
      final saved =
          await _bridge.invokeMethod<bool>('flowExportFile', {'json': json});
      if (!mounted) return;
      if (saved != true) {
        _showMessage('أُلغي حفظ نسخة فلو');
        return;
      }
      _showMessage('حُفظت نسخة فلو كملف JSON');
    } on PlatformException catch (error) {
      if (mounted) {
        _showMessage('تعذر حفظ نسخة فلو: ${error.message ?? 'خطأ غير معروف'}');
      }
    } on MissingPluginException {
      if (mounted) _showMessage('حفظ الملف متاح على Android فقط');
    }
  }

  Future<void> _restoreLocalFlowBackup() async {
    try {
      final backup = await _bridge.invokeMethod<String>('flowBackupLoad');
      if (!mounted) return;
      if (backup == null) {
        setState(() => _hasLocalFlowBackup = false);
        _showMessage('لا توجد خطة سابقة محفوظة');
        return;
      }
      await _importFlowText(backup, fromLocalBackup: true);
    } on PlatformException catch (error) {
      if (mounted) {
        _showMessage(
            'تعذر استعادة نسخة فلو: ${error.message ?? 'خطأ غير معروف'}');
      }
    } on MissingPluginException {
      if (mounted) _showMessage('استعادة النسخة متاحة على Android فقط');
    }
  }

  Future<void> _importFlowFile() async {
    try {
      final json = await _bridge.invokeMethod<String>('flowImportFile');
      if (json != null && mounted) await _importFlowText(json);
    } on PlatformException catch (error) {
      if (mounted) {
        _showMessage('تعذر فتح ملف فلو: ${error.message ?? 'خطأ غير معروف'}');
      }
    } on MissingPluginException {
      if (mounted) _showMessage('استيراد الملف متاح على Android فقط');
    }
  }

  Future<void> _openReschedule() async {
    final original = [..._flowTasks]
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    if (original.isEmpty) {
      _showMessage('أضف مهامًا إلى فلو أولًا');
      return;
    }
    final choice = await showDialog<(int, int)>(
      context: context,
      builder: (dialogContext) => FlowDelayDialog(tasks: original),
    );
    if (choice == null || !mounted) return;
    late final List<FlowTask> proposed;
    try {
      proposed = proposeFlowReschedule(original, choice.$1, choice.$2);
    } on FormatException catch (error) {
      _showMessage(error.message.toString());
      return;
    }
    final firstChanged = choice.$1;
    final apply = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('راجع الخطة قبل تطبيقها'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                    'ستتأخر ${proposed.length - firstChanged} مهمة بمقدار ${choice.$2} دقيقة. المدد والفواصل والخطوات المكتملة ستبقى محفوظة.'),
                const SizedBox(height: 8),
                ...List<Widget>.generate(proposed.length - firstChanged, (offset) {
                  final index = firstChanged + offset;
                  final before = original[index];
                  final after = proposed[index];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(before.title, textAlign: TextAlign.right),
                    subtitle: Text(
                      'قبل: ${formatFlowMinute(before.startMinute)}–${formatFlowMinute(before.endMinute)}\nبعد: ${formatFlowMinute(after.startMinute)}–${formatFlowMinute(after.endMinute)}',
                      textAlign: TextAlign.right,
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء')),
          FilledButton(
            key: const ValueKey<String>('flow-reschedule-confirm'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تطبيق التعديل'),
          ),
        ],
      ),
    );
    if (apply != true || !mounted) return;
    final saved = await _saveFlowTasks(proposed);
    if (!saved || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('تم تعديل ${proposed.length - firstChanged} مهمة في فلو'),
      duration: const Duration(seconds: 8),
      action: SnackBarAction(
        label: 'تراجع',
        onPressed: () {
          unawaited(_saveFlowTasks(original).then<void>((_) {}));
        },
      ),
    ));
  }

  Future<void> _syncFromEngine() async {
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      final data = await _bridge.invokeMapMethod<String, dynamic>('state');
      if (!mounted || data == null) return;
      _usingFallbackEngine = false;
      final nextState = data['state'] as int? ?? 0;
      final nextLeft = data['left'] as int? ?? 0;
      final nextTotal = data['total'] as int? ?? 0;
      final previousState = _state;
      _syncElapsed
        ..stop()
        ..reset();
      if (nextState == 1) _syncElapsed.start();

      final rawRecords = data['sessionRecords'] as String?;
      final parsedRecords = <SessionRecord>[];
      if (rawRecords != null && rawRecords.isNotEmpty) {
        try {
          final list = jsonDecode(rawRecords);
          if (list is List) {
            for (final item in list.whereType<Map>()) {
              parsedRecords
                  .add(SessionRecord.fromJson(Map<String, dynamic>.from(item)));
            }
          }
        } catch (_) {}
      }

      setState(() {
        _state = nextState;
        _left = nextLeft;
        _total = nextTotal;
        _activeTask = data['task'] as String? ?? '';
        _activeFirstStep = data['firstStep'] as String? ?? '';
        _activeResumeNote = data['resumeNote'] as String? ?? '';
        _interruptionActive = data['interruptionActive'] as bool? ?? false;
        _interruptionCount = data['interruptionCount'] as int? ?? 0;
        _breakMinutes = data['breakMinutes'] as int? ?? _breakMinutes;
        _suggestedMinutes = data['suggestedMinutes'] as int? ?? 0;
        _suggestionSampleCount =
            (data['suggestionSampleCount'] as int? ?? 0).clamp(0, 5).toInt();
        if (rawRecords != null) {
          _sessionRecords = parsedRecords;
        }
        if (!_loaded) {
          _visual = (data['visual'] as int? ?? 14).clamp(0, 19).toInt();
          _sound = (data['sound'] as int? ?? 0).clamp(0, 2).toInt();
          _themeIndex = (data['themeIndex'] as int? ?? 0).clamp(0, 4).toInt();
          _visualSpeed = (data['visualSpeed'] as int? ?? 1).clamp(0, 2).toInt();
          _reverseVisual = data['reverseVisual'] as bool? ?? false;
          _reduceMotion = data['reduceMotion'] as bool? ?? false;
          _startTone = (data['startTone'] as int? ?? 0).clamp(0, 2).toInt();
          _endTone = (data['endTone'] as int? ?? 1).clamp(0, 2).toInt();
          _haptic = data['haptic'] as bool? ?? true;
          _highContrast = data['highContrast'] as bool? ?? false;
          _darkMode = data['darkMode'] as bool? ?? false;
          highContrastSelection.value = _highContrast;
          darkModeSelection.value = _darkMode;
          paletteSelection.value = _themeIndex;
          _applySystemUiStyle();
          _tick = data['tick'] as bool? ?? false;
          _focus = data['focus'] as bool? ?? false;
          _focusExitLevel =
              (data['focusExitLevel'] as int? ?? 0).clamp(0, 2).toInt();
          _ambientSound = data['ambientSound'] as bool? ?? false;
          _task.text = _activeTask;
          _firstStep.text = _activeFirstStep;
          _sessionResumeNote.text = _activeResumeNote;
          _breakMinutesController.text = '$_breakMinutes';
          if (nextTotal > 0) _minutes.text = '${nextTotal ~/ 60000}';
          _interval.text = '${data['interval'] ?? 0}';
        }
        _loaded = true;
      });
      if (nextState != 3 && _breakSnoozeDue != null) _clearBreakSnooze();
      _completionSync?.cancel();
      if (nextState == 3 &&
          previousState != 3 &&
          _activeTask != 'استراحة' &&
          !_breakPromptShown) {
        _breakPromptShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_offerBreak());
        });
      }
      if (nextState == 0) _breakPromptShown = false;
      if (nextState == 1 && nextLeft > 0) {
        _completionSync = Timer(
          Duration(milliseconds: nextLeft + 120),
          _syncFromEngine,
        );
      }
    } on PlatformException {
      if (mounted) setState(() => _loaded = true);
    } on MissingPluginException {
      _usingFallbackEngine = true;
      if (mounted) setState(() => _loaded = true);
    } finally {
      _syncing = false;
      if (_syncAgain && mounted) {
        _syncAgain = false;
        unawaited(_syncFromEngine());
      }
    }
  }

  void _fallbackStart(Map<String, Object> args) {
    final task = args['task'] as String? ?? 'تركيز عميق';
    final mins = args['minutes'] as int? ?? 25;
    final firstStep = args['firstStep'] as String? ?? '';
    final resumeNote = args['resumeNote'] as String? ?? '';
    _fallbackTickTimer?.cancel();
    _syncElapsed
      ..stop()
      ..reset()
      ..start();
    setState(() {
      _state = 1;
      _total = mins * 60000;
      _left = _total;
      _activeTask = task;
      _activeFirstStep = firstStep;
      _activeResumeNote = resumeNote;
      _interruptionActive = false;
      _interruptionCount = 0;
    });
    _fallbackTickTimer = Timer(Duration(milliseconds: _total), () {
      if (!mounted || _state != 1) return;
      _fallbackRecordSession(completed: true);
      setState(() {
        _state = 3;
        _left = 0;
      });
      _syncElapsed.stop();
      if (_activeTask != 'استراحة' && !_breakPromptShown) {
        _breakPromptShown = true;
        unawaited(_offerBreak());
      }
    });
  }

  void _fallbackRecordSession({required bool completed}) {
    if (_total <= 0) return;
    final actualMs = _total - _liveLeft;
    final actualMin = (actualMs / 60000).round().clamp(1, 1440);
    final plannedMin = (_total / 60000).round().clamp(1, 1440);
    setState(() {
      _sessionRecords = [
        ..._sessionRecords,
        SessionRecord(
          task: _activeTask.isEmpty ? 'جلسة تركيز' : _activeTask,
          plannedMinutes: plannedMin,
          actualMinutes: completed ? plannedMin : actualMin,
          completed: completed,
          interruptions: _interruptionCount,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
        ),
      ];
    });
  }

  Future<bool> _invoke(String method, [Map<String, Object>? arguments]) async {
    if (_usingFallbackEngine) {
      return _handleFallbackInvoke(method, arguments);
    }
    try {
      await _bridge.invokeMethod<void>(method, arguments);
      await _syncFromEngine();
      return true;
    } on PlatformException catch (error) {
      if (mounted) _showMessage(error.message ?? 'تعذر تنفيذ العملية');
      return false;
    } on MissingPluginException {
      _usingFallbackEngine = true;
      return _handleFallbackInvoke(method, arguments);
    }
  }

  bool _handleFallbackInvoke(String method, Map<String, Object>? arguments) {
    switch (method) {
      case 'settings':
        return true;
      case 'start':
        _fallbackStart(arguments ?? const {});
        return true;
      case 'pause':
        if (_state == 1) {
          _fallbackTickTimer?.cancel();
          final rem = _liveLeft;
          _syncElapsed.stop();
          setState(() {
            _left = rem;
            _state = 2;
          });
        }
        return true;
      case 'resume':
        if (_state == 2 && _left > 0) {
          _syncElapsed
            ..stop()
            ..reset()
            ..start();
          setState(() => _state = 1);
          _fallbackTickTimer = Timer(Duration(milliseconds: _left), () {
            if (!mounted || _state != 1) return;
            _fallbackRecordSession(completed: true);
            setState(() {
              _state = 3;
              _left = 0;
            });
            _syncElapsed.stop();
            if (_activeTask != 'استراحة' && !_breakPromptShown) {
              _breakPromptShown = true;
              unawaited(_offerBreak());
            }
          });
        }
        return true;
      case 'interruptionStart':
        if (_state == 1) {
          _fallbackTickTimer?.cancel();
          final rem = _liveLeft;
          _syncElapsed.stop();
          setState(() {
            _left = rem;
            _state = 2;
            _interruptionActive = true;
            _interruptionCount++;
          });
        }
        return true;
      case 'interruptionEnd':
        if (_interruptionActive && _state == 2) {
          setState(() => _interruptionActive = false);
          _handleFallbackInvoke('resume', null);
        }
        return true;
      case 'end':
        _fallbackTickTimer?.cancel();
        if (_state == 1 || _state == 2) {
          _fallbackRecordSession(completed: false);
        }
        _syncElapsed.stop();
        setState(() {
          _state = 0;
          _left = 0;
          _total = 0;
          _activeTask = '';
          _activeFirstStep = '';
          _activeResumeNote = '';
          _interruptionActive = false;
        });
        return true;
      default:
        return false;
    }
  }

  Future<bool> _saveSettings() => _invoke('settings', {
        'visual': _visual,
        'sound': _sound,
        'themeIndex': _themeIndex,
        'visualSpeed': _visualSpeed,
        'reverseVisual': _reverseVisual,
        'reduceMotion': _reduceMotion,
        'highContrast': _highContrast,
        'darkMode': _darkMode,
        'startTone': _startTone,
        'endTone': _endTone,
        'haptic': _haptic,
        'tick': _tick,
        'focus': _focus,
        'focusExitLevel': _focusExitLevel,
        'ambientSound': _ambientSound,
        'interval': (int.tryParse(_interval.text) ?? 0).clamp(0, 1440).toInt(),
        'breakMinutes':
            (int.tryParse(_breakMinutesController.text) ?? 5)
                .clamp(0, 180)
                .toInt(),
      });

  Future<bool> _quickStart(int durationMinutes, {String? presetTitle}) async {
    final taskTitle = presetTitle ??
        (_task.text.trim().isNotEmpty ? _task.text.trim() : 'جلسة تركيز');
    _task.text = taskTitle;
    _minutes.text = '$durationMinutes';
    if (!await _saveSettings()) return false;
    _breakPromptShown = false;
    return _invoke('start', {
      'task': taskTitle,
      'minutes': durationMinutes,
      'firstStep': _firstStep.text.trim(),
      'resumeNote': _sessionResumeNote.text.trim(),
    });
  }

  Future<bool> _beginSession() async {
    final task = _task.text.trim().isEmpty ? 'جلسة تركيز' : _task.text.trim();
    final duration = int.tryParse(_minutes.text);
    if (duration == null || duration < 1 || duration > 1440) {
      _showMessage('أدخل مدة بين 1 و1440 دقيقة');
      return false;
    }
    if (!await _saveSettings()) return false;
    _breakPromptShown = false;
    return _invoke('start', {
      'task': task,
      'minutes': duration,
      'firstStep': _firstStep.text.trim(),
      'resumeNote': _sessionResumeNote.text.trim(),
    });
  }

  void _clearBreakSnooze() {
    _breakSnoozeTimer?.cancel();
    _breakSnoozeTimer = null;
    _breakSnoozeDue = null;
  }

  void _scheduleBreakSnooze() {
    _breakSnoozeTimer?.cancel();
    _breakSnoozeDue = flowBreakSnoozeDueAt(DateTime.now());
    _breakSnoozeTimer = Timer(flowBreakSnoozeDelay, _maybeShowSnoozedBreak);
    _showMessage(
        'أُجّل تذكير الاستراحة 5 دقائق داخل التطبيق؛ لن يظهر بعد إغلاقه، ولا يرسل إشعارًا نظاميًا.');
  }

  void _maybeShowSnoozedBreak() {
    final dueAt = _breakSnoozeDue;
    if (dueAt == null) return;
    final appResumed =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    final sessionCompleted = _state == 3 && _activeTask != 'استراحة';
    if (!flowBreakSnoozeIsDue(
      dueAt: dueAt,
      now: DateTime.now(),
      appResumed: appResumed,
      sessionCompleted: sessionCompleted,
    )) return;
    _breakSnoozeTimer = null;
    _breakSnoozeDue = null;
    _breakPromptShown = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _state == 3) unawaited(_offerBreak());
    });
  }

  Future<void> _offerBreak() async {
    if (!mounted) return;
    final now = DateTime.now();
    final suggestion = _breakMinutes > 0
        ? proposeFlowBreak(
            tasks: _flowTasks,
            focusedTaskTitle: _activeTask,
            minuteOfDay: now.hour * 60 + now.minute,
            preferredMinutes: _breakMinutes,
          )
        : null;
    final nextTask = suggestion?.nextTask;
    final message = suggestion == null
        ? 'أحسنت! اكتملت جلسة «${_activeTask.isEmpty ? 'التركيز' : _activeTask}».'
        : nextTask == null
            ? 'أحسنت! هل تريد استراحة اختيارية لمدة ${suggestion.minutes} دقيقة؟'
            : 'أحسنت! هل تريد استراحة لمدة ${suggestion.minutes} دقيقة؟ المهمة التالية «${nextTask.title}» تبدأ الساعة ${formatFlowMinute(nextTask.startMinute)}.';

    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('اكتملت الجلسة'),
        content: Text(message),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, 'skip'),
              child: const Text('إنهاء')),
          if (suggestion != null) ...[
            TextButton(
                onPressed: () => Navigator.pop(context, 'snooze'),
                child: const Text('تأجيل 5 دقائق')),
            FilledButton(
                onPressed: () => Navigator.pop(context, 'start'),
                child: const Text('ابدأ الاستراحة')),
          ],
        ],
      ),
    );
    if (choice == 'snooze' && mounted) {
      _scheduleBreakSnooze();
      return;
    }
    if (choice == 'start' && suggestion != null && mounted) {
      _clearBreakSnooze();
      await _invoke('start', {
        'task': 'استراحة',
        'minutes': suggestion.minutes,
        'firstStep': '',
        'resumeNote': '',
      });
    }
  }

  Future<void> _requestScreenPinning() async {
    final requested = await _invoke('screenPinningStart');
    if (requested && mounted) {
      _showMessage(
          'أُرسل طلب التثبيت إلى Android؛ إن ظهر تأكيد، وافق عليه. لفك التثبيت استخدم طريقة النظام.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _prepareFlowSession(FlowTask task) async {
    final minuteOfDay = _flowNow.hour * 60 + _flowNow.minute;
    _task.text = task.title;
    _minutes.text =
        '${remainingFlowMinutes(task, minuteOfDay).clamp(1, 1440).toInt()}';
    _firstStep.text = firstIncompleteFlowStep(task);
    _sessionResumeNote.text = task.resumeNote;
    setState(() => _tabIndex = 0);
    await _openSetup();
  }

  Future<void> _openSetup() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, updateSheet) => masarSheetFrame(
          context: sheetContext,
          title: 'تهيئة جلسة جديدة',
          subtitle: 'اختر مهمة ومدة مناسبة، أو ابدأ مباشرة',
          children: [
            const SizedBox(height: 18),
            TextField(
              key: const ValueKey<String>('session-task-title'),
              controller: _task,
              textInputAction: TextInputAction.next,
              decoration: masarInputDecoration(
                  'ما الذي تريد إنجازه؟ (اختياري)', Icons.edit_note_rounded),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey<String>('session-first-step'),
              controller: _firstStep,
              textInputAction: TextInputAction.next,
              decoration: masarInputDecoration(
                  'أول خطوة صغيرة', Icons.flag_outlined),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey<String>('session-resume-note'),
              controller: _sessionResumeNote,
              maxLines: 2,
              decoration: masarInputDecoration(
                  'ملاحظة للعودة بعد التوقف', Icons.bookmark_outline_rounded),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey<String>('session-duration-minutes'),
              controller: _minutes,
              keyboardType: TextInputType.number,
              decoration: masarInputDecoration(
                  'المدة بالدقائق', Icons.schedule_rounded),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [15, 25, 50, 90]
                  .map((value) => ActionChip(
                        label: Text('$value دقيقة'),
                        onPressed: () {
                          updateSheet(() => _minutes.text = '$value');
                        },
                      ))
                  .toList(),
            ),
            if (_suggestedMinutes > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ActionChip(
                  avatar: const Icon(Icons.auto_awesome_outlined, size: 17),
                  label: Text(focusSuggestionLabel(
                      _suggestedMinutes, _suggestionSampleCount)),
                  onPressed: () =>
                      updateSheet(() => _minutes.text = '$_suggestedMinutes'),
                ),
              ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final started = await _beginSession();
                  if (started && sheetContext.mounted) {
                    Navigator.of(sheetContext).pop();
                  }
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('ابدأ التركيز'),
                style: FilledButton.styleFrom(
                  backgroundColor: mint,
                  foregroundColor: onMintColor,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _cycleVisualStyle() {
    final ids = timerStyleOptions.map((e) => e.styleId).toList();
    final idx = ids.indexOf(_visual);
    final nextId = ids[(idx + 1) % ids.length];
    setState(() => _visual = nextId);
    unawaited(_saveSettings());
  }

  String get _statusLabel => switch (_state) {
        1 => 'جلسة جارية',
        2 => 'متوقفة مؤقتًا',
        3 => 'اكتملت الجلسة',
        _ => 'جاهز للتركيز',
      };

  Future<bool> _handleBack() async {
    if (!_focus || _state != 1) return true;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('مغادرة جلسة التركيز؟'),
        content: const Text(
            'اختر المتابعة أو الإيقاف والخروج. يبقى الخروج الطارئ متاحًا، ولا يمنع التطبيق أزرار النظام.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'stay'),
              child: const Text('متابعة')),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'pause'),
              child: const Text('إيقاف مؤقت والخروج')),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'exit'),
              child: const Text('خروج')),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'emergency'),
              child: const Text('خروج طارئ الآن')),
        ],
      ),
    );
    if (choice == null || choice == 'stay') return false;
    if (choice == 'emergency') return true;
    if (requiresSecondExitConfirmation(
        level: _focusExitLevel, action: choice)) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('تأكيد مغادرة الجلسة'),
          content: Text(choice == 'pause'
              ? 'سيُوقف المؤقت قبل الخروج.'
              : 'سيبقى المؤقت جاريًا بعد مغادرة الشاشة.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('العودة للجلسة')),
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('تأكيد الخروج')),
          ],
        ),
      );
      if (confirmed != true) return false;
    }
    if (choice == 'pause') await _invoke('pause');
    return true;
  }

  Future<void> _confirmAndLeave() async {
    final leave = await _handleBack();
    if (leave && mounted) {
      await SystemNavigator.pop();
    }
  }

  Widget _header() => Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: ink,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(Icons.hourglass_bottom_rounded, color: mint, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Masar',
                    style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: ink,
                        letterSpacing: .2)),
                Text('مسار هادئ نحو إنجازك',
                    style: TextStyle(fontSize: 12, color: muted)),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: _darkMode ? 'الوضع النهاري' : 'الوضع الليلي',
            onPressed: () {
              setState(() => _darkMode = !_darkMode);
              darkModeSelection.value = _darkMode;
              _applySystemUiStyle();
              unawaited(_saveSettings());
            },
            icon: Icon(_darkMode
                ? Icons.light_mode_rounded
                : Icons.dark_mode_rounded),
            style: IconButton.styleFrom(
                backgroundColor: subtleSurfaceColor, foregroundColor: ink),
          ),
        ],
      );

  Widget _statusPill() => Container(
        key: const ValueKey<String>('timer-status-pill'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
            color: selectedSurfaceColor,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: outlineColor.withAlpha(45))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: mint, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(_statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: ink, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ]),
      );

  Widget _timerPanel(double screenHeight) {
    final h = (screenHeight * .38).clamp(245.0, 340.0).toDouble();
    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: outlineColor.withAlpha(55)),
        boxShadow: [
          BoxShadow(
              color: ink.withAlpha(16),
              blurRadius: 20,
              offset: const Offset(0, 7))
        ],
      ),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 0),
          child: Row(children: [
            Flexible(child: _statusPill()),
            const SizedBox(width: 6),
            Expanded(
              child: ActionChip(
                avatar: Icon(Icons.auto_awesome_rounded, size: 15, color: ink),
                label: Text(
                  styleNameFor(_visual),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: ink),
                ),
                backgroundColor: softSurfaceColor,
                onPressed: _cycleVisualStyle,
              ),
            ),
            IconButton(
              tooltip: _fullScreen ? 'عودة' : 'عرض كامل',
              onPressed: () => setState(() => _fullScreen = !_fullScreen),
              icon: Icon(
                  _fullScreen
                      ? Icons.close_fullscreen_rounded
                      : Icons.open_in_full_rounded,
                  color: ink,
                  size: 20),
              visualDensity: VisualDensity.compact,
            ),
          ]),
        ),
        GestureDetector(
          onTap: _cycleVisualStyle,
          child: SmoothTimerFace(
            leftMilliseconds: _liveLeft,
            totalMilliseconds: _total,
            running: _state == 1,
            visual: _visual,
            shapeHeight: _visual == 10 ? 0 : h,
            visualSpeed: _visualSpeed,
            reverseVisual: _reverseVisual,
            reduceMotion: shouldReduceMotion(
              userPreference: _reduceMotion,
              systemPreference: MediaQuery.of(context).disableAnimations,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
          child: Column(children: [
            Text(
              _activeTask.isEmpty ? 'ابدأ من الشيء الأهم' : _activeTask,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: ink, fontSize: 15, fontWeight: FontWeight.w800),
            ),
            if (_activeFirstStep.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  'الخطوة الآن: $_activeFirstStep',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
            if (_activeResumeNote.isNotEmpty && _state == 2)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  'للعودة: $_activeResumeNote',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _quickStartBar() {
    if (_state == 1 || _state == 2) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: outlineColor.withAlpha(55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('بدء سريع بضغطة واحدة',
              style: TextStyle(
                  color: ink, fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mins in [15, 25, 50, 90])
                FilledButton.tonal(
                  onPressed: () => _quickStart(mins),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        mins == 25 ? selectedSurfaceColor : softSurfaceColor,
                    foregroundColor: ink,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text('$mins د',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _currentFlowBanner() {
    final s = resolveFlow(_flowTasks, _flowNow.hour * 60 + _flowNow.minute);
    if (s.current == null && s.next == null) return const SizedBox.shrink();
    final target = s.current ?? s.next!;
    final isNow = s.current != null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isNow ? selectedSurfaceColor : surfaceColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: isNow ? selectedOutlineColor : outlineColor.withAlpha(55)),
      ),
      child: Row(
        children: [
          Icon(isNow ? Icons.play_circle_filled_rounded : Icons.schedule_rounded,
              color: isNow ? ink : muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isNow ? 'مهمتك الآن في فلو' : 'المهمة التالية في فلو',
                  style: TextStyle(
                      color: muted, fontSize: 11, fontWeight: FontWeight.w700),
                ),
                Text(
                  target.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: ink, fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          if (isNow)
            FilledButton(
              onPressed: () => _prepareFlowSession(target),
              style: FilledButton.styleFrom(
                backgroundColor: mint,
                foregroundColor: onMintColor,
              ),
              child: const Text('ابدأ'),
            )
          else
            TextButton(
              onPressed: () => setState(() => _tabIndex = 1),
              child: const Text('عرض'),
            ),
        ],
      ),
    );
  }

  Widget _expandedTimer() => SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        child: _shapeOnly
            ? GestureDetector(
                key: const ValueKey<String>('shape-only-exit'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _shapeOnly = false),
                child: Semantics(
                  button: true,
                  label: 'اضغط لإظهار عناصر التحكم',
                  child: SmoothTimerFace(
                    leftMilliseconds: _liveLeft,
                    totalMilliseconds: _total,
                    running: _state == 1,
                    visual: _visual,
                    shapeHeight: 0,
                    expanded: true,
                    shapeOnly: true,
                    visualSpeed: _visualSpeed,
                    reverseVisual: _reverseVisual,
                    reduceMotion: shouldReduceMotion(
                      userPreference: _reduceMotion,
                      systemPreference:
                          MediaQuery.of(context).disableAnimations,
                    ),
                  ),
                ),
              )
            : Column(children: [
                Row(children: [
                  Expanded(
                    child: Text('مساحة تركيزك',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w800)),
                  ),
                  IconButton(
                    tooltip: 'تبديل الشكل',
                    onPressed: _cycleVisualStyle,
                    icon: Icon(Icons.auto_awesome_rounded, color: ink),
                  ),
                  IconButton(
                    tooltip: 'الشكل فقط',
                    onPressed: () => setState(() => _shapeOnly = true),
                    icon: Icon(Icons.visibility_off_outlined, color: ink),
                  ),
                  IconButton(
                    tooltip: 'عودة',
                    onPressed: () => setState(() => _fullScreen = false),
                    icon: Icon(Icons.close_fullscreen_rounded, color: ink),
                  ),
                ]),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: SmoothTimerFace(
                      leftMilliseconds: _liveLeft,
                      totalMilliseconds: _total,
                      running: _state == 1,
                      visual: _visual,
                      shapeHeight: 0,
                      expanded: true,
                      visualSpeed: _visualSpeed,
                      reverseVisual: _reverseVisual,
                      reduceMotion: shouldReduceMotion(
                        userPreference: _reduceMotion,
                        systemPreference:
                            MediaQuery.of(context).disableAnimations,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _controls(),
              ]),
      );

  Widget _controls() {
    if (_state == 0 || _state == 3) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _openSetup,
          icon: const Icon(Icons.tune_rounded),
          label: const Text('تخصيص جلسة بمهمة وخطوة'),
          style: FilledButton.styleFrom(
            backgroundColor: mint,
            foregroundColor: onMintColor,
            padding: const EdgeInsets.symmetric(vertical: 14),
            textStyle:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
          ),
        ),
      );
    }
    final pause = FilledButton.icon(
      onPressed: () => _invoke(_state == 1 ? 'pause' : 'resume'),
      icon: Icon(_state == 1 ? Icons.pause_rounded : Icons.play_arrow_rounded),
      label: Text(_state == 1 ? 'إيقاف مؤقت' : 'استئناف'),
      style: FilledButton.styleFrom(
        backgroundColor: mint,
        foregroundColor: onMintColor,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    );
    final finish = OutlinedButton.icon(
      onPressed: () => _invoke('end'),
      icon: const Icon(Icons.stop_rounded),
      label: const Text('إنهاء'),
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        side: BorderSide(color: outlineColor.withAlpha(150)),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
    final interrupt = OutlinedButton.icon(
      onPressed: () =>
          _invoke(_interruptionActive ? 'interruptionEnd' : 'interruptionStart'),
      icon: Icon(
          _interruptionActive ? Icons.replay_rounded : Icons.free_breakfast_outlined),
      label: Text(_interruptionActive ? 'العودة للتركيز' : 'سجّل مقاطعة'),
    );
    if (_interruptionActive) {
      return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            interrupt,
            const SizedBox(height: 8),
            finish,
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text('مقاطعات مسجلة: $_interruptionCount',
                  style: TextStyle(color: muted, fontSize: 11)),
            ),
          ]);
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(child: pause),
        const SizedBox(width: 10),
        Expanded(child: finish),
      ]),
      const SizedBox(height: 6),
      interrupt,
    ]);
  }

  Widget _buildFocusTab(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
        children: [
          _timerPanel(MediaQuery.sizeOf(context).height),
          const SizedBox(height: 12),
          _quickStartBar(),
          const SizedBox(height: 12),
          _currentFlowBanner(),
          const SizedBox(height: 12),
          _controls(),
        ],
      );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge(
            [paletteSelection, highContrastSelection, darkModeSelection]),
        builder: (context, _) => _buildScreen(context),
      );

  Widget _buildScreen(BuildContext context) => PopScope(
        canPop: !_fullScreen && (!_focus || _state != 1),
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) {
            if (_shapeOnly) {
              setState(() => _shapeOnly = false);
            } else if (_fullScreen) {
              setState(() => _fullScreen = false);
            } else {
              unawaited(_confirmAndLeave());
            }
          }
        },
        child: Scaffold(
          extendBody: _fullScreen,
          body: AnimatedSwitcher(
            key: const ValueKey<String>('screen-transition'),
            duration: accessibleMotionDuration(
              const Duration(milliseconds: 220),
              userPreference: _reduceMotion,
              systemPreference: MediaQuery.of(context).disableAnimations,
            ),
            child: KeyedSubtree(
              key: ValueKey<String>(_fullScreen ? 'full-screen' : 'home'),
              child: _fullScreen
                  ? _expandedTimer()
                  : SafeArea(
                      bottom: false,
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
                            child: _header(),
                          ),
                          Expanded(
                            child: IndexedStack(
                              index: _tabIndex,
                              children: [
                                _buildFocusTab(context),
                                FlowScreen(
                                  tasks: _flowTasks,
                                  flowNow: _flowNow,
                                  hasLocalBackup: _hasLocalFlowBackup,
                                  templateWeekday: _templateWeekday,
                                  onSaveTasks: _saveFlowTasks,
                                  onPrepareSession: _prepareFlowSession,
                                  onSaveTemplate: _saveWeeklyTemplate,
                                  onApplyTemplate: _applyWeeklyTemplate,
                                  onTemplateWeekdayChanged: (v) =>
                                      setState(() => _templateWeekday = v),
                                  onOpenReschedule: _openReschedule,
                                  onOpenImport: _openFlowImport,
                                  onExportFile: _exportFlowFile,
                                  onImportFile: _importFlowFile,
                                  onRestoreBackup: _restoreLocalFlowBackup,
                                  onShowMessage: _showMessage,
                                ),
                                StatsScreen(
                                  records: _sessionRecords,
                                  onClearHistory: () {
                                    setState(() => _sessionRecords = []);
                                    unawaited(_invoke('clearSessionHistory'));
                                  },
                                ),
                                SettingsScreen(
                                  visual: _visual,
                                  sound: _sound,
                                  themeIndex: _themeIndex,
                                  visualSpeed: _visualSpeed,
                                  startTone: _startTone,
                                  endTone: _endTone,
                                  reverseVisual: _reverseVisual,
                                  reduceMotion: _reduceMotion,
                                  highContrast: _highContrast,
                                  darkMode: _darkMode,
                                  haptic: _haptic,
                                  tick: _tick,
                                  focus: _focus,
                                  focusExitLevel: _focusExitLevel,
                                  ambientSound: _ambientSound,
                                  intervalController: _interval,
                                  breakMinutesController:
                                      _breakMinutesController,
                                  onVisualChanged: (v) {
                                    setState(() => _visual = v);
                                    unawaited(_saveSettings());
                                  },
                                  onSoundChanged: (v) {
                                    setState(() => _sound = v);
                                    unawaited(_saveSettings());
                                  },
                                  onThemeChanged: (v) {
                                    setState(() => _themeIndex = v);
                                    paletteSelection.value = v;
                                    unawaited(_saveSettings());
                                  },
                                  onVisualSpeedChanged: (v) {
                                    setState(() => _visualSpeed = v);
                                    unawaited(_saveSettings());
                                  },
                                  onStartToneChanged: (v) {
                                    setState(() => _startTone = v);
                                    unawaited(_saveSettings());
                                  },
                                  onEndToneChanged: (v) {
                                    setState(() => _endTone = v);
                                    unawaited(_saveSettings());
                                  },
                                  onReverseVisualChanged: (v) {
                                    setState(() => _reverseVisual = v);
                                    unawaited(_saveSettings());
                                  },
                                  onReduceMotionChanged: (v) {
                                    setState(() => _reduceMotion = v);
                                    unawaited(_saveSettings());
                                  },
                                  onHighContrastChanged: (v) {
                                    setState(() => _highContrast = v);
                                    highContrastSelection.value = v;
                                    _applySystemUiStyle();
                                    unawaited(_saveSettings());
                                  },
                                  onDarkModeChanged: (v) {
                                    setState(() => _darkMode = v);
                                    darkModeSelection.value = v;
                                    _applySystemUiStyle();
                                    unawaited(_saveSettings());
                                  },
                                  onHapticChanged: (v) {
                                    setState(() => _haptic = v);
                                    unawaited(_saveSettings());
                                  },
                                  onTickChanged: (v) {
                                    setState(() => _tick = v);
                                    unawaited(_saveSettings());
                                  },
                                  onFocusChanged: (v) {
                                    setState(() => _focus = v);
                                    unawaited(_saveSettings());
                                  },
                                  onFocusExitLevelChanged: (v) {
                                    setState(() => _focusExitLevel = v);
                                    unawaited(_saveSettings());
                                  },
                                  onAmbientSoundChanged: (v) {
                                    setState(() => _ambientSound = v);
                                    unawaited(_saveSettings());
                                  },
                                  onSaveSettings: () {
                                    unawaited(_saveSettings());
                                    _showMessage('تم حفظ الإعدادات');
                                  },
                                  onRequestScreenPinning: _requestScreenPinning,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          bottomNavigationBar: _fullScreen
              ? null
              : NavigationBar(
                  selectedIndex: _tabIndex,
                  backgroundColor: surfaceColor,
                  indicatorColor: selectedSurfaceColor,
                  onDestinationSelected: (idx) =>
                      setState(() => _tabIndex = idx),
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.timer_outlined),
                      selectedIcon: Icon(Icons.timer_rounded),
                      label: 'التركيز',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.view_timeline_outlined),
                      selectedIcon: Icon(Icons.view_timeline_rounded),
                      label: 'فلو',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.insights_outlined),
                      selectedIcon: Icon(Icons.insights_rounded),
                      label: 'الإنجاز',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.tune_outlined),
                      selectedIcon: Icon(Icons.tune_rounded),
                      label: 'الإعدادات',
                    ),
                  ],
                ),
        ),
      );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _completionSync?.cancel();
    _flowTimer?.cancel();
    _fallbackTickTimer?.cancel();
    _clearBreakSnooze();
    _task.dispose();
    _minutes.dispose();
    _interval.dispose();
    _firstStep.dispose();
    _sessionResumeNote.dispose();
    _breakMinutesController.dispose();
    super.dispose();
  }
}
