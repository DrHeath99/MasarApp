import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/flow_task.dart';
import '../theme/masar_theme.dart';
import '../widgets/masar_ui.dart';

class FlowScreen extends StatefulWidget {
  const FlowScreen({
    super.key,
    required this.tasks,
    required this.flowNow,
    required this.hasLocalBackup,
    required this.templateWeekday,
    required this.onSaveTasks,
    required this.onPrepareSession,
    required this.onSaveTemplate,
    required this.onApplyTemplate,
    required this.onTemplateWeekdayChanged,
    required this.onOpenReschedule,
    required this.onOpenImport,
    required this.onExportFile,
    required this.onImportFile,
    required this.onRestoreBackup,
    required this.onShowMessage,
  });

  final List<FlowTask> tasks;
  final DateTime flowNow;
  final bool hasLocalBackup;
  final int templateWeekday;
  final Future<bool> Function(List<FlowTask>) onSaveTasks;
  final Future<void> Function(FlowTask) onPrepareSession;
  final Future<void> Function(int) onSaveTemplate;
  final Future<void> Function(int) onApplyTemplate;
  final ValueChanged<int> onTemplateWeekdayChanged;
  final Future<void> Function() onOpenReschedule;
  final Future<void> Function() onOpenImport;
  final Future<void> Function() onExportFile;
  final Future<void> Function() onImportFile;
  final Future<void> Function() onRestoreBackup;
  final ValueChanged<String> onShowMessage;

  @override
  State<FlowScreen> createState() => _FlowScreenState();
}

