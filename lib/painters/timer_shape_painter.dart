import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/masar_theme.dart';
import 'timer_math.dart';

class TimerShapePainter extends CustomPainter {
  const TimerShapePainter({
    required this.progress,
    required this.style,
    this.paletteIndex = 0,
    this.highContrast = false,
    this.darkMode = false,
    this.reverseOrbitDirection = false,
    this.beatPhase = 0.0,
    this.ambientPhase = 0.0,
  });

  final double progress;
  final int style;
  final int paletteIndex;
  final bool highContrast;
  final bool darkMode;
  final bool reverseOrbitDirection;
  final double beatPhase;
  final double ambientPhase;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final palette =
        masarPalettes[paletteIndex.clamp(0, masarPalettes.length - 1).toInt()];
    final useDark = darkMode && !highContrast;

    final green = highContrast ? const Color(0xFF155724) : palette.accent;
    final lime = highContrast ? const Color(0xFF2E7D32) : palette.highlight;
    final gold = highContrast ? const Color(0xFF8A5A00) : palette.gold;
    final sky = highContrast ? const Color(0xFF0E4A65) : palette.sky;

    final basePanel = useDark ? palette.darkPanel : palette.panel;
    final baseCanvas = useDark ? palette.darkCanvas : palette.canvas;
    final baseInk = useDark ? palette.darkInk : palette.ink;

    final neutral = highContrast
        ? const Color(0xFFF2F2F2)
        : Color.lerp(basePanel, baseCanvas, 0.58)!;
    final topSurface = highContrast
        ? Colors.white
        : Color.lerp(basePanel, baseCanvas, 0.16)!;
    final edgeColor = highContrast
        ? Colors.black54
        : Color.lerp(baseInk, baseCanvas, 0.52)!;

    final p = progress.clamp(0.0, 1.0).toDouble();
    final w = size.width;
    final h = size.height;
    final c = Offset(w / 2, h / 2);
    final full = Offset.zero & size;

