import 'dart:convert';
import 'dart:math' as math;

bool requiresSecondExitConfirmation({required int level, required String action}) {
  if (action == 'emergency' || action == 'stay') return false;
  final safeLevel = level.clamp(0, 2).toInt();
  if (safeLevel == 1) return action == 'exit';
  if (safeLevel == 2) return action == 'exit' || action == 'pause';
  return false;
}

class SessionRecord {
  const SessionRecord({
    required this.task,
    required this.plannedMinutes,
    required this.actualMinutes,
    required this.completed,
    required this.interruptions,
    required this.timestampMs,
  });

  final String task;
  final int plannedMinutes;
  final int actualMinutes;
  final bool completed;
  final int interruptions;
  final int timestampMs;

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(timestampMs);

  Map<String, Object> toJson() => {
        'task': task,
        'plannedMinutes': plannedMinutes,
        'actualMinutes': actualMinutes,
        'completed': completed,
        'interruptions': interruptions,
        'timestampMs': timestampMs,
      };

  factory SessionRecord.fromJson(Map<String, dynamic> json) => SessionRecord(
        task: (json['task'] as String? ?? 'جلسة تركيز').trim(),
        plannedMinutes: (json['plannedMinutes'] as num? ?? 0).toInt(),
        actualMinutes: (json['actualMinutes'] as num? ?? 0).toInt(),
        completed: json['completed'] == true,
        interruptions: (json['interruptions'] as num? ?? 0).toInt(),
        timestampMs: (json['timestampMs'] as num? ?? 0).toInt(),
      );
}

class FocusStats {
  const FocusStats({
    required this.todayMinutes,
    required this.weekMinutes,
    required this.totalSessions,
    required this.completedSessions,
    required this.totalInterruptions,
    required this.streakDays,
  });

  final int todayMinutes;
  final int weekMinutes;
  final int totalSessions;
  final int completedSessions;
  final int totalInterruptions;
  final int streakDays;

  double get completionRate =>
      totalSessions == 0 ? 0.0 : (completedSessions / totalSessions).clamp(0.0, 1.0);

