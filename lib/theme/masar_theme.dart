import 'package:flutter/material.dart';

class MasarPalette {
  const MasarPalette({
    required this.name,
    required this.ink,
    required this.canvas,
    required this.panel,
    required this.accent,
    required this.muted,
    required this.highlight,
    required this.gold,
    required this.sky,
    required this.darkCanvas,
    required this.darkPanel,
    required this.darkInk,
    required this.darkMuted,
  });

  final String name;
  final Color ink;
  final Color canvas;
  final Color panel;
  final Color accent;
  final Color muted;
  final Color highlight;
  final Color gold;
  final Color sky;
  final Color darkCanvas;
  final Color darkPanel;
  final Color darkInk;
  final Color darkMuted;
}

const masarPalettes = <MasarPalette>[
  MasarPalette(
    name: 'أخضر مشرق',
    ink: Color(0xFF14202B),
    canvas: Color(0xFFF3F7F1),
    panel: Color(0xFFFFFFFF),
    accent: Color(0xFFB7F36B),
    muted: Color(0xFF455A4D),
    highlight: Color(0xFFB7F36B),
    gold: Color(0xFFF4BE65),
    sky: Color(0xFFDCECF3),
    darkCanvas: Color(0xFF0D1412),
    darkPanel: Color(0xFF16211D),
    darkInk: Color(0xFFEAF3EC),
    darkMuted: Color(0xFF9AB0A2),
  ),
  MasarPalette(
    name: 'أزرق هادئ',
    ink: Color(0xFF18314A),
    canvas: Color(0xFFF0F7FC),
    panel: Color(0xFFFFFFFF),
    accent: Color(0xFF93D9F2),
    muted: Color(0xFF3B586B),
    highlight: Color(0xFF8BD9F4),
    gold: Color(0xFFFFCC75),
    sky: Color(0xFFD7ECF8),
    darkCanvas: Color(0xFF0C1520),
    darkPanel: Color(0xFF132232),
    darkInk: Color(0xFFE6F1FA),
    darkMuted: Color(0xFF8FB0C9),
  ),
  MasarPalette(
    name: 'بنفسجي ناعم',
    ink: Color(0xFF2F294A),
    canvas: Color(0xFFF5F2FC),
    panel: Color(0xFFFFFFFF),
    accent: Color(0xFFB7A4EB),
    muted: Color(0xFF554E69),
    highlight: Color(0xFFD4C9F8),
    gold: Color(0xFFF2D28D),
    sky: Color(0xFFE6E8FA),
    darkCanvas: Color(0xFF12101D),
    darkPanel: Color(0xFF1C192E),
    darkInk: Color(0xFFEEEAF9),
    darkMuted: Color(0xFFA79EC4),
  ),
  MasarPalette(
    name: 'فيروزي',
    ink: Color(0xFF173E40),
    canvas: Color(0xFFF0F9F6),
    panel: Color(0xFFFFFFFF),
    accent: Color(0xFF86DAC5),
    muted: Color(0xFF375E59),
    highlight: Color(0xFFB1EBDD),
    gold: Color(0xFFF2D693),
    sky: Color(0xFFD4F0EC),
    darkCanvas: Color(0xFF0B1717),
    darkPanel: Color(0xFF122526),
    darkInk: Color(0xFFE5F6F3),
    darkMuted: Color(0xFF8AB5AF),
  ),
  MasarPalette(
    name: 'ذهبي فاتح',
    ink: Color(0xFF3E3723),
    canvas: Color(0xFFFCF9EF),
    panel: Color(0xFFFFFFFF),
    accent: Color(0xFFE8CC75),
    muted: Color(0xFF635B3E),
    highlight: Color(0xFFF4E5A5),
    gold: Color(0xFFE5BC58),
    sky: Color(0xFFE9F1E6),
    darkCanvas: Color(0xFF17140D),
    darkPanel: Color(0xFF241F14),
    darkInk: Color(0xFFF9F3E3),
    darkMuted: Color(0xFFB8AC8B),
  ),
];

final ValueNotifier<int> paletteSelection = ValueNotifier<int>(0);
final ValueNotifier<bool> highContrastSelection = ValueNotifier<bool>(false);
final ValueNotifier<bool> darkModeSelection = ValueNotifier<bool>(false);

MasarPalette get activePalette =>
    masarPalettes[paletteSelection.value.clamp(0, masarPalettes.length - 1).toInt()];

bool get isDarkActive => darkModeSelection.value && !highContrastSelection.value;

Color get ink {
  if (highContrastSelection.value) return const Color(0xFF101010);
  return isDarkActive ? activePalette.darkInk : activePalette.ink;
}

Color get canvasColor {
  if (highContrastSelection.value) return Colors.white;
  return isDarkActive ? activePalette.darkCanvas : activePalette.canvas;
}

Color get panelColor {
  if (highContrastSelection.value) return Colors.white;
  return isDarkActive ? activePalette.darkPanel : activePalette.panel;
}

Color get mint =>
    highContrastSelection.value ? const Color(0xFF155724) : activePalette.accent;

Color get muted {
  if (highContrastSelection.value) return const Color(0xFF303030);
  return isDarkActive ? activePalette.darkMuted : activePalette.muted;
}

Color get surfaceColor => panelColor;

