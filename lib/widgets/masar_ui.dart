import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/flow_task.dart';
import '../theme/masar_theme.dart';

InputDecoration masarInputDecoration(String label, IconData icon) =>
    InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: muted),
      filled: true,
      fillColor: subtleSurfaceColor,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: outlineColor.withAlpha(110))),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: mint, width: 1.5)),
    );

Widget masarSheetFrame({
  required BuildContext context,
  required String title,
  required String subtitle,
  required List<Widget> children,
}) {
  final bottom = MediaQuery.viewInsetsOf(context).bottom;
  return SafeArea(
    top: false,
    child: Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
      padding: EdgeInsets.fromLTRB(22, 10, 22, 22 + bottom),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: outlineColor.withAlpha(90),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 21),
            Text(title,
                style: TextStyle(
                    fontSize: 23, fontWeight: FontWeight.w800, color: ink)),
            const SizedBox(height: 5),
            Text(subtitle, style: TextStyle(color: muted, fontSize: 14)),
            ...children,
          ],
        ),
      ),
    ),
  );
}

Widget masarSettingsSwitch({
  required String title,
  required String subtitle,
  required bool value,
  required ValueChanged<bool> onChanged,
  String? controlKey,
}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: MergeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final largeText = MediaQuery.textScalerOf(context).scale(12) >= 18;
            final stackControl = largeText || constraints.maxWidth < 330;
            final labels = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    textAlign: TextAlign.right,
                    style:
                        TextStyle(color: ink, fontWeight: FontWeight.w700)),
                Text(subtitle,
                    textAlign: TextAlign.right,
                    style: TextStyle(color: muted, fontSize: 12)),
              ],
            );
            final control = Switch(
              key: controlKey == null ? null : ValueKey<String>(controlKey),
              value: value,
              onChanged: onChanged,
            );
            if (stackControl) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  labels,
                  Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: control),
                ],
              );
            }
            return Row(children: [Expanded(child: labels), control]);
          },
        ),
      ),
    );

class FlowDelayDialog extends StatefulWidget {
  const FlowDelayDialog({super.key, required this.tasks});
  final List<FlowTask> tasks;

  @override
  State<FlowDelayDialog> createState() => _FlowDelayDialogState();
}

class _FlowDelayDialogState extends State<FlowDelayDialog> {
  final TextEditingController _delayController =
      TextEditingController(text: '15');
  int _fromIndex = 0;
  String? _inputError;

  @override
  void dispose() {
    _delayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('اقتراح إعادة جدولة فلو'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
                'اختر المهمة التي يبدأ عندها التأخير. ستبقى الخطة كما هي حتى تراجع التغيير وتطبقه.'),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: const ValueKey<String>('flow-delay-task-picker'),
              value: _fromIndex,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'ابدأ من هذه المهمة'),
              items: List<DropdownMenuItem<int>>.generate(
                widget.tasks.length,
                (i) => DropdownMenuItem<int>(
                  value: i,
                  child: Text(widget.tasks[i].title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              onChanged: (value) {
                if (value != null) setState(() => _fromIndex = value);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey<String>('flow-delay-minutes'),
              controller: _delayController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                  labelText: 'مدة التأخير بالدقائق',
                  helperText: 'من 1 إلى 720 دقيقة'),
            ),
            if (_inputError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_inputError!,
                    style: const TextStyle(color: Colors.red)),
              ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final minutes = int.tryParse(_delayController.text);
              if (minutes == null || minutes < 1 || minutes > 720) {
                setState(
                    () => _inputError = 'أدخل مدة صحيحة من 1 إلى 720 دقيقة');
                return;
              }
              Navigator.pop(context, (_fromIndex, minutes));
            },
            child: const Text('مراجعة الاقتراح'),
          ),
        ],
      );
}

class FlowImportDialog extends StatefulWidget {
  const FlowImportDialog({super.key});
  @override
  State<FlowImportDialog> createState() => _FlowImportDialogState();
}

class _FlowImportDialogState extends State<FlowImportDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('استيراد فلو'),
        content: TextField(
          key: const ValueKey<String>('flow-import-json'),
          controller: _controller,
          maxLines: 7,
          decoration:
              const InputDecoration(hintText: 'ألصق JSON المُصدّر من Masar'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text),
            child: const Text('مراجعة الاستيراد'),
          ),
        ],
      );
}