class _FlowScreenState extends State<FlowScreen> {
  Future<void> _openTaskDialog({FlowTask? existing, int? editIndex}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final subtasksCtrl =
        TextEditingController(text: existing?.subtasks.join('\n') ?? '');
    final noteCtrl = TextEditingController(text: existing?.resumeNote ?? '');

    var start = existing != null
        ? TimeOfDay(
            hour: existing.startMinute ~/ 60, minute: existing.startMinute % 60)
        : TimeOfDay.now();
    if (existing == null && start.hour * 60 + start.minute >= 1380) {
      start = const TimeOfDay(hour: 22, minute: 0);
    }
    var end = existing != null
        ? TimeOfDay(
            hour: existing.endMinute ~/ 60, minute: existing.endMinute % 60)
        : TimeOfDay(hour: start.hour + 1, minute: start.minute);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sc) => StatefulBuilder(
        builder: (sc, refresh) => masarSheetFrame(
          context: sc,
          title: existing == null ? 'إضافة مهمة إلى فلو' : 'تعديل المهمة',
          subtitle: 'أضف مهامًا بوقت بداية ونهاية، من دون تداخل.',
          children: [
            const SizedBox(height: 14),
            TextField(
              controller: titleCtrl,
              decoration:
                  masarInputDecoration('اسم المهمة', Icons.task_alt_rounded),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: subtasksCtrl,
              maxLines: 3,
              decoration: masarInputDecoration(
                  'خطوات فرعية، كل خطوة في سطر', Icons.checklist_rounded),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: masarInputDecoration(
                  'ملاحظة للعودة لهذه المهمة', Icons.bookmark_outline_rounded),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey<String>('flow-start-time'),
                    onPressed: () async {
                      final v = await showTimePicker(
                          context: sc, initialTime: start);
                      if (v != null) refresh(() => start = v);
                    },
                    child:
                        Text('من ${formatFlowMinute(start.hour * 60 + start.minute)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey<String>('flow-end-time'),
                    onPressed: () async {
                      final v =
                          await showTimePicker(context: sc, initialTime: end);
                      if (v != null) refresh(() => end = v);
                    },
                    child:
                        Text('إلى ${formatFlowMinute(end.hour * 60 + end.minute)}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  final title = titleCtrl.text.trim();
                  if (title.isEmpty) {
                    widget.onShowMessage('اكتب اسم المهمة أولًا');
                    return;
                  }
                  final newSteps = subtasksCtrl.text
                      .split('\n')
                      .map((s) => s.trim())
                      .where((s) => s.isNotEmpty)
                      .take(20)
                      .toList();
                  final completedStates = List<bool>.generate(newSteps.length,
                      (i) {
                    if (existing == null) return false;
                    final idx = existing.subtasks.indexOf(newSteps[i]);
                    return idx >= 0 ? existing.isSubtaskComplete(idx) : false;
                  });
                  final startMin = start.hour * 60 + start.minute;
                  final rawEndMin = end.hour * 60 + end.minute;
                  final endMin =
                      (rawEndMin == 0 && startMin > 0) ? 1440 : rawEndMin;
                  final task = FlowTask(
                    title: title,
                    startMinute: startMin,
                    endMinute: endMin,
                    subtasks: newSteps,
                    completedSubtasks: completedStates,
                    resumeNote: noteCtrl.text.trim(),
                  );
                  final list = [...widget.tasks]
                    ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
                  if (editIndex != null &&
                      editIndex >= 0 &&
                      editIndex < list.length) {
                    list[editIndex] = task;
                  } else {
                    list.add(task);
                  }
                  list.sort((a, b) => a.startMinute.compareTo(b.startMinute));
                  if (!validFlowTasks(list)) {
                    widget.onShowMessage(
                        'تحقق من الوقت: النهاية بعد البداية، ومن دون تداخل');
                    return;
                  }
                  final saved = await widget.onSaveTasks(list);
                  if (saved && sc.mounted) Navigator.of(sc).pop();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: mint,
                  foregroundColor: onMintColor,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                child: Text(existing == null ? 'إضافة إلى فلو' : 'حفظ التعديل'),
              ),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    subtasksCtrl.dispose();
    noteCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nowMin = widget.flowNow.hour * 60 + widget.flowNow.minute;
    final ordered = [...widget.tasks]
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('خطة فلو اليومية',
                      style: TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
                  const SizedBox(height: 2),
                  Text('رتّب مهامك زمنياً وانتقل بينها بسلاسة',
                      style: TextStyle(fontSize: 13, color: muted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () => _openTaskDialog(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('مهمة'),
              style: FilledButton.styleFrom(
                backgroundColor: mint,
                foregroundColor: onMintColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (ordered.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: outlineColor.withAlpha(55)),
            ),
            child: Column(
              children: [
                Icon(Icons.event_note_rounded, size: 38, color: muted),
                const SizedBox(height: 8),
                Text('لم تضف مهامًا لهذا اليوم بعد',
                    style: TextStyle(
                        color: ink, fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 4),
                Text(
                  'أضف مهامك بأوقات محددة أو استعد قالباً أسبوعياً محفوظاً.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          )
        else
          ...ordered.asMap().entries.map((entry) {
            final idx = entry.key;
            final task = entry.value;
            final isCurrent =
                nowMin >= task.startMinute && nowMin < task.endMinute;
            final isPast = nowMin >= task.endMinute;

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isCurrent ? selectedSurfaceColor : surfaceColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isCurrent
                      ? selectedOutlineColor
                      : outlineColor.withAlpha(55),
                  width: isCurrent ? 1.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: isCurrent ? mint : subtleSurfaceColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${formatFlowMinute(task.startMinute)} – ${formatFlowMinute(task.endMinute)}',
                          style: TextStyle(
                            color: isCurrent ? onMintColor : muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isCurrent)
                        Text('الآن',
                            style: TextStyle(
                                color: selectedOutlineColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w800))
                      else if (isPast)
                        Text('منتهية',
                            style: TextStyle(color: muted, fontSize: 11)),
                      const Spacer(),
                      IconButton(
                        tooltip: 'تعديل المهمة',
                        icon: Icon(Icons.edit_outlined, size: 19, color: muted),
                        onPressed: () =>
                            _openTaskDialog(existing: task, editIndex: idx),
                      ),
                      IconButton(
                        tooltip: 'حذف المهمة',
                        icon: Icon(Icons.delete_outline_rounded,
                            size: 19, color: muted),
                        onPressed: () async {
                          final list = [...ordered]..removeAt(idx);
                          await widget.onSaveTasks(list);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(task.title,
                      style: TextStyle(
                          color: ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w800)),
                  if (task.resumeNote.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text('ملاحظة: ${task.resumeNote}',
                        style: TextStyle(color: muted, fontSize: 12)),
                  ],
                  if (task.subtasks.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ...List.generate(
                      task.subtasks.length,
                      (subIdx) => Material(
                        color: Colors.transparent,
                        child: CheckboxListTile(
                          key: ValueKey<String>('flow-step-check-$idx-$subIdx'),
                          value: task.isSubtaskComplete(subIdx),
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          title: Text(task.subtasks[subIdx],
                              style: TextStyle(color: ink, fontSize: 13)),
                          onChanged: (value) async {
                            final list = [...ordered];
                            list[idx] =
                                task.setSubtaskComplete(subIdx, value ?? false);
                            await widget.onSaveTasks(list);
                          },
                        ),
                      ),
                    ),
                  ],
                  if (isCurrent) ...[
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const ValueKey<String>('flow-current-session-setup'),
                      onPressed: () => widget.onPrepareSession(task),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(
                          'ابدأ التركيز (${remainingFlowMinutes(task, nowMin)} د متبقية)'),
                      style: FilledButton.styleFrom(
                        backgroundColor: mint,
                        foregroundColor: onMintColor,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: outlineColor.withAlpha(55)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('أدوات الجدول والقوالب',
                  style: TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 14)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const ValueKey<String>('flow-reschedule'),
                onPressed: widget.onOpenReschedule,
                icon: const Icon(Icons.schedule_send_rounded),
                label: const Text('اقتراح إعادة الجدولة (تأخير المهام)'),
              ),
              const SizedBox(height: 8),
              DropdownButton<int>(
                value: widget.templateWeekday,
                isExpanded: true,
                items: List.generate(
                  7,
                  (i) => DropdownMenuItem(
                      value: i + 1, child: Text('قالب ${weekdayNames[i]}')),
                ),
                onChanged: (v) {
                  if (v != null) widget.onTemplateWeekdayChanged(v);
                },
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: () =>
                        widget.onSaveTemplate(widget.templateWeekday),
                    icon: const Icon(Icons.save_outlined, size: 17),
                    label: const Text('حفظ قالب اليوم'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        widget.onApplyTemplate(widget.templateWeekday),
                    icon: const Icon(Icons.event_repeat_rounded, size: 17),
                    label: const Text('تطبيق القالب'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(
                          text: jsonEncode(
                              widget.tasks.map((t) => t.toJson()).toList())));
                      widget.onShowMessage('نُسخت خطة فلو كـ JSON');
                    },
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text('تصدير'),
                  ),
                  OutlinedButton.icon(
                    onPressed: widget.onOpenImport,
                    icon: const Icon(Icons.file_download_outlined, size: 17),
                    label: const Text('استيراد'),
                  ),
                  OutlinedButton.icon(
                    onPressed: widget.onExportFile,
                    icon: const Icon(Icons.save_alt_rounded, size: 17),
                    label: const Text('حفظ كملف'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey<String>('flow-restore-previous'),
                    onPressed:
                        widget.hasLocalBackup ? widget.onRestoreBackup : null,
                    icon: const Icon(Icons.restore_rounded, size: 17),
                    label: const Text('استعادة الخطة السابقة'),
                  ),
                  OutlinedButton.icon(
                    onPressed: widget.onImportFile,
                    icon: const Icon(Icons.folder_open_rounded, size: 17),
                    label: const Text('استيراد ملف'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