    final bg = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topSurface, neutral],
      ).createShader(full);
    final edge = Paint()
      ..color = edgeColor.withAlpha(145)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..isAntiAlias = true;

    canvas.drawRect(full, bg);
    canvas.save();
    canvas.clipRect(full);

    switch (style) {
      case 0:
        final r = circleExpansionRadius(size, p);
        final rect = Rect.fromCircle(center: c, radius: r);
        final paint = Paint()
          ..shader = RadialGradient(colors: [lime, green]).createShader(rect);
        canvas.drawCircle(c, r, paint);
        break;
      case 1:
        final body = RRect.fromRectAndRadius(
            Rect.fromLTWH(w * .31, h * .08, w * .38, h * .82),
            Radius.circular(w * .08));
        canvas.drawRRect(body, Paint()..color = green.withAlpha(42));
        final rem = 1 - p;
        if (rem > .005) {
          final top = body.bottom - body.height * rem;
          final wax =
              Rect.fromLTRB(body.left + 2, top, body.right - 2, body.bottom - 2);
          canvas.save();
          canvas.clipRRect(body);
          canvas.drawRect(
              wax,
              Paint()
                ..shader = LinearGradient(
                  colors: [gold, lime, green],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ).createShader(wax));
          canvas.restore();
          final fy = math.max(h * .04, top - h * .06);
          final flame = Path()
            ..moveTo(c.dx, fy - h * .09)
            ..quadraticBezierTo(c.dx + w * .055, fy - h * .01, c.dx, fy + h * .05)
            ..quadraticBezierTo(c.dx - w * .055, fy - h * .01, c.dx, fy - h * .09)
            ..close();
          canvas.drawPath(flame, Paint()..color = gold);
        }
        canvas.drawRRect(body, edge);
        break;
      case 2:
        final height = h * p;
        if (height > 0) {
          final rect = Rect.fromLTWH(0, h - height, w, height);
          canvas.drawRect(
              rect,
              Paint()
                ..shader = LinearGradient(
                  colors: [lime, green],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ).createShader(full));
        }
        break;
      case 3:
        final frame = Path()
          ..moveTo(w * .16, h * .08)
          ..lineTo(w * .84, h * .08)
          ..cubicTo(w * .83, h * .30, w * .61, h * .39, c.dx, h * .5)
          ..cubicTo(w * .39, h * .61, w * .17, h * .70, w * .16, h * .92)
          ..lineTo(w * .84, h * .92)
          ..cubicTo(w * .83, h * .70, w * .61, h * .61, c.dx, h * .5)
          ..cubicTo(w * .39, h * .39, w * .17, h * .30, w * .16, h * .08)
          ..close();
        canvas.drawPath(frame, Paint()..color = const Color(0x227A955E));
        canvas.save();
        canvas.clipPath(frame);
        final top = h * .42 * (1 - p);
        if (top > 0) {
          final y = h * .08 + top;
          final path = Path()
            ..moveTo(w * .16, h * .08)
            ..lineTo(w * .84, h * .08)
            ..lineTo(c.dx + w * .34 * (1 - p), y)
            ..lineTo(c.dx - w * .34 * (1 - p), y)
            ..close();
          canvas.drawPath(path, Paint()..color = gold);
        }
        final bottom = h * .4 * p;
        if (bottom > 0) {
          final y = h * .92 - bottom;
          final path = Path()
            ..moveTo(w * .16, h * .92)
            ..lineTo(w * .84, h * .92)
            ..lineTo(c.dx + w * .34 * p, y)
            ..lineTo(c.dx - w * .34 * p, y)
            ..close();
          canvas.drawPath(path, Paint()..color = green);
        }
        canvas.restore();
        canvas.drawPath(frame, edge);
        break;
      case 4:
        final horizon = h * .7;
        canvas.drawRect(
            Rect.fromLTWH(0, horizon, w, h - horizon), Paint()..color = neutral);
        canvas.drawLine(Offset(0, horizon), Offset(w, horizon), edge);
        final r = math.min(w * .27, h * .56) * (.12 + .88 * p);
        canvas.drawCircle(Offset(c.dx, horizon), r, Paint()..color = gold);
        canvas.drawRect(
            Rect.fromLTWH(0, horizon, w, h - horizon), Paint()..color = neutral);
        break;
      case 5:
        const cols = 10, rows = 7;
        final gap = math.max(2.0, math.min(w, h) * .012);
        final cw = (w - gap * (cols - 1)) / cols;
        final ch = (h - gap * (rows - 1)) / rows;
        final count = (p * cols * rows).round();
        for (var i = 0; i < cols * rows; i++) {
          final rect = Rect.fromLTWH(
              (i % cols) * (cw + gap), (i ~/ cols) * (ch + gap), cw, ch);
          canvas.drawRRect(
              RRect.fromRectAndRadius(rect, Radius.circular(gap + 1)),
              Paint()
                ..color = i < count
                    ? (i ~/ cols).isEven
                        ? green
                        : lime
                    : green.withAlpha(28));
        }
        break;
      case 6:
        canvas.drawLine(Offset(w * .08, h * .9), Offset(w * .92, h * .9), edge);
        final top = h * (.88 - .72 * p);
        final stem = Path()
          ..moveTo(c.dx, h * .9)
          ..cubicTo(c.dx - w * .05, h * .62, c.dx + w * .05, h * .36, c.dx, top);
        canvas.drawPath(
            stem,
            Paint()
              ..color = green
              ..style = PaintingStyle.stroke
              ..strokeWidth = math.max(3.0, w * .012)
              ..strokeCap = StrokeCap.round);
        for (var i = 0; i < 6; i++) {
          if (p < (i + 1) / 7) continue;
          final y = h * (.78 - i * .105);
          final side = i.isEven ? -1.0 : 1.0;
          canvas.save();
          canvas.translate(c.dx + side * w * .12, y);
          canvas.rotate(side * -.4);
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset.zero, width: w * .25, height: h * .105),
              Paint()..color = i.isEven ? green : lime);
          canvas.restore();
        }
        if (p > .04) {
          canvas.drawCircle(
              Offset(c.dx, top), math.min(w, h) * .035, Paint()..color = gold);
        }
        break;
      case 7:
        canvas.drawRect(
            full,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [sky, neutral, topSurface],
              ).createShader(full));
        final auroraColors = [green, lime, sky, gold];
        for (var i = 0; i < auroraColors.length; i++) {
          final lane = i.toDouble();
          final x = w * (.08 + lane * .23);
          final curtain = Path()
            ..moveTo(x, h)
            ..cubicTo(x - w * .10, h * .72, x + w * .17, h * .45, x + w * .08, h * .08)
            ..cubicTo(x + w * .28, h * .37, x + w * .02, h * .70, x + w * .20, h);
          canvas.drawPath(
              curtain,
              Paint()
                ..color = neutral.withAlpha(110)
                ..style = PaintingStyle.stroke
                ..strokeWidth = math.max(5.0, w * .075)
                ..strokeCap = StrokeCap.round);
          canvas.save();
          canvas.clipRect(Rect.fromLTRB(0, h * (1 - p), w, h));
          canvas.drawPath(
              curtain,
              Paint()
                ..color = auroraColors[i].withAlpha(190)
                ..style = PaintingStyle.stroke
                ..strokeWidth = math.max(5.0, w * .075)
                ..strokeCap = StrokeCap.round);
          canvas.restore();
        }
        break;
      case 8:
        canvas.drawRect(full, Paint()..color = neutral);
        final flowerCenter = Offset(c.dx, h * .47);
        final stem = Path()
          ..moveTo(flowerCenter.dx, flowerCenter.dy + h * .04)
          ..cubicTo(c.dx - w * .03, h * .69, c.dx + w * .04, h * .83, c.dx, h * .97);
        canvas.drawPath(
            stem,
            Paint()
              ..color = green
              ..style = PaintingStyle.stroke
              ..strokeWidth = math.max(3.0, w * .018)
              ..strokeCap = StrokeCap.round);
        for (var i = 0; i < 2; i++) {
          canvas.save();
          canvas.translate(c.dx, h * (.72 + i * .10));
          canvas.rotate(i == 0 ? -.55 : math.pi + .55);
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset(0, -h * .035), width: w * .20, height: h * .085),
              Paint()..color = i == 0 ? lime : green);
          canvas.restore();
        }
        final bloom = .10 + .90 * p;
        for (var i = 0; i < 8; i++) {
          canvas.save();
          canvas.translate(flowerCenter.dx, flowerCenter.dy);
          canvas.rotate(i * math.pi / 4);
          final petalWidth = w * .105 * bloom;
          final petalLength = h * .19 * bloom;
          final petal = Rect.fromLTWH(
              -petalWidth / 2, -petalLength * .92, petalWidth, petalLength);
          canvas.drawRRect(
              RRect.fromRectAndRadius(petal, Radius.circular(petalWidth / 2)),
              Paint()..color = i.isEven ? gold : lime);
          canvas.restore();
        }
        canvas.drawCircle(flowerCenter,
            math.max(3.0, math.min(w, h) * .045), Paint()..color = gold);
        break;
      case 9:
        canvas.drawRect(full, Paint()..color = topSurface);
        const cols = 4, rows = 2;
        final gap = math.max(4.0, math.min(w, h) * .025);
        final px = w * .09, py = h * .1;
        final cw = (w - 2 * px - gap * (cols - 1)) / cols;
        final ch = (h - 2 * py - gap) / rows;
        final count = (p * cols * rows).round();
        for (var i = 0; i < cols * rows; i++) {
          final rect = Rect.fromLTWH(
              px + (i % cols) * (cw + gap), py + (i ~/ cols) * (ch + gap), cw, ch);
          canvas.drawRRect(
              RRect.fromRectAndRadius(rect, const Radius.circular(5)),
              Paint()..color = i < count ? gold : edgeColor.withAlpha(65));
        }
        canvas.drawRRect(
            RRect.fromRectAndRadius(full, const Radius.circular(16)), edge);
        break;
      case 10:
        canvas.drawRect(full, Paint()..color = neutral);
        break;
      case 11:
      case 12:
      case 13:
        final route = timerOrbitPath(style, size);
        final metrics = route.computeMetrics().toList();
        if (metrics.isNotEmpty) {
          final metric = metrics.first;
          final rail = Paint()
            ..color = edgeColor.withAlpha(75)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(3.0, math.min(w, h) * .018)
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;
          canvas.drawPath(route, rail);
          if (p > 0) {
            final completed =
                completedOrbitPath(route, p, reverse: reverseOrbitDirection);
            canvas.drawPath(
                completed,
                Paint()
                  ..color = green
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = math.max(3.5, math.min(w, h) * .024)
                  ..strokeCap = StrokeCap.round
                  ..strokeJoin = StrokeJoin.round);
          }
          final markerOffset = reverseOrbitDirection
              ? math.max(0.0, metric.length * (1 - p) - .001)
              : (p >= 1 ? math.max(0.0, metric.length - .001) : metric.length * p);
          final tangent = metric.getTangentForOffset(markerOffset);
          if (tangent != null) {
            final radius = math.max(4.0, math.min(w, h) * .035);
            canvas.drawCircle(tangent.position, radius * 1.8,
                Paint()..color = green.withAlpha(48));
            canvas.drawCircle(
                tangent.position, radius, Paint()..color = green);
            canvas.drawCircle(
                tangent.position, radius * .38, Paint()..color = topSurface);
          }
        }
        break;
      // -----------------------------------------------------------------------
      // NEW INNOVATIVE & 3D STYLES (14..19)
      // -----------------------------------------------------------------------
      case 14:
        _paintPulseExpansion(canvas, size, c, p, green, lime, gold, topSurface);
        break;
      case 15:
        _paint3DCubeMonolith(
            canvas, size, p, green, lime, gold, sky, baseInk, topSurface);
        break;
      case 16:
        _paint3DGyroscope(canvas, size, c, p, green, lime, gold, sky, edgeColor);
        break;
      case 17:
        _paint3DHourglass(canvas, size, c, p, green, lime, gold, edgeColor);
        break;
      case 18:
        _paint3DPyramid(canvas, size, p, green, lime, gold, sky, edgeColor);
        break;
      case 19:
        _paint3DHorizonRipples(canvas, size, p, green, lime, sky, gold);
        break;
      default:
        canvas.drawRect(full, Paint()..color = neutral);
    }
    canvas.restore();
  }

  /// Style 14: Overshoot-and-settle heartbeat pulse circle that grows from
  /// a tiny dot to fill the entire screen as time completes.
  void _paintPulseExpansion(
    Canvas canvas,
    Size size,
    Offset c,
    double p,
    Color green,
    Color lime,
    Color gold,
    Color topSurface,
  ) {
    final radius = pulsingCircleRadius(size, p, beatPhase);
    final minDim = math.min(size.width, size.height);

    // Radiating echo shockwaves on each beat
    for (var ring = 0; ring < 2; ring++) {
      final ringPhase = (beatPhase + ring * 0.45) % 1.0;
      final echoRadius = radius + ringPhase * minDim * 0.22 * (1.0 - p * 0.65);
      final echoAlpha = ((1.0 - ringPhase) * 85 * (1.0 - p * 0.6)).round().clamp(0, 255);
      if (echoAlpha > 2) {
        canvas.drawCircle(
          c,
          echoRadius,
          Paint()
            ..color = green.withAlpha(echoAlpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.5, minDim * 0.008),
        );
      }
    }

    // Main volumetric glowing sphere
    final sphereRect = Rect.fromCircle(center: c, radius: radius);
    final corePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.25, -0.25),
        radius: 0.95,
        colors: [
          Color.lerp(topSurface, lime, 0.55)!,
          lime,
          green,
          Color.lerp(green, gold, p * 0.35)!,
        ],
        stops: const [0.0, 0.35, 0.78, 1.0],
      ).createShader(sphereRect);
    canvas.drawCircle(c, radius, corePaint);

    // Subtle specular rim highlight
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..color = topSurface.withAlpha(110)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, minDim * 0.007),
    );
  }

  /// Style 15: 3D Rotating Time Monolith Cube with an inner glowing energy fill.
  void _paint3DCubeMonolith(
    Canvas canvas,
    Size size,
    double p,
    Color green,
    Color lime,
    Color gold,
    Color sky,
    Color baseInk,
    Color topSurface,
  ) {
    final angleY = ambientPhase * math.pi * 2 + p * math.pi * 0.8;
    final angleX = 0.48 + math.sin(ambientPhase * math.pi * 2) * 0.12;

    List<Vec3> makeBox(double hx, double hyTop, double hyBottom, double hz) => [
          Vec3(-hx, hyTop, -hz),
          Vec3(hx, hyTop, -hz),
          Vec3(hx, hyBottom, -hz),
          Vec3(-hx, hyBottom, -hz),
          Vec3(-hx, hyTop, hz),
          Vec3(hx, hyTop, hz),
          Vec3(hx, hyBottom, hz),
          Vec3(-hx, hyBottom, hz),
        ];

    const faces = [
      [0, 1, 2, 3], // back
      [5, 4, 7, 6], // front
      [4, 0, 3, 7], // left
      [1, 5, 6, 2], // right
      [4, 5, 1, 0], // top
      [3, 2, 6, 7], // bottom
    ];

    Vec3 transform(Vec3 v) => v.rotateY(angleY).rotateX(angleX);

    // 1. Draw inner filled energy cube proportional to progress p
    if (p > 0.01) {
      final fillTop = 0.78 - 1.56 * p;
      final innerVerts =
          makeBox(0.70, fillTop, 0.78, 0.70).map(transform).toList();
      final innerSorted = <_Face3D>[];
      for (final f in faces) {
        final v0 = innerVerts[f[0]], v1 = innerVerts[f[1]], v2 = innerVerts[f[2]];
        final normal = (v1 - v0).cross(v2 - v0);
        final avgZ = (v0.z + v1.z + v2.z + innerVerts[f[3]].z) * 0.25;
        innerSorted.add(_Face3D(f, normal, avgZ));
      }
      innerSorted.sort((a, b) => b.avgZ.compareTo(a.avgZ));
      for (final face in innerSorted) {
        if (face.normal.z > 0.05) continue;
        final path = Path()
          ..moveTo(projectPoint3D(innerVerts[face.indices[0]], size, scale: 0.92).dx,
              projectPoint3D(innerVerts[face.indices[0]], size, scale: 0.92).dy);
        for (var k = 1; k < 4; k++) {
          final pt = projectPoint3D(innerVerts[face.indices[k]], size, scale: 0.92);
          path.lineTo(pt.dx, pt.dy);
        }
        path.close();
        final baseCol = Color.lerp(green, gold, p * 0.45)!;
        canvas.drawPath(
            path, Paint()..color = shadeColor3D(baseCol, face.normal).withAlpha(225));
      }
    }

    // 2. Draw outer glass cube edges & subtle front-face reflections
    final outerVerts = makeBox(0.82, -0.82, 0.82, 0.82).map(transform).toList();
    final outerProjected =
        outerVerts.map((v) => projectPoint3D(v, size, scale: 0.92)).toList();

    for (final f in faces) {
      final v0 = outerVerts[f[0]], v1 = outerVerts[f[1]], v2 = outerVerts[f[2]];
      final normal = (v1 - v0).cross(v2 - v0);
      if (normal.z <= 0) {
        final path = Path()
          ..moveTo(outerProjected[f[0]].dx, outerProjected[f[0]].dy)
          ..lineTo(outerProjected[f[1]].dx, outerProjected[f[1]].dy)
          ..lineTo(outerProjected[f[2]].dx, outerProjected[f[2]].dy)
          ..lineTo(outerProjected[f[3]].dx, outerProjected[f[3]].dy)
          ..close();
        canvas.drawPath(path, Paint()..color = sky.withAlpha(32));
      }
    }

    const edges = [
      [0, 1], [1, 2], [2, 3], [3, 0],
      [4, 5], [5, 6], [6, 7], [7, 4],
      [0, 4], [1, 5], [2, 6], [3, 7],
    ];
    final wirePaint = Paint()
      ..color = baseInk.withAlpha(155)
      ..strokeWidth = math.max(1.4, math.min(size.width, size.height) * 0.007)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final e in edges) {
      canvas.drawLine(outerProjected[e[0]], outerProjected[e[1]], wirePaint);
    }
  }

  /// Style 16: 3D Gimbal Gyroscope Rings with depth-sorted arcs & glowing core.
  void _paint3DGyroscope(
    Canvas canvas,
    Size size,
    Offset c,
    double p,
    Color green,
    Color lime,
    Color gold,
    Color sky,
    Color edgeColor,
  ) {
    final minDim = math.min(size.width, size.height);
    final t = ambientPhase * math.pi * 2;

    void drawRingHalf(double radius, double rx, double ry, Color col,
        double progressArc, bool frontHalf) {
      const steps = 48;
      final points = <Vec3>[];
      for (var i = 0; i <= steps; i++) {
        final a = (i / steps) * math.pi * 2;
        final v = Vec3(math.cos(a) * radius, math.sin(a) * radius, 0)
            .rotateX(rx)
            .rotateY(ry);
        points.add(v);
      }
      for (var i = 0; i < steps; i++) {
        final v0 = points[i], v1 = points[i + 1];
        final isFront = (v0.z + v1.z) * 0.5 <= 0;
        if (isFront != frontHalf) continue;
        final isActive = (i / steps) <= progressArc;
        final p0 = projectPoint3D(v0, size, scale: 1.0);
        final p1 = projectPoint3D(v1, size, scale: 1.0);
        final alpha = isActive
            ? (isFront ? 240 : 100)
            : (isFront ? 70 : 28);
        canvas.drawLine(
          p0,
          p1,
          Paint()
            ..color = (isActive ? col : edgeColor).withAlpha(alpha)
            ..strokeWidth = (isFront ? 3.2 : 1.8) * (minDim / 240).clamp(0.7, 1.8)
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    drawRingHalf(1.05, 0.55 + t, 0.25 + t * 0.5, green, p, false);
    drawRingHalf(0.80, -0.45 + t * 0.7, 0.85 - t, lime, math.min(1.0, p * 1.15), false);
    drawRingHalf(0.55, 1.1 - t * 0.8, 0.35 + t * 1.2, gold, p, false);

    // Central 3D shaded orb
    final pulse = 1.0 + heartbeatPulseEnvelope(beatPhase) * 0.14;
    final coreR = minDim * (0.075 + 0.085 * p) * pulse;
    final coreRect = Rect.fromCircle(center: c, radius: coreR);
    canvas.drawCircle(
      c,
      coreR * 1.45,
      Paint()..color = green.withAlpha(45),
    );
    canvas.drawCircle(
      c,
      coreR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.35),
          colors: [Colors.white, lime, green],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(coreRect),
    );

    drawRingHalf(1.05, 0.55 + t, 0.25 + t * 0.5, green, p, true);
    drawRingHalf(0.80, -0.45 + t * 0.7, 0.85 - t, lime, math.min(1.0, p * 1.15), true);
    drawRingHalf(0.55, 1.1 - t * 0.8, 0.35 + t * 1.2, gold, p, true);
  }

  /// Style 17: 3D Volumetric Glass Hourglass with perspective ellipses & particles.
  void _paint3DHourglass(
    Canvas canvas,
    Size size,
    Offset c,
    double p,
    Color green,
    Color lime,
    Color gold,
    Color edgeColor,
  ) {
    final w = size.width;
    final h = size.height;
    final minDim = math.min(w, h);
    final topY = h * 0.14;
    final botY = h * 0.86;
    final rxTop = minDim * 0.28;
    final ryTop = minDim * 0.075;

    // Top sand cone
    final rem = (1.0 - p).clamp(0.0, 1.0);
    if (rem > 0.02) {
      final sandTopY = c.dy - (c.dy - topY) * rem;
      final sandRx = rxTop * rem;
      final sandRy = ryTop * rem;
      final topCone = Path()
        ..moveTo(c.dx - sandRx, sandTopY)
        ..lineTo(c.dx + sandRx, sandTopY)
        ..lineTo(c.dx, c.dy)
        ..close();
      canvas.drawPath(topCone, Paint()..color = gold.withAlpha(210));
      canvas.drawOval(
        Rect.fromCenter(center: Offset(c.dx, sandTopY), width: sandRx * 2, height: sandRy * 2),
        Paint()..color = Color.lerp(gold, Colors.white, 0.28)!,
      );
    }

    // Falling stream & particles
    if (p > 0.01 && p < 0.99) {
      canvas.drawLine(
        Offset(c.dx, c.dy),
        Offset(c.dx, botY - (botY - c.dy) * p * 0.85),
        Paint()
          ..color = gold.withAlpha(210)
          ..strokeWidth = math.max(1.5, minDim * 0.01),
      );
      for (var i = 0; i < 4; i++) {
        final dropT = (ambientPhase * 3 + i * 0.25) % 1.0;
        final dy = c.dy + dropT * (botY - c.dy) * (1.0 - p * 0.6);
        canvas.drawCircle(
          Offset(c.dx + math.sin(dropT * 12 + i) * 2.0, dy),
          math.max(1.4, minDim * 0.009),
          Paint()..color = lime,
        );
      }
    }

    // Bottom rising cone
    if (p > 0.01) {
      final pileH = (botY - c.dy) * 0.85 * p;
      final botCone = Path()
        ..moveTo(c.dx - rxTop * (0.25 + 0.72 * p), botY)
        ..lineTo(c.dx + rxTop * (0.25 + 0.72 * p), botY)
        ..lineTo(c.dx, botY - pileH)
        ..close();
      canvas.drawPath(
        botCone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [lime, green],
          ).createShader(Rect.fromLTWH(c.dx - rxTop, botY - pileH, rxTop * 2, pileH + 1)),
      );
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(c.dx, botY),
            width: rxTop * (0.5 + 1.44 * p),
            height: ryTop * (0.5 + 1.44 * p)),
        Paint()..color = green.withAlpha(190),
      );
    }

    // 3D Glass outer silhouette & perspective rims
    final glassStroke = Paint()
      ..color = edgeColor.withAlpha(165)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.6, minDim * 0.008);
    canvas.drawOval(
        Rect.fromCenter(center: Offset(c.dx, topY), width: rxTop * 2, height: ryTop * 2),
        glassStroke);
    canvas.drawOval(
        Rect.fromCenter(center: Offset(c.dx, botY), width: rxTop * 2, height: ryTop * 2),
        glassStroke);
    canvas.drawLine(Offset(c.dx - rxTop, topY), Offset(c.dx, c.dy), glassStroke);
    canvas.drawLine(Offset(c.dx + rxTop, topY), Offset(c.dx, c.dy), glassStroke);
    canvas.drawLine(Offset(c.dx - rxTop, botY), Offset(c.dx, c.dy), glassStroke);
    canvas.drawLine(Offset(c.dx + rxTop, botY), Offset(c.dx, c.dy), glassStroke);
  }

  /// Style 18: 3D Rotating Crystal Octahedron / Pyramid with rising progress core.
  void _paint3DPyramid(
    Canvas canvas,
    Size size,
    double p,
    Color green,
    Color lime,
    Color gold,
    Color sky,
    Color edgeColor,
  ) {
    final angleY = ambientPhase * math.pi * 2;
    const angleX = 0.28;
    const rawVerts = [
      Vec3(0, -1.05, 0), // top apex
      Vec3(0, 1.05, 0), // bottom apex
      Vec3(0.88, 0, 0),
      Vec3(0, 0, 0.88),
      Vec3(-0.88, 0, 0),
      Vec3(0, 0, -0.88),
    ];
    final verts =
        rawVerts.map((v) => v.rotateY(angleY).rotateX(angleX)).toList();
    const tris = [
      [0, 2, 3],
      [0, 3, 4],
      [0, 4, 5],
      [0, 5, 2],
      [1, 3, 2],
      [1, 4, 3],
      [1, 5, 4],
      [1, 2, 5],
    ];

    final sorted = <_Face3D>[];
    for (final f in tris) {
      final v0 = verts[f[0]], v1 = verts[f[1]], v2 = verts[f[2]];
      final normal = (v1 - v0).cross(v2 - v0);
      final avgZ = (v0.z + v1.z + v2.z) / 3.0;
      sorted.add(_Face3D(f, normal, avgZ));
    }
    sorted.sort((a, b) => b.avgZ.compareTo(a.avgZ));

    for (final face in sorted) {
      if (face.normal.z > 0.05) continue;
      final p0 = projectPoint3D(verts[face.indices[0]], size, scale: 0.95);
      final p1 = projectPoint3D(verts[face.indices[1]], size, scale: 0.95);
      final p2 = projectPoint3D(verts[face.indices[2]], size, scale: 0.95);
      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();

      final baseCol = Color.lerp(sky, green, 0.35 + p * 0.65)!;
      canvas.drawPath(
          path, Paint()..color = shadeColor3D(baseCol, face.normal).withAlpha(210));
      canvas.drawPath(
          path,
          Paint()
            ..color = Color.lerp(edgeColor, gold, p * 0.5)!.withAlpha(140)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2);
    }
  }

  /// Style 19: 3D Perspective Horizon Ripples advancing toward the viewer.
  void _paint3DHorizonRipples(
    Canvas canvas,
    Size size,
    double p,
    Color green,
    Color lime,
    Color sky,
    Color gold,
  ) {
    final w = size.width;
    final h = size.height;
    final horizonY = h * 0.28;
    final vp = Offset(w * 0.5, horizonY);

    // Subtle horizon glow proportional to progress
    final sunR = math.min(w, h) * (0.08 + 0.16 * p);
    canvas.drawCircle(
      vp,
      sunR,
      Paint()
        ..shader = RadialGradient(
          colors: [gold.withAlpha(220), lime.withAlpha(90), Colors.transparent],
        ).createShader(Rect.fromCircle(center: vp, radius: sunR)),
    );

    // Perspective radial guide lines
    const rays = 9;
    for (var i = 0; i < rays; i++) {
      final frac = (i / (rays - 1)) * 2 - 1;
      final endX = w * 0.5 + frac * w * 0.85;
      canvas.drawLine(
        vp,
        Offset(endX, h),
        Paint()
          ..color = sky.withAlpha(95)
          ..strokeWidth = 1.0,
      );
    }

    // Advancing 3D concentric arcs
    const ringCount = 8;
    for (var i = 0; i < ringCount; i++) {
      final z = ((i / ringCount) + ambientPhase) % 1.0;
      final perspectiveY = horizonY + math.pow(z, 2.2) * (h - horizonY);
      final halfW = w * (0.06 + math.pow(z, 1.5) * 0.65);
      final active = (1.0 - i / ringCount) <= p + 0.12;
      final alpha = (z * 210).round().clamp(15, 220);
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(w * 0.5, perspectiveY),
          width: halfW * 2,
          height: halfW * 0.24,
        ),
        0,
        math.pi,
        false,
        Paint()
          ..color = (active ? green : sky).withAlpha(alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 + z * 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant TimerShapePainter old) =>
      old.progress != progress ||
      old.style != style ||
      old.paletteIndex != paletteIndex ||
      old.highContrast != highContrast ||
      old.darkMode != darkMode ||
      old.reverseOrbitDirection != reverseOrbitDirection ||
      old.beatPhase != beatPhase ||
      old.ambientPhase != ambientPhase;
}

class _Face3D {
  const _Face3D(this.indices, this.normal, this.avgZ);
  final List<int> indices;
  final Vec3 normal;
  final double avgZ;
}
