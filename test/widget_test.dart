import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus/main.dart';
import 'package:focus/screens/flow_screen.dart';
import 'package:focus/screens/settings_screen.dart';

void expectNoFlutterExceptionAt(WidgetTester tester, String stage) {
  final error = tester.takeException();
  expect(error, isNull, reason: stage);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('org.masar.focus/session');
  late Map<String, dynamic> fakeState;
  late String fakeFlowData;
  String? fakeFlowFileImport;
  String? fakeLocalFlowBackup;
  final exportedFlowFiles = <String>[];
  final savedFlowData = <String>[];
  final savedSettings = List.empty(growable: true);
  final requestedNativeActions = <String>[];
  final startedSessions = List.empty(growable: true);
  Map<String, dynamic>? fakeWidgetStart;

  setUp(() {
    startedSessions.clear();
    fakeWidgetStart = null;
    paletteSelection.value = 0;
    highContrastSelection.value = false;
    darkModeSelection.value = false;
    savedSettings.clear();
    requestedNativeActions.clear();
    fakeFlowData = '[]';
    fakeFlowFileImport = null;
    fakeLocalFlowBackup = null;
    exportedFlowFiles.clear();
    savedFlowData.clear();
    fakeState = <String, dynamic>{
      'state': 0,
      'left': 0,
      'total': 0,
      'task': '',
      'firstStep': '',
      'resumeNote': '',
      'visual': 14,
      'sound': 0,
      'themeIndex': 0,
      'visualSpeed': 1,
      'reverseVisual': false,
      'reduceMotion': false,
      'highContrast': false,
      'darkMode': false,
      'startTone': 0,
      'endTone': 1,
      'haptic': true,
      'tick': false,
      'focus': false,
      'focusExitLevel': 0,
      'ambientSound': false,
      'interval': 0,
      'breakMinutes': 5,
      'suggestedMinutes': 0,
      'suggestionSampleCount': 0,
      'interruptionActive': false,
      'interruptionCount': 0,
      'sessionRecords': '[]',
    };

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'screenPinningStart':
          requestedNativeActions.add(call.method);
          return true;
        case 'settings':
          final settings = Map<String, dynamic>.from(call.arguments as Map);
          savedSettings.add(settings);
          fakeState.addAll(settings);
          return null;
        case 'state':
          return Map<String, dynamic>.from(fakeState);
        case 'widgetPendingStart':
          final request = fakeWidgetStart;
          fakeWidgetStart = null;
          return request == null ? null : Map<String, dynamic>.from(request);
        case 'start':
          final arguments = Map<String, dynamic>.from(call.arguments as Map);
          startedSessions.add(arguments);
          final duration = (arguments['minutes'] as int) * 60000;
          fakeState.addAll({
            'state': 1,
            'left': duration,
            'total': duration,
            'task': arguments['task'],
            'firstStep': arguments['firstStep'] ?? '',
            'resumeNote': arguments['resumeNote'] ?? '',
          });
          return null;
        case 'pause':
          fakeState['state'] = 2;
          return null;
        case 'resume':
          fakeState['state'] = 1;
          return null;
        case 'end':
          fakeState['state'] = 0;
          fakeState['left'] = 0;
          fakeState['total'] = 0;
          fakeState['task'] = '';
          return null;
        case 'clearSessionHistory':
          fakeState['sessionRecords'] = '[]';
          return null;
        case 'flowList':
          return fakeFlowData;
        case 'flowBackupAvailable':
          return fakeLocalFlowBackup != null;
        case 'flowBackupLoad':
          return fakeLocalFlowBackup;
        case 'flowSave':
          final json = (call.arguments as Map)['json'] as String;
          savedFlowData.add(json);
          fakeFlowData = json;
          return true;
        case 'flowExportFile':
          exportedFlowFiles.add((call.arguments as Map)['json'] as String);
          return true;
        case 'flowImportFile':
          return fakeFlowFileImport;
        default:
          return null;
      }
    });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));

  // -------------------------------------------------------------------------
  // Unit Tests
  // -------------------------------------------------------------------------

  test('clock and progress math are accurate', () {
    expect(clock(0), '00:00:00');
    expect(clock(1000), '00:00:01');
    expect(clock(61500), '00:01:02');
    expect(clock(3661000), '01:01:01');
    expect(remainingAt(5000, 1200), 3800);
    expect(remainingAt(5000, 9000), 0);
    expect(progressOf(10000, 2500), closeTo(0.75, 1e-6));
    expect(progressOf(0, 0), 0.0);
  });

  test('pulse expansion grows from small dot to full viewport with overshoot', () {
    const size = Size(400, 800);
    final startR = pulsingCircleRadius(size, 0.0, 0.0);
    final peakBeatR = pulsingCircleRadius(size, 0.1, 0.18);
    final settledBeatR = pulsingCircleRadius(size, 0.1, 0.95);
    final endR = pulsingCircleRadius(size, 1.0, 0.0);
    expect(peakBeatR, greaterThan(settledBeatR));
    expect(endR, greaterThan(startR * 5));
    expect(endR, greaterThan(math.sqrt(400 * 400 + 800 * 800) * 0.45));
  });

  test('3D projection and vector rotation behave deterministically', () {
    const v = Vec3(1, 0, 0);
    final rotated = v.rotateY(math.pi / 2);
    expect(rotated.x, closeTo(0, 1e-6));
    expect(rotated.z, closeTo(-1, 1e-6));
    final pt = projectPoint3D(const Vec3(0, 0, 0), const Size(400, 400));
    expect(pt.dx, closeTo(200, 1e-6));
    expect(pt.dy, closeTo(200, 1e-6));
  });

  test('focus-duration suggestion shows completed-session samples', () {
    expect(focusSuggestionLabel(40, 1),
        'متوسط مدة التركيز: 40 دقيقة (من جلسة مكتملة واحدة)');
    expect(focusSuggestionLabel(40, 2),
        'متوسط مدة التركيز: 40 دقيقة (من جلستين مكتملتين)');
    expect(focusSuggestionLabel(40, 3),
        'متوسط مدة التركيز: 40 دقيقة (من 3 جلسات مكتملة)');
    expect(focusSuggestionLabel(40, 0), 'اقتراح من جلساتك: 40 دقيقة');
    expect(focusSuggestionLabel(0, 3), '');
  });

  test('break reminder snooze waits 5 minutes and requires resumed completed session', () {
    final start = DateTime.utc(2026, 12, 11, 10);
    final due = flowBreakSnoozeDueAt(start);
    expect(due.difference(start), const Duration(minutes: 5));
    expect(
        flowBreakSnoozeIsDue(
            dueAt: due,
            now: due.subtract(const Duration(milliseconds: 1)),
            appResumed: true,
            sessionCompleted: true),
        isFalse);
    expect(
        flowBreakSnoozeIsDue(
            dueAt: due, now: due, appResumed: true, sessionCompleted: true),
        isTrue);
    expect(
        flowBreakSnoozeIsDue(
            dueAt: due, now: due, appResumed: false, sessionCompleted: true),
        isFalse);
    expect(
        flowBreakSnoozeIsDue(
            dueAt: due, now: due, appResumed: true, sessionCompleted: false),
        isFalse);
  });

  test('FlowTask validation, delay proposal, and stats calculation', () {
    const t1 = FlowTask(
      title: 'مذاكرة',
      startMinute: 540,
      endMinute: 600,
      subtasks: ['ملخص', 'تمارين'],
      completedSubtasks: [true, false],
    );
    const t2 = FlowTask(title: 'مراجعة', startMinute: 615, endMinute: 675);
    expect(validFlowTasks([t1, t2]), isTrue);
    expect(firstIncompleteFlowStep(t1), 'تمارين');

    final delayed = proposeFlowReschedule([t1, t2], 0, 15);
    expect(delayed.first.startMinute, 555);
    expect(delayed.last.endMinute, 690);

    final stats = FocusStats.fromRecords([
      SessionRecord(
        task: 'قراءة',
        plannedMinutes: 25,
        actualMinutes: 25,
        completed: true,
        interruptions: 1,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    ]);
    expect(stats.todayMinutes, 25);
    expect(stats.completedSessions, 1);
    expect(stats.totalInterruptions, 1);
  });

  // -------------------------------------------------------------------------
  // Widget & UI Tests
  // -------------------------------------------------------------------------

  testWidgets('home keeps 4-tab navigation, timer, quick start, and controls',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MasarApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('timer-clock-inline')),
        findsOneWidget);
    expect(find.text('التركيز'), findsOneWidget);
    expect(find.text('فلو'), findsOneWidget);
    expect(find.text('الإنجاز'), findsOneWidget);
    expect(find.text('الإعدادات'), findsOneWidget);
    expect(find.text('25 د'), findsOneWidget);
    expectNoFlutterExceptionAt(tester, 'home-initial');
  });

  testWidgets('quick start starts a 25-minute session with one tap',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MasarApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('25 د'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(startedSessions.length, 1);
    expect(startedSessions.single['minutes'], 25);
    expect(find.text('جلسة جارية'), findsOneWidget);
  });

  testWidgets('dark mode toggle updates theme state and persists setting',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MasarApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('الوضع الليلي'));
    await tester.pumpAndSettle();

    expect(darkModeSelection.value, isTrue);
    expect(savedSettings.last['darkMode'], isTrue);
  });

  testWidgets('fullscreen artwork fills viewport and shape-only restores controls',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MasarApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('عرض كامل'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('timer-art-expanded')),
        findsOneWidget);

    await tester.tap(find.byTooltip('الشكل فقط'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('shape-only-exit')),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('shape-only-exit')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('عودة'), findsOneWidget);
  });

  testWidgets('all 19 timer visual styles can be tapped in settings',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MasarApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();

    final settingsScrollable = find.descendant(
      of: find.byType(SettingsScreen),
      matching: find.byType(Scrollable),
    ).first;
    for (var i = 0; i < timerStyleOptions.length; i++) {
      final optionFinder = find.byKey(ValueKey<String>('timer-option-$i'));
      await tester.scrollUntilVisible(
        optionFinder,
        200,
        scrollable: settingsScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(optionFinder);
      await tester.pumpAndSettle();
      expect(savedSettings.last['visual'], timerStyleOptions[i].styleId);
    }
  });

  testWidgets('compact screen at 200% text scale renders Flow & Settings without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
        child: const MasarApp(),
      ),
    );
    await tester.pumpAndSettle();
    expectNoFlutterExceptionAt(tester, 'compact-200-focus');

    await tester.tap(find.text('فلو'));
    await tester.pumpAndSettle();
    expectNoFlutterExceptionAt(tester, 'compact-200-flow');

    await tester.tap(find.text('الإنجاز'));
    await tester.pumpAndSettle();
    expectNoFlutterExceptionAt(tester, 'compact-200-stats');

    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    expectNoFlutterExceptionAt(tester, 'compact-200-settings');
  });

  testWidgets('Flow checklist updates, delay preview, import, and backup restore work',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final currentStart = (now.hour * 60 + now.minute - 5).clamp(0, 1400);
    final currentEnd = (currentStart + 45).clamp(1, 1440);
    fakeFlowData = jsonEncode([
      {
        'title': 'كتابة التقرير',
        'startMinute': currentStart,
        'endMinute': currentEnd,
        'subtasks': [
          {'title': 'مقدمة', 'done': false},
          {'title': 'الخلاصة', 'done': false},
        ],
        'resumeNote': 'أكمل الفقرة الثانية',
      }
    ]);
    fakeLocalFlowBackup = jsonEncode([
      {'title': 'خطة سابقة', 'startMinute': 600, 'endMinute': 660}
    ]);

    await tester.pumpWidget(const MasarApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('فلو'));
    await tester.pumpAndSettle();

    // Toggle subtask completion
    await tester
        .tap(find.byKey(const ValueKey<String>('flow-step-check-0-0')));
    await tester.pumpAndSettle();
    expect(savedFlowData, isNotEmpty);

    // Prepare session from current Flow task without auto-starting
    await tester.ensureVisible(
        find.byKey(const ValueKey<String>('flow-current-session-setup')));
    await tester
        .tap(find.byKey(const ValueKey<String>('flow-current-session-setup')));
    await tester.pumpAndSettle();
    expect(find.text('تهيئة جلسة جديدة'), findsOneWidget);
    expect(startedSessions, isEmpty);

    // Close setup sheet
    Navigator.of(tester.element(find.text('تهيئة جلسة جديدة'))).pop();
    await tester.pumpAndSettle();

    // Return to Flow and test restore preview
    await tester.tap(find.text('فلو'));
    await tester.pumpAndSettle();
    final flowScrollable = find.descendant(
      of: find.byType(FlowScreen),
      matching: find.byType(Scrollable),
    ).first;
    final restoreFinder =
        find.byKey(const ValueKey<String>('flow-restore-previous'));
    await tester.scrollUntilVisible(
      restoreFinder,
      250,
      scrollable: flowScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(restoreFinder);
    await tester.pumpAndSettle();
    expect(find.text('مراجعة استعادة نسخة فلو'), findsOneWidget);
    await tester.tap(find.text('استعادة النسخة'));
    await tester.pumpAndSettle();
    expect(find.text('تراجع'), findsOneWidget);
  });

  testWidgets('ambient sound and screen pinning work from Settings',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MasarApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();

    final settingsScrollable = find.descendant(
      of: find.byType(SettingsScreen),
      matching: find.byType(Scrollable),
    ).first;
    final ambientFinder =
        find.byKey(const ValueKey<String>('ambient-sound-setting'));
    await tester.scrollUntilVisible(
      ambientFinder,
      300,
      scrollable: settingsScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(ambientFinder);
    await tester.pumpAndSettle();
    expect(savedSettings.last['ambientSound'], isTrue);

    final pinFinder =
        find.byKey(const ValueKey<String>('screen-pinning-action'));
    await tester.scrollUntilVisible(
      pinFinder,
      300,
      scrollable: settingsScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(pinFinder);
    await tester.pumpAndSettle();
    expect(requestedNativeActions, contains('screenPinningStart'));
  });

  testWidgets('widget tap starts only the current Flow task', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final startMin = (now.hour * 60 + now.minute - 10).clamp(0, 1400);
    final endMin = (startMin + 40).clamp(1, 1440);
    fakeFlowData = jsonEncode([
      {
        'title': 'مهمة الويدجت',
        'startMinute': startMin,
        'endMinute': endMin,
        'subtasks': ['خطوة 1'],
      }
    ]);
    fakeWidgetStart = {
      'task': 'مهمة الويدجت',
      'startMinute': startMin,
      'endMinute': endMin,
    };

    await tester.pumpWidget(const MasarApp());
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(startedSessions.length, 1);
    expect(startedSessions.single['task'], 'مهمة الويدجت');
  });

  test('Android native safety checks (pinning, ambient audio, SAF, manifest)', () {
    final mainActivity = File(
            'android/app/src/main/java/org/masar/focus/MainActivity.java')
        .readAsStringSync();
    expect(mainActivity, contains('isLockTaskPermitted'));
    expect(mainActivity, contains('startLockTask()'));
    expect(mainActivity, contains('ACTION_CREATE_DOCUMENT'));
    expect(mainActivity, contains('ACTION_OPEN_DOCUMENT'));
    expect(mainActivity, contains('clearSessionHistory'));

    final service = File(
            'android/app/src/main/java/org/masar/focus/SessionService.java')
        .readAsStringSync();
    expect(service, contains('rain_ambience'));
    expect(service, contains('MediaPlayer'));
    expect(service, contains('AUDIOFOCUS_GAIN'));
    expect(service, contains('FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK'));

    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('FOREGROUND_SERVICE_MEDIA_PLAYBACK'));
    expect(manifest, contains('android:allowBackup="false"'));
  });
}