  factory FocusStats.fromRecords(List<SessionRecord> records, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final todayStart = DateTime(current.year, current.month, current.day);
    final weekStart = todayStart.subtract(const Duration(days: 6));

    var todayMin = 0;
    var weekMin = 0;
    var completed = 0;
    var interruptions = 0;
    final activeDays = <DateTime>{};

    for (final r in records) {
      if (r.task == 'استراحة') continue;
      final dt = r.dateTime;
      final day = DateTime(dt.year, dt.month, dt.day);
      if (!day.isBefore(todayStart)) todayMin += r.actualMinutes;
      if (!day.isBefore(weekStart)) weekMin += r.actualMinutes;
      if (r.completed) completed++;
      interruptions += r.interruptions;
      if (r.actualMinutes > 0) activeDays.add(day);
    }

    var streak = 0;
    var cursor = todayStart;
    if (!activeDays.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while (activeDays.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    final nonBreakCount = records.where((r) => r.task != 'استراحة').length;
    return FocusStats(
      todayMinutes: todayMin,
      weekMinutes: weekMin,
      totalSessions: nonBreakCount,
      completedSessions: completed,
      totalInterruptions: interruptions,
      streakDays: streak,
    );
  }
}

class FlowTask {
  const FlowTask({
    required this.title,
    required this.startMinute,
    required this.endMinute,
    this.subtasks = const <String>[],
    this.completedSubtasks = const <bool>[],
    this.resumeNote = '',
  });

  final String title;
  final int startMinute;
  final int endMinute;
  final List<String> subtasks;
  final List<bool> completedSubtasks;
  final String resumeNote;

  bool isSubtaskComplete(int index) =>
      index >= 0 && index < completedSubtasks.length && completedSubtasks[index];

  int get completedSubtaskCount =>
      List<int>.generate(subtasks.length, (i) => i).where(isSubtaskComplete).length;

  FlowTask setSubtaskComplete(int index, bool value) {
    if (index < 0 || index >= subtasks.length) return this;
    final states = List<bool>.generate(subtasks.length, isSubtaskComplete);
    states[index] = value;
    return FlowTask(
      title: title,
      startMinute: startMinute,
      endMinute: endMinute,
      subtasks: subtasks,
      completedSubtasks: states,
      resumeNote: resumeNote,
    );
  }

  Map<String, Object> toJson() => {
        'title': title,
        'startMinute': startMinute,
        'endMinute': endMinute,
        'subtasks': List<Map<String, Object>>.generate(
          subtasks.length,
          (i) => {'title': subtasks[i], 'done': isSubtaskComplete(i)},
        ),
        'resumeNote': resumeNote,
      };

  factory FlowTask.fromJson(Map<String, dynamic> json) {
    final titles = <String>[];
    final completed = <bool>[];
    final rawSteps = json['subtasks'] is List ? json['subtasks'] as List : const [];
    for (final raw in rawSteps.take(20)) {
      var title = '';
      var done = false;
      if (raw is String) {
        title = raw.trim();
      } else if (raw is Map) {
        final step = Map<String, dynamic>.from(raw);
        final rawTitle = step['title'] ?? step['text'];
        if (rawTitle is String) title = rawTitle.trim();
        done = step['done'] == true;
      }
      if (title.isNotEmpty) {
        titles.add(title);
        completed.add(done);
      }
    }
    return FlowTask(
      title: (json['title'] as String? ?? '').trim(),
      startMinute: (json['startMinute'] as num? ?? 0).toInt(),
      endMinute: (json['endMinute'] as num? ?? 0).toInt(),
      subtasks: titles,
      completedSubtasks: completed,
      resumeNote: (json['resumeNote'] as String? ?? '').trim(),
    );
  }
}

List<FlowTask> parseFlowImport(String text) {
  if (utf8.encode(text).length > 262144) {
    throw const FormatException('حجم ملف فلو يتجاوز 256 كيلوبايت');
  }
  final decoded = jsonDecode(text);
  if (decoded is! List || decoded.length > 50) {
    throw const FormatException('يجب أن يحتوي الملف على 50 مهمة أو أقل');
  }
  final tasks = <FlowTask>[];
  for (final entry in decoded) {
    if (entry is! Map) throw const FormatException('وجدت سجل مهمة غير صالح');
    final item = Map<String, dynamic>.from(entry);
    if (item['title'] is! String ||
        item['startMinute'] is! num ||
        item['endMinute'] is! num) {
      throw const FormatException('تأكد من اسم كل مهمة ووقتي البداية والنهاية');
    }
    final rawSteps = item['subtasks'];
    if (rawSteps != null && (rawSteps is! List || rawSteps.length > 20)) {
      throw const FormatException('يسمح حتى 20 خطوة لكل مهمة');
    }
    if (item['resumeNote'] != null && item['resumeNote'] is! String) {
      throw const FormatException('ملاحظة المهمة غير صالحة');
    }
    for (final step in rawSteps ?? const []) {
      if (step is String) {
        if (step.trim().isEmpty) {
          throw const FormatException('احذف الخطوات الفارغة من الملف');
        }
      } else if (step is Map) {
        final data = Map<String, dynamic>.from(step);
        final title = data['title'] ?? data['text'];
        if (title is! String ||
            title.trim().isEmpty ||
            (data['done'] != null && data['done'] is! bool)) {
          throw const FormatException('إحدى الخطوات أو حالتها غير صالحة');
        }
      } else {
        throw const FormatException('نوع إحدى الخطوات غير مدعوم');
      }
    }
    tasks.add(FlowTask.fromJson(item));
  }
  if (!validFlowTasks(tasks)) {
    throw const FormatException('الملف غير صالح أو أوقات المهام متداخلة');
  }
  return tasks;
}

int recommendedDuration(List<int> history) {
  final recent = history.where((v) => v >= 1 && v <= 1440).toList();
  if (recent.isEmpty) return 0;
  final sample = recent.length > 5 ? recent.sublist(recent.length - 5) : recent;
  return (sample.reduce((a, b) => a + b) / sample.length)
      .round()
      .clamp(1, 180)
      .toInt();
}

const weekdayNames = <String>[
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

class FlowSnapshot {
  const FlowSnapshot({this.previous, this.current, this.next});
  final FlowTask? previous;
  final FlowTask? current;
  final FlowTask? next;
}

FlowSnapshot resolveFlow(List<FlowTask> tasks, int minuteOfDay) {
  final ordered = [...tasks]..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  final i = ordered.indexWhere(
      (t) => minuteOfDay >= t.startMinute && minuteOfDay < t.endMinute);
  final prev = i >= 0
      ? i - 1
      : ordered.lastIndexWhere((t) => t.endMinute <= minuteOfDay);
  final next = i >= 0
      ? (i + 1 < ordered.length ? i + 1 : -1)
      : ordered.indexWhere((t) => t.startMinute > minuteOfDay);
  return FlowSnapshot(
    previous: prev >= 0 ? ordered[prev] : null,
    current: i >= 0 ? ordered[i] : null,
    next: next >= 0 ? ordered[next] : null,
  );
}

bool validFlowTasks(List<FlowTask> tasks) {
  final x = [...tasks]..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  for (final t in x) {
    if (t.title.trim().isEmpty ||
        t.startMinute < 0 ||
        t.startMinute >= 1440 ||
        t.endMinute <= t.startMinute ||
        t.endMinute > 1440) return false;
  }
  for (var i = 1; i < x.length; i++) {
    if (x[i - 1].endMinute > x[i].startMinute) return false;
  }
  return true;
}

const Duration flowBreakSnoozeDelay = Duration(minutes: 5);

DateTime flowBreakSnoozeDueAt(DateTime now) => now.add(flowBreakSnoozeDelay);

bool flowBreakSnoozeIsDue({
  required DateTime dueAt,
  required DateTime now,
  required bool appResumed,
  required bool sessionCompleted,
}) =>
    appResumed && sessionCompleted && !now.isBefore(dueAt);

class FlowBreakSuggestion {
  const FlowBreakSuggestion({required this.minutes, this.nextTask});
  final int minutes;
  final FlowTask? nextTask;
}

FlowBreakSuggestion? proposeFlowBreak({
  required List<FlowTask> tasks,
  required String focusedTaskTitle,
  required int minuteOfDay,
  required int preferredMinutes,
}) {
  if (preferredMinutes <= 0) return null;
  final preferred = preferredMinutes.clamp(1, 180).toInt();
  final ordered = [...tasks]..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  if (!validFlowTasks(ordered)) return FlowBreakSuggestion(minutes: preferred);
  final title = focusedTaskTitle.trim();
  final matching = <int>[];
  for (var i = 0; i < ordered.length; i++) {
    if (ordered[i].title.trim() == title && title.isNotEmpty) matching.add(i);
  }
  if (matching.length != 1) return FlowBreakSuggestion(minutes: preferred);
  FlowTask? nextTask;
  for (var i = matching.single + 1; i < ordered.length; i++) {
    if (ordered[i].startMinute > minuteOfDay) {
      nextTask = ordered[i];
      break;
    }
  }
  if (nextTask == null) return FlowBreakSuggestion(minutes: preferred);
  final availableMinutes = nextTask.startMinute - minuteOfDay;
  if (availableMinutes < 1) return FlowBreakSuggestion(minutes: preferred);
  return FlowBreakSuggestion(
    minutes: math.min(preferred, availableMinutes).toInt(),
    nextTask: nextTask,
  );
}

List<FlowTask> proposeFlowReschedule(
    List<FlowTask> tasks, int startIndex, int delayMinutes) {
  final ordered = [...tasks]..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  if (!validFlowTasks(ordered)) {
    throw const FormatException('خطة فلو الحالية غير صالحة');
  }
  if (startIndex < 0 || startIndex >= ordered.length) {
    throw const FormatException('اختر مهمة صحيحة لبدء التأخير');
  }
  if (delayMinutes < 1 || delayMinutes > 720) {
    throw const FormatException('اختر تأخيرًا من دقيقة إلى 720 دقيقة');
  }
  final shifted = <FlowTask>[];
  for (var i = 0; i < ordered.length; i++) {
    final task = ordered[i];
    final offset = i < startIndex ? 0 : delayMinutes;
    shifted.add(FlowTask(
      title: task.title,
      startMinute: task.startMinute + offset,
      endMinute: task.endMinute + offset,
      subtasks: task.subtasks,
      completedSubtasks: task.completedSubtasks,
      resumeNote: task.resumeNote,
    ));
  }
  if (!validFlowTasks(shifted)) {
    throw const FormatException(
        'لا تتسع الخطة لبقية اليوم بعد هذا التأخير؛ قلّل المدة أو اختر مهمة أبكر');
  }
  return shifted;
}

String focusSuggestionLabel(int minutes, int sampleCount) {
  if (minutes <= 0) return '';
  final count = sampleCount.clamp(0, 5).toInt();
  if (count == 0) return 'اقتراح من جلساتك: $minutes دقيقة';
  final sample = count == 1
      ? 'جلسة مكتملة واحدة'
      : count == 2
          ? 'جلستين مكتملتين'
          : '$count جلسات مكتملة';
  return 'متوسط مدة التركيز: $minutes دقيقة (من $sample)';
}

String formatFlowMinute(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

int remainingFlowMinutes(FlowTask task, int minuteOfDay) =>
    (task.endMinute - minuteOfDay).clamp(0, 1440).toInt();

String firstIncompleteFlowStep(FlowTask task) {
  for (var index = 0; index < task.subtasks.length; index++) {
    if (!task.isSubtaskComplete(index)) return task.subtasks[index];
  }
  return '';
}