Color get subtleSurfaceColor {
  if (highContrastSelection.value) return const Color(0xFFF2F2F2);
  return Color.lerp(panelColor, canvasColor, isDarkActive ? 0.35 : 0.48)!;
}

Color get softSurfaceColor {
  if (highContrastSelection.value) return const Color(0xFFF7F7F7);
  return Color.lerp(panelColor, canvasColor, isDarkActive ? 0.50 : 0.68)!;
}

Color get selectedSurfaceColor {
  if (highContrastSelection.value) return const Color(0xFFECECEC);
  return Color.lerp(panelColor, activePalette.accent, isDarkActive ? 0.16 : 0.22)!;
}

Color get outlineColor {
  if (highContrastSelection.value) return const Color(0xFF303030);
  return Color.lerp(ink, canvasColor, isDarkActive ? 0.72 : 0.78)!;
}

Color get selectedOutlineColor {
  if (highContrastSelection.value) return const Color(0xFF101010);
  return Color.lerp(ink, activePalette.accent, 0.38)!;
}

/// Color used for text/icons placed directly on top of [mint].
Color get onMintColor =>
    ThemeData.estimateBrightnessForColor(mint) == Brightness.dark
        ? Colors.white
        : const Color(0xFF101A22);

/// Ordered display metadata for all timer visual styles.
/// Note: `styleId == 10` is reserved for "hidden visual" (`_visual == 10`).
class TimerStyleOption {
  const TimerStyleOption({
    required this.styleId,
    required this.name,
    required this.subtitle,
    this.isNew = false,
    this.is3D = false,
  });

  final int styleId;
  final String name;
  final String subtitle;
  final bool isNew;
  final bool is3D;
}

const timerStyleOptions = <TimerStyleOption>[
  TimerStyleOption(styleId: 14, name: 'النبض المتمدد', subtitle: 'نبضة مرنة تكبر لتملأ الشاشة', isNew: true),
  TimerStyleOption(styleId: 15, name: 'المكعب الزمني 3D', subtitle: 'مكعب ثلاثي الأبعاد يمتلئ بالضوء', isNew: true, is3D: true),
  TimerStyleOption(styleId: 16, name: 'الجيروسكوب 3D', subtitle: 'حلقات مدارية عمقية ونواة نابضة', isNew: true, is3D: true),
  TimerStyleOption(styleId: 17, name: 'الساعة الرملية 3D', subtitle: 'مخروط زجاجي وجزيئات متدفقة', isNew: true, is3D: true),
  TimerStyleOption(styleId: 18, name: 'الهرم البلوري 3D', subtitle: 'بلورة ثمانية بإضاءة وامتلاء صاعد', isNew: true, is3D: true),
  TimerStyleOption(styleId: 19, name: 'موجة الأفق 3D', subtitle: 'حلقات منظورية تتدفق نحو الهدف', isNew: true, is3D: true),
  TimerStyleOption(styleId: 0, name: 'دائرة التمدد', subtitle: 'دائرة هادئة تتسع بثبات'),
  TimerStyleOption(styleId: 1, name: 'الشمعة', subtitle: 'شعلة دافئة تذوب مع الوقت'),
  TimerStyleOption(styleId: 2, name: 'الامتلاء', subtitle: 'مستوى يرتفع حتى القمة'),
  TimerStyleOption(styleId: 3, name: 'الساعة الرملية', subtitle: 'تدفق كلاسيكي للرمل'),
  TimerStyleOption(styleId: 4, name: 'الشروق', subtitle: 'شمس ترتفع فوق الأفق'),
  TimerStyleOption(styleId: 5, name: 'مكعبات', subtitle: 'شبكة خلايا تكتمل تباعاً'),
  TimerStyleOption(styleId: 6, name: 'نمو النبات', subtitle: 'ساق وأوراق تنمو مع التركيز'),
  TimerStyleOption(styleId: 7, name: 'الشفق القطبي', subtitle: 'ستائر ضوئية ترتفع'),
  TimerStyleOption(styleId: 8, name: 'زهرة الوقت', subtitle: 'برعم يتفتح تدريجياً'),
  TimerStyleOption(styleId: 9, name: 'النافذة', subtitle: 'ألواح تضيء واحدة تلو الأخرى'),
  TimerStyleOption(styleId: 11, name: 'نقطة المسار الدائري', subtitle: 'مدار دائري هادئ'),
  TimerStyleOption(styleId: 12, name: 'نقطة المسار المربع', subtitle: 'مسار هندسي منضبط'),
  TimerStyleOption(styleId: 13, name: 'نقطة مسار اللانهاية', subtitle: 'حركة متصلة لا تتوقف'),
];

/// Backwards-compatible list of the original 13 shape names.
const shapeNames = <String>[
  'دائرة التمدد', 'الشمعة', 'الامتلاء', 'الساعة الرملية', 'الشروق',
  'مكعبات', 'نمو النبات', 'الشفق القطبي', 'زهرة الوقت', 'النافذة',
  'نقطة المسار الدائري', 'نقطة المسار المربع', 'نقطة مسار اللانهاية',
];

String styleNameFor(int styleId) {
  if (styleId == 10) return 'مخفي (العداد فقط)';
  for (final option in timerStyleOptions) {
    if (option.styleId == styleId) return option.name;
  }
  return 'دائرة التمدد';
}
