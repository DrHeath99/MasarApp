import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('org.masar.focus/session');
  late Map<String, dynamic> fakeState;
  late String fakeFlowData;
  late String? fakeFlowBackup;
  late List> startedSessions;
  late List> savedSettings;
  late Map<String, dynamic>? fakeWidgetStart;
  late bool screenPinningCalled;

  setUp(() {
    fakeState = {
      'state': 0,
      'left': 0,
      'total': 0,
      'task': '',
      'firstStep': '',
      'resumeNote': '',
      'interruptionActive': false,
      'interruptionCount': 0,
      'breakMinutes': 5,
      'suggestedMinutes': 0,
      'suggestionSampleCount': 0,
      'visual': 14,
      'themeIndex': 0,
      'visualSpeed': 1,
      'reverseVisual': false,
      'reduceMotion': false,
      'highContrast': false,
      'darkMode': false,
      'startTone': 0,
      'endTone': 1,
      'haptic': true,
      'sound': 0,
      'tick': false,
      'focus': false,
      'focusExitLevel': 0,
      'ambientSound': false,
      'interval': 0,
      'sessionRecords': '[]',
    };
    fakeFlowData = '[]';
    fakeFlowBackup = null;
    startedSessions = [];
    savedSettings = [];
    fakeWidgetStart = null;
    screenPinningCalled = false;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'state':
          return Map<String, dynamic>.from(fakeState);
        case 'flowList':
          return fakeFlowData;
        case 'flowBackupAvailable':
          return fakeFlowBackup != null;
        case 'flowBackupLoad':
          return fakeFlowBackup;
        case 'flowSave':
          final args = Map<String, dynamic>.from(call.arguments as Map);
          final next = args['json'] as String;
          if (fakeFlowData != next) fakeFlowBackup = fakeFlowData;
          fakeFlowData = next;
          return true;
        case 'flowExportFile':
          return true;
        case 'flowImportFile':
          return fakeFlowBackup;
        case 'widgetPendingStart':
          final req = fakeWidgetStart;
          fakeWidgetStart = null;
          return req;
        case 'settings':
          final args = Map<String, dynamic>.from(call.arguments as Map);
          savedSettings.add(args);
          fakeState.addAll(args);
          return null;
        case 'start':
          final args = Map<String, dynamic>.from(call.arguments as Map);
          startedSessions.add(args);
          fakeState['state'] = 1;
          fakeState['task'] = args['task'];
          fakeState['firstStep'] = args['firstStep'] ?? '';
          fakeState['resumeNote'] = args['resumeNote'] ?? '';
          fakeState['total'] = (args['minutes'] as int) * 60000;
          fakeState['left'] = fakeState['total'];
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
          return null;
        case 'screenPinningStart':
          screenPinningCalled = true;
          return true;
        case 'clearSessionHistory':
          fakeState['sessionRecords'] = '[]';
          return null;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    paletteSelection.value = 0;
    highContrastSelection.value = false;
    darkModeSelection.value = false;
  });

  test('focus-duration suggestion shows the number of completed-session samples', () {
    expect(focusSuggestionLabel(40, 1),
        'متوسط مدة التركيز: 40 دقيقة (من جلسة مكتملة واحدة)');
    expect(focusSuggestionLabel(40, 2),
        'متوسط مدة التركيز: 40 دقيقة (من جلستين مكتملتين)');
    expect(focusSuggestionLabel(40, 3),
        'متوسط مدة التركيز: 40 دقيقة (من 3 جلسات مكتملة)');
    expect(focusSuggestionLabel(40, 0), 'اقتراح من جلساتك: 40 دقيقة');
    expect(focusSuggestionLabel(0, 3), '');
  });

  test('clock and progress boundaries', () {
    expect(clock(0), '00:00:00');
    expect(clock(1), '00:00:01');
    expect(clock(60000), '00:01:00');
    expect(progressOf(0, 0), 0.0);
    expect(progressOf(1000, 500), 0.5);
    expect(progressOf(1000, 0), 1.0);
  });

  test('pulse expansion overshoots and grows to fill viewport', () {
    const size = Size(300, 300);
    final atRest = pulsingCircleRadius(size, 0.2, 0.0);
    final atPeak = pulsingCircleRadius(size, 0.2, 0.18);
    expect(atPeak, greaterThan(atRest));
    final atEnd = pulsingCircleRadius(size, 1.0, 0.0);
    expect(atEnd, greaterThan(size.width * 0.5));
  });

  test('FlowTask serialization and validation work cleanly', () {
    const t = FlowTask(
      title: 'مراجعة',
      startMinute: 60,
      endMinute: 120,
      subtasks: ['أ', 'ب'],
      completedSubtasks: [true, false],
      resumeNote: 'صفحة 10',
    );
    final parsed = FlowTask.fromJson(t.toJson());
    expect(parsed.title, 'مراجعة');
    expect(parsed.completedSubtaskCount, 1);
    expect(validFlowTasks([parsed]), isTrue);
  });

  test('Flow delay proposals shift selected and later tasks', () {
    const tasks = [
      FlowTask(title: 'أولى', startMinute: 60, endMinute: 120),
      FlowTask(title: 'ثانية', startMinute: 150, endMinute: 210),
    ];
    final shifted = proposeFlowReschedule(tasks, 1, 30);
    expect(shifted[0].startMinute, 60);
    expect(shifted[1].startMinute, 180);
    expect(shifted[1].endMinute, 240);
  });

  test('focus exit levels escalate confirmation while emergency exit stays available', () {
    expect(requiresSecondExitConfirmation(level: 0, action: 'exit'), isFalse);
    expect(requiresSecondExitConfirmation(level: 1, action: 'exit'), isTrue);
    expect(requiresSecondExitConfirmation(level: 2, action: 'pause'), isTrue);
    expect(requiresSecondExitConfirmation(level: 2, action: 'emergency'), isFalse);
  });

  testWidgets('home keeps timer, quick start, and 4 navigation tabs available',
      (tester) async {
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Masar'), findsOneWidget);
    expect(find.text('التركيز'), findsOneWidget);
    expect(find.text('فلو'), findsOneWidget);
    expect(find.text('الإنجاز'), findsOneWidget);
    expect(find.text('الإعدادات'), findsOneWidget);
    expect(find.text('25 د'), findsOneWidget);
    expect(find.text('تخصيص جلسة بمهمة وخطوة'), findsOneWidget);
  });

  testWidgets('quick start launches a 25 minute focus session immediately',
      (tester) async {
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('25 د'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(startedSessions, hasLength(1));
    expect(startedSessions.single['minutes'], 25);
    expect(fakeState['state'], 1);
  });

  testWidgets('all timer options in Settings can be selected including 3D & Pulse',
      (tester) async {
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();

    expect(find.text('النبض المتمدد'), findsOneWidget);
    expect(find.text('المكعب الزمني 3D'), findsOneWidget);

    for (var i = 0; i < timerStyleOptions.length; i++) {
      final option = find.byKey(ValueKey<String>('timer-option-$i'));
      await tester.ensureVisible(option);
      await tester.tap(option);
      await tester.pump();
    }
    expect(savedSettings, isNotEmpty);
  });

  testWidgets('dark mode and high contrast toggles persist via settings',
      (tester) async {
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();

    final darkSwitch = find.byKey(const ValueKey<String>('dark-mode-setting'));
    await tester.ensureVisible(darkSwitch);
    await tester.tap(darkSwitch);
    await tester.pump();
    expect(darkModeSelection.value, isTrue);

    final contrastSwitch =
        find.byKey(const ValueKey<String>('high-contrast-setting'));
    await tester.ensureVisible(contrastSwitch);
    await tester.tap(contrastSwitch);
    await tester.pump();
    expect(highContrastSelection.value, isTrue);
  });

  testWidgets('Flow tab adds a task and supports delay reschedule with undo',
      (tester) async {
    fakeFlowData = jsonEncode([
      const FlowTask(title: 'قراءة', startMinute: 60, endMinute: 120).toJson(),
    ]);
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('فلو'));
    await tester.pumpAndSettle();
    expect(find.text('قراءة'), findsOneWidget);

    final rescheduleBtn = find.byKey(const ValueKey<String>('flow-reschedule'));
    await tester.ensureVisible(rescheduleBtn);
    await tester.tap(rescheduleBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.text('مراجعة الاقتراح'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('flow-reschedule-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('تراجع'), findsOneWidget);
  });

  testWidgets('fullscreen offers shape-only mode and restores controls',
      (tester) async {
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byTooltip('عرض كامل'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('الشكل فقط'), findsOneWidget);

    await tester.tap(find.byTooltip('الشكل فقط'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('عودة'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('shape-only-exit')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('عودة'), findsOneWidget);
  });

  testWidgets('screen pinning is an explicit request from settings',
      (tester) async {
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();

    final pinBtn =
        find.byKey(const ValueKey<String>('screen-pinning-action'));
    await tester.ensureVisible(pinBtn);
    await tester.tap(pinBtn);
    await tester.pump();

    expect(screenPinningCalled, isTrue);
  });

  testWidgets('widget tap starts only the current Flow task with fresh step data',
      (tester) async {
    const task = FlowTask(
      title: 'جلسة قراءة',
      startMinute: 0,
      endMinute: 1440,
      subtasks: ['تمهيد', 'قراءة الفصل'],
      completedSubtasks: [true, false],
      resumeNote: 'ابدأ من القسم الثالث',
    );
    fakeFlowData = jsonEncode([task.toJson()]);
    fakeWidgetStart = {'task': task.title, 'startMinute': 0, 'endMinute': 1440};

    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 250));

    expect(startedSessions, hasLength(1));
    expect(startedSessions.single['task'], 'جلسة قراءة');
    expect(startedSessions.single['firstStep'], 'قراءة الفصل');
    expect(startedSessions.single['resumeNote'], 'ابدأ من القسم الثالث');
  });

  test('screen pinning does not enter managed-device lock-task mode', () async {
    final activity = await File(
            'android/app/src/main/java/org/masar/focus/MainActivity.java')
        .readAsString();
    final start = activity.indexOf('case "screenPinningStart"');
    final end = activity.indexOf('case "flowExportFile"', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final block = activity.substring(start, end);
    expect(block, contains('policy == null'));
    expect(block, contains('policy.isLockTaskPermitted(getPackageName())'));
    expect(block, isNot(contains('setLockTaskPackages')));
  });

  test('ambient audio is bundled locally with opt-in native wiring', () async {
    final asset = File('android/app/src/main/res/raw/rain_ambience.ogg');
    final credits = File('assets/audio/CREDITS.txt');
    final service = await File(
            'android/app/src/main/java/org/masar/focus/SessionService.java')
        .readAsString();
    expect(await asset.length(), greaterThan(500000));
    expect(await credits.readAsString(), contains('public domain'));
    expect(service, contains('MediaPlayer.create(this, R.raw.rain_ambience'));
    expect(service, contains('stopAmbientAndReleaseFocus()'));
  });
}
