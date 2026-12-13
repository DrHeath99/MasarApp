import 'package:flutter/material.dart';
import '../painters/timer_shape_painter.dart';
import '../theme/masar_theme.dart';
import '../widgets/masar_ui.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.visual,
    required this.sound,
    required this.themeIndex,
    required this.visualSpeed,
    required this.startTone,
    required this.endTone,
    required this.reverseVisual,
    required this.reduceMotion,
    required this.highContrast,
    required this.darkMode,
    required this.haptic,
    required this.tick,
    required this.focus,
    required this.focusExitLevel,
    required this.ambientSound,
    required this.intervalController,
    required this.breakMinutesController,
    required this.onVisualChanged,
    required this.onSoundChanged,
    required this.onThemeChanged,
    required this.onVisualSpeedChanged,
    required this.onStartToneChanged,
    required this.onEndToneChanged,
    required this.onReverseVisualChanged,
    required this.onReduceMotionChanged,
    required this.onHighContrastChanged,
    required this.onDarkModeChanged,
    required this.onHapticChanged,
    required this.onTickChanged,
    required this.onFocusChanged,
    required this.onFocusExitLevelChanged,
    required this.onAmbientSoundChanged,
    required this.onSaveSettings,
    required this.onRequestScreenPinning,
  });

  final int visual;
  final int sound;
  final int themeIndex;
  final int visualSpeed;
  final int startTone;
  final int endTone;
  final bool reverseVisual;
  final bool reduceMotion;
  final bool highContrast;
  final bool darkMode;
  final bool haptic;
  final bool tick;
  final bool focus;
  final int focusExitLevel;
  final bool ambientSound;
  final TextEditingController intervalController;
  final TextEditingController breakMinutesController;

  final ValueChanged<int> onVisualChanged;
  final ValueChanged<int> onSoundChanged;
  final ValueChanged<int> onThemeChanged;
  final ValueChanged<int> onVisualSpeedChanged;
  final ValueChanged<int> onStartToneChanged;
  final ValueChanged<int> onEndToneChanged;
  final ValueChanged<bool> onReverseVisualChanged;
  final ValueChanged<bool> onReduceMotionChanged;
  final ValueChanged<bool> onHighContrastChanged;
  final ValueChanged<bool> onDarkModeChanged;
  final ValueChanged<bool> onHapticChanged;
  final ValueChanged<bool> onTickChanged;
  final ValueChanged<bool> onFocusChanged;
  final ValueChanged<int> onFocusExitLevelChanged;
  final ValueChanged<bool> onAmbientSoundChanged;
  final VoidCallback onSaveSettings;
  final VoidCallback onRequestScreenPinning;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(12) >= 18;
    final optionColumns =
        MediaQuery.sizeOf(context).width < 390 || largeText ? 1 : 2;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
      children: [
        Text('الإعدادات وتجربة المؤقت',
            style: TextStyle(
                fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
        const SizedBox(height: 4),
        Text('خصّص الأشكال ثلاثية الأبعاد، المظهر الليلي، والصوتيات',
            style: TextStyle(fontSize: 13, color: muted)),
        const SizedBox(height: 14),
        _sectionCard(
          title: 'المظهر والوضع الليلي',
          children: [
            DropdownButtonFormField<int>(
              key: const ValueKey<String>('theme-palette-picker'),
              value: themeIndex,
              isExpanded: true,
              decoration:
                  masarInputDecoration('لوحة الألوان', Icons.palette_outlined),
              items: List.generate(
                masarPalettes.length,
                (i) => DropdownMenuItem(
                    value: i, child: Text(masarPalettes[i].name)),
              ),
              onChanged: (v) {
                if (v != null) onThemeChanged(v);
              },
            ),
            const SizedBox(height: 8),
            masarSettingsSwitch(
              title: 'الوضع الليلي (Dark Mode)',
              subtitle: 'خلفية داكنة مريحة للعمل والدراسة ليلاً',
              value: darkMode,
              controlKey: 'dark-mode-setting',
              onChanged: onDarkModeChanged,
            ),
            masarSettingsSwitch(
              title: 'تباين أعلى',
              subtitle: 'نص أوضح وخلفية أفتح؛ يُحفظ على هذا الجهاز',
              value: highContrast,
              controlKey: 'high-contrast-setting',
              onChanged: onHighContrastChanged,
            ),
            masarSettingsSwitch(
              title: 'تقليل حركة الرسم',
              subtitle: 'يحدّث العرض على فواصل أهدأ',
              value: reduceMotion,
              onChanged: onReduceMotionChanged,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionCard(
          title: 'الأشكال البصرية وثلاثية الأبعاد',
          children: [
            DropdownButtonFormField<int>(
              key: const ValueKey<String>('timer-motion-picker'),
              value: visualSpeed,
              isExpanded: true,
              decoration: masarInputDecoration(
                  'استجابة التقدم البصري', Icons.speed_rounded),
              items: const [
                DropdownMenuItem(value: 0, child: Text('تدرج هادئ')),
                DropdownMenuItem(value: 1, child: Text('منتظم')),
                DropdownMenuItem(
                    value: 2, child: Text('تقدم أسرع في البداية')),
              ],
              onChanged: (v) {
                if (v != null) onVisualSpeedChanged(v);
              },
            ),
            masarSettingsSwitch(
              title: 'عكس اتجاه التقدم المرئي',
              subtitle: 'لا يغيّر مدة المؤقت الفعلية',
              value: reverseVisual,
              onChanged: onReverseVisualChanged,
            ),
            masarSettingsSwitch(
              title: 'إخفاء المؤثر المرئي',
              subtitle: 'يبقى عدّاد الوقت ظاهرًا فقط',
              value: visual == 10,
              onChanged: (v) => onVisualChanged(v ? 10 : 14),
            ),
            const SizedBox(height: 10),
            GridView.builder(
              itemCount: timerStyleOptions.length,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: optionColumns,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                mainAxisExtent:
                    largeText ? 156 : (optionColumns == 1 ? 104 : 96),
              ),
              itemBuilder: (context, index) {
                final opt = timerStyleOptions[index];
                final selected = visual == opt.styleId;
                return Semantics(
                  key: ValueKey<String>('timer-option-$index'),
                  container: true,
                  button: true,
                  selected: selected,
                  label: opt.name,
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: () => onVisualChanged(opt.styleId),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color:
                            selected ? selectedSurfaceColor : softSurfaceColor,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: selected ? selectedOutlineColor : outlineColor,
                          width: selected ? 1.6 : 1,
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Align(
                            alignment: AlignmentDirectional.topStart,
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: CustomPaint(
                                  painter: TimerShapePainter(
                                    progress: .64,
                                    style: opt.styleId,
                                    paletteIndex: paletteSelection.value,
                                    highContrast: highContrastSelection.value,
                                    darkMode: darkModeSelection.value,
                                    beatPhase: 0.14,
                                    ambientPhase: 0.18,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (opt.isNew)
                            Align(
                              alignment: AlignmentDirectional.topEnd,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: mint,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  opt.is3D ? '3D' : 'جديد',
                                  style: TextStyle(
                                    color: onMintColor,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            )
                          else if (selected)
                            Align(
                              alignment: AlignmentDirectional.topEnd,
                              child: Icon(Icons.check_circle_rounded,
                                  size: 20, color: selectedOutlineColor),
                            ),
                          PositionedDirectional(
                            start: 0,
                            end: 0,
                            bottom: 0,
                            child: Text(
                              opt.name,
                              maxLines: largeText ? 3 : 2,
                              softWrap: true,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.15,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionCard(
          title: 'الصوتيات والتنبيهات',
          children: [
            masarSettingsSwitch(
              title: 'صوت المطر المحيطي',
              subtitle: 'تسجيل محلي؛ يعمل أثناء الجلسة فقط',
              value: ambientSound,
              controlKey: 'ambient-sound-setting',
              onChanged: onAmbientSoundChanged,
            ),
            masarSettingsSwitch(
              title: 'تكتكة كل ثانية',
              subtitle: 'اختيارية ويمكن إيقافها',
              value: tick,
              onChanged: onTickChanged,
            ),
            masarSettingsSwitch(
              title: 'اهتزاز عند البداية والنهاية',
              subtitle: 'يمكن إيقافه من هنا',
              value: haptic,
              onChanged: onHapticChanged,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              key: const ValueKey<String>('sound-picker'),
              value: sound,
              isExpanded: true,
              decoration:
                  masarInputDecoration('نغمة التذكير', Icons.graphic_eq_rounded),
              items: const [
                DropdownMenuItem(value: 0, child: Text('صفير قصير')),
                DropdownMenuItem(value: 1, child: Text('جرس')),
                DropdownMenuItem(value: 2, child: Text('نغمة رقمية')),
              ],
              onChanged: (v) {
                if (v != null) onSoundChanged(v);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              key: const ValueKey<String>('start-tone-picker'),
              value: startTone,
              isExpanded: true,
              decoration: masarInputDecoration(
                  'تنبيه بداية الجلسة', Icons.play_circle_outline_rounded),
              items: const [
                DropdownMenuItem(value: 0, child: Text('صفير')),
                DropdownMenuItem(value: 1, child: Text('جرس')),
                DropdownMenuItem(value: 2, child: Text('نغمة رقمية')),
              ],
              onChanged: (v) {
                if (v != null) onStartToneChanged(v);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              key: const ValueKey<String>('end-tone-picker'),
              value: endTone,
              isExpanded: true,
              decoration: masarInputDecoration(
                  'تنبيه نهاية الجلسة', Icons.stop_circle_outlined),
              items: const [
                DropdownMenuItem(value: 0, child: Text('صفير')),
                DropdownMenuItem(value: 1, child: Text('جرس')),
                DropdownMenuItem(value: 2, child: Text('نغمة رقمية')),
              ],
              onChanged: (v) {
                if (v != null) onEndToneChanged(v);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionCard(
          title: 'وضع التركيز والاستراحة',
          children: [
            masarSettingsSwitch(
              title: 'وضع التركيز',
              subtitle: 'تأكيد عند الرجوع، والخروج متاح دائمًا',
              value: focus,
              onChanged: onFocusChanged,
            ),
            if (focus) ...[
              DropdownButtonFormField<int>(
                key: const ValueKey<String>('focus-exit-level-picker'),
                value: focusExitLevel,
                isExpanded: true,
                decoration: masarInputDecoration(
                    'مستوى تأكيد الخروج', Icons.shield_outlined),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('خفيف: تأكيد واحد')),
                  DropdownMenuItem(
                      value: 1, child: Text('متوازن: تأكيد إضافي للخروج')),
                  DropdownMenuItem(
                      value: 2,
                      child: Text('قوي: تأكيد إضافي قبل الإيقاف أو الخروج')),
                ],
                onChanged: (v) {
                  if (v != null) onFocusExitLevelChanged(v);
                },
              ),
              const SizedBox(height: 6),
              Text(
                'يبقى خيار الخروج الطارئ متاحًا دائمًا، ولا يمنع التطبيق أزرار النظام.',
                style: TextStyle(fontSize: 12, height: 1.5, color: muted),
              ),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey<String>('screen-pinning-action'),
              onPressed: onRequestScreenPinning,
              icon: const Icon(Icons.push_pin_outlined),
              label: const Text('طلب تثبيت الشاشة'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: intervalController,
              keyboardType: TextInputType.number,
              decoration: masarInputDecoration(
                      'التذكير بالدقائق', Icons.notifications_active_outlined)
                  .copyWith(helperText: 'صفر لإيقافه'),
              onSubmitted: (_) => onSaveSettings(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: breakMinutesController,
              keyboardType: TextInputType.number,
              decoration: masarInputDecoration(
                      'اقتراح استراحة بعد الجلسة بالدقائق',
                      Icons.coffee_outlined)
                  .copyWith(helperText: 'صفر لإيقاف الاقتراح'),
              onSubmitted: (_) => onSaveSettings(),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: onSaveSettings,
            icon: const Icon(Icons.check_rounded),
            label: const Text('حفظ الإعدادات'),
            style: FilledButton.styleFrom(
              backgroundColor: mint,
              foregroundColor: onMintColor,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _sectionCard({
    required String title,
    required List<Widget> children,
  }) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: outlineColor.withAlpha(55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800, color: ink)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      );
}
