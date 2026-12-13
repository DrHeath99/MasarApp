import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/home_shell.dart';
import 'theme/masar_theme.dart';

export 'models/flow_task.dart';
export 'painters/timer_math.dart';
export 'painters/timer_shape_painter.dart';
export 'screens/home_shell.dart';
export 'theme/masar_theme.dart';
export 'widgets/smooth_timer_face.dart';

void main() => runApp(const MasarApp());

class MasarApp extends StatelessWidget {
  const MasarApp({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge(
            [paletteSelection, highContrastSelection, darkModeSelection]),
        builder: (context, _) => MaterialApp(
          title: 'Masar',
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: highContrastSelection.value
                  ? const Color(0xFF155724)
                  : activePalette.accent,
              brightness:
                  isDarkActive ? Brightness.dark : Brightness.light,
            ),
            scaffoldBackgroundColor: canvasColor,
            fontFamily: 'sans-serif',
            textTheme: TextTheme(
              bodyMedium: TextStyle(color: ink),
              titleMedium:
                  TextStyle(color: ink, fontWeight: FontWeight.w700),
            ),
          ),
          home: const HomeScreen(),
        ),
      );
}
