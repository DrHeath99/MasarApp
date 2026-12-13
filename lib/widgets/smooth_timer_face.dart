import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../painters/timer_math.dart';
import '../painters/timer_shape_painter.dart';
import '../theme/masar_theme.dart';

class SmoothTimerFace extends StatefulWidget {
  const SmoothTimerFace({
    super.key,
    required this.leftMilliseconds,
    required this.totalMilliseconds,
    required this.running,
    required this.visual,
    required this.shapeHeight,
    this.expanded = false,
    this.shapeOnly = false,
    this.visualSpeed = 1,
    this.reverseVisual = false,
    this.reduceMotion = false,
  });

  final int leftMilliseconds;
  final int totalMilliseconds;
  final bool running;
  final int visual;
  final double shapeHeight;
  final bool expanded;
  final bool shapeOnly;
  final int visualSpeed;
  final bool reverseVisual;
  final bool reduceMotion;

  @override
  State<SmoothTimerFace> createState() => _SmoothTimerFaceState();
}

class _SmoothTimerFaceState extends State<SmoothTimerFace>
    with TickerProviderStateMixin {
  late final AnimationController _frame;
  late final AnimationController _ambient;
  final Stopwatch _elapsed = Stopwatch();
  late int _anchor;
  Timer? _reducedTicker;
  Timer? _clockTimer;
  late final ValueNotifier<String> _clockText;

  void _publishClock() {
    final next = clock(_remaining);
    if (_clockText.value != next) _clockText.value = next;
  }

  void _startTicker() {
    _elapsed
      ..stop()
      ..reset()
      ..start();
    _reducedTicker?.cancel();
    _reducedTicker = null;
    _clockTimer?.cancel();
    _clockTimer = null;
    if (widget.reduceMotion) {
      _frame.stop();
      _ambient.stop();
      _reducedTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        _publishClock();
        setState(() {});
      });
    } else {
      _frame.repeat();
      _ambient.repeat();
      _clockTimer =
          Timer.periodic(const Duration(seconds: 1), (_) => _publishClock());
    }
    _publishClock();
  }

  void _stopTicker() {
    _reducedTicker?.cancel();
    _reducedTicker = null;
    _clockTimer?.cancel();
    _clockTimer = null;
    _elapsed.stop();
    _frame
      ..stop()
      ..value = 0;
    _ambient.stop();
    _publishClock();
  }

  @override
  void initState() {
    super.initState();
    _anchor = math.max(0, widget.leftMilliseconds).toInt();
    _clockText = ValueNotifier<String>(clock(_anchor));
    _frame = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000));
    _ambient = AnimationController(
        vsync: this, duration: const Duration(seconds: 12));
    if (widget.running) _startTicker();
  }

  @override
  void didUpdateWidget(covariant SmoothTimerFace old) {
    super.didUpdateWidget(old);
    if (widget.leftMilliseconds != old.leftMilliseconds ||
        widget.running != old.running ||
        widget.reduceMotion != old.reduceMotion) {
      _anchor = math.max(0, widget.leftMilliseconds).toInt();
      if (widget.running) {
        _startTicker();
      } else {
        _stopTicker();
      }
    } else {
      _publishClock();
    }
  }

  int get _remaining => widget.running
      ? remainingAt(_anchor, _elapsed.elapsedMilliseconds)
      : math.max(0, _anchor).toInt();

  Widget _clockSwitcher(double size) => ValueListenableBuilder<String>(
        valueListenable: _clockText,
        builder: (context, time, _) => AnimatedSwitcher(
          key: ValueKey<String>(
              widget.expanded ? 'timer-clock-expanded' : 'timer-clock-inline'),
          duration: widget.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 190),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position:
                  Tween<Offset>(begin: const Offset(0, .10), end: Offset.zero)
                      .animate(animation),
              child: child,
            ),
          ),
          child: Text(
            time,
            key: ValueKey<String>(time),
            textDirection: TextDirection.ltr,
            style: TextStyle(
              color: ink,
              fontSize: size,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
              letterSpacing: 1.2,
              height: 1.1,
            ),
          ),
        ),
      );

  Widget _art() {
    CustomPaint paint(double left, Widget? child) {
      final rawProgress = progressOf(widget.totalMilliseconds, left.round());
      final isOrbit = widget.visual >= 11 && widget.visual <= 13;
      final visualProgress = visualProgressOf(
        rawProgress,
        widget.visualSpeed,
        isOrbit ? false : widget.reverseVisual,
      );
      return CustomPaint(
        key: ValueKey<String>(
            widget.expanded ? 'timer-art-expanded' : 'timer-art-inline'),
        painter: TimerShapePainter(
          progress: visualProgress,
          reverseOrbitDirection: isOrbit && widget.reverseVisual,
          style: widget.visual,
          paletteIndex: paletteSelection.value,
          highContrast: highContrastSelection.value,
          darkMode: darkModeSelection.value,
          beatPhase: widget.running && !widget.reduceMotion ? _frame.value : 0.0,
          ambientPhase:
              widget.running && !widget.reduceMotion ? _ambient.value : 0.08,
        ),
        child: child,
      );
    }

    if (widget.reduceMotion) {
      return paint(_remaining.toDouble(), const SizedBox.expand());
    }
    return AnimatedBuilder(
      animation: Listenable.merge([_frame, _ambient]),
      builder: (context, child) => paint(_remaining.toDouble(), child),
      child: const SizedBox.expand(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context).width < 360 ? 34.0 : 42.0;
    final art = _art();
    if (widget.expanded) {
      if (widget.shapeOnly) return art;
      return Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
            decoration: BoxDecoration(
              color: surfaceColor.withAlpha(242),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: outlineColor.withAlpha(55)),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x1714202B),
                    blurRadius: 14,
                    offset: Offset(0, 4))
              ],
            ),
            child: _clockSwitcher(size),
          ),
        ),
        Expanded(child: art),
      ]);
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      const SizedBox(height: 4),
      Text('الوقت المتبقي',
          style:
              TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
      const SizedBox(height: 1),
      _clockSwitcher(size),
      const SizedBox(height: 5),
      SizedBox(
          height: widget.visual == 10 ? 0 : widget.shapeHeight,
          width: double.infinity,
          child: art),
    ]);
  }

  @override
  void dispose() {
    _reducedTicker?.cancel();
    _clockTimer?.cancel();
    _elapsed.stop();
    _clockText.dispose();
    _frame.dispose();
    _ambient.dispose();
    super.dispose();
  }
}
