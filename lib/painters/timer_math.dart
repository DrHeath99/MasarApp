import 'dart:math' as math;
import 'dart:ui';

String clock(int milliseconds) {
  final seconds = (math.max(0, milliseconds) + 999) ~/ 1000;
  final hours = (seconds ~/ 3600).toString().padLeft(2, '0');
  final minutes = ((seconds ~/ 60) % 60).toString().padLeft(2, '0');
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return '$hours:$minutes:$rest';
}

int remainingAt(int anchorMilliseconds, int elapsedMilliseconds) =>
    math.max(0, anchorMilliseconds - math.max(0, elapsedMilliseconds)).toInt();

double progressOf(int totalMilliseconds, int leftMilliseconds) {
  if (totalMilliseconds <= 0) return 0;
  return (1 - math.max(0, leftMilliseconds) / totalMilliseconds)
      .clamp(0.0, 1.0)
      .toDouble();
}

double circleExpansionRadius(Size size, double progress) {
  final p = progress.clamp(0.0, 1.0).toDouble();
  final minRadius = (math.min(size.width, size.height) * .02).toDouble();
  final maxRadius =
      math.sqrt(size.width * size.width + size.height * size.height) * .5;
  return (minRadius + (maxRadius - minRadius) * p)
      .clamp(minRadius, maxRadius)
      .toDouble();
}

/// Computes an organic overshoot-and-settle pulse impulse in `[0.0, 1.0+]`.
/// Within each beat cycle (`phase` in `0..1`), the value surges past the target
/// (`1 -> 2.5 -> 2` style elastic swell) and settles smoothly back to baseline.
double heartbeatPulseEnvelope(double phase) {
  final t = phase.clamp(0.0, 1.0);
  if (t < 0.18) {
    // Fast systolic swell up to peak overshoot (1.0)
    final u = t / 0.18;
    return math.sin(u * math.pi * 0.5);
  }
  // Damped elastic settle back toward 0 with a subtle secondary rebound
  final decayT = (t - 0.18) / 0.82;
  return math.exp(-4.2 * decayT) * math.cos(decayT * math.pi * 1.45);
}

/// Computes the pulsing expansion radius that grows from a small dot to fill
/// the entire canvas while pulsing forward with an overshoot-and-settle beat.
double pulsingCircleRadius(Size size, double progress, double beatPhase) {
  final p = progress.clamp(0.0, 1.0).toDouble();
  final minDim = math.min(size.width, size.height);
  final minRadius = (minDim * 0.045).toDouble();
  final maxRadius =
      math.sqrt(size.width * size.width + size.height * size.height) * 0.54;
  final baseRadius = minRadius + (maxRadius - minRadius) * p;
  // Pulse amplitude scales smoothly so it stays visible when small and eases
  // out cleanly as the circle approaches full-screen coverage.
  final envelope = heartbeatPulseEnvelope(beatPhase);
  final amplitude = minDim * (0.045 + 0.035 * (1.0 - p * 0.6)) * (1.0 - p * 0.75);
  return (baseRadius + envelope * amplitude)
      .clamp(minRadius * 0.75, maxRadius * 1.05)
      .toDouble();
}

double visualProgressOf(double timerProgress, int speedIndex, bool reversed) {
  final p = timerProgress.clamp(0.0, 1.0).toDouble();
  final exponent = speedIndex == 0 ? 1.35 : (speedIndex == 2 ? 0.74 : 1.0);
  final eased = math.pow(p, exponent).toDouble().clamp(0.0, 1.0).toDouble();
  return reversed ? 1.0 - eased : eased;
}

bool shouldReduceMotion({
  required bool userPreference,
  required bool systemPreference,
}) =>
    userPreference || systemPreference;

Duration accessibleMotionDuration(
  Duration normal, {
  required bool userPreference,
  required bool systemPreference,
}) =>
    shouldReduceMotion(
            userPreference: userPreference, systemPreference: systemPreference)
        ? Duration.zero
        : normal;

Path timerOrbitPath(int style, Size size) {
  final w = size.width;
  final h = size.height;
  final margin = math.min(w, h) * .11;
  final area = Rect.fromLTRB(margin, margin, w - margin, h - margin);
  final center = Offset(w / 2, h / 2);
  final path = Path();
  switch (style) {
    case 11:
      final radius = math.min(area.width, area.height) * .46;
      path.addOval(Rect.fromCircle(center: center, radius: radius));
      break;
    case 12:
      path.addRRect(RRect.fromRectAndRadius(
          area, Radius.circular(math.min(w, h) * .11)));
      break;
    case 13:
      final rx = area.width * .43;
      final ry = area.height * .36;
      path.moveTo(center.dx, center.dy);
      path.cubicTo(center.dx + rx * .55, center.dy - ry,
          center.dx + rx, center.dy - ry * .55, center.dx + rx, center.dy);
      path.cubicTo(center.dx + rx, center.dy + ry * .55,
          center.dx + rx * .55, center.dy + ry, center.dx, center.dy);
      path.cubicTo(center.dx - rx * .55, center.dy - ry,
          center.dx - rx, center.dy - ry * .55, center.dx - rx, center.dy);
      path.cubicTo(center.dx - rx, center.dy + ry * .55,
          center.dx - rx * .55, center.dy + ry, center.dx, center.dy);
      path.close();
      break;
  }
  return path;
}

Path completedOrbitPath(Path route, double progress, {bool reverse = false}) {
  final metrics = route.computeMetrics().toList();
  if (metrics.isEmpty) return Path();
  final metric = metrics.first;
  final p = progress.clamp(0.0, 1.0).toDouble();
  if (p <= 0) return Path();
  if (p >= 1) return route;
  final start = reverse ? metric.length * (1 - p) : 0.0;
  final end = reverse ? metric.length : metric.length * p;
  return metric.extractPath(start, end);
}

// ---------------------------------------------------------------------------
// Lightweight 3D Projection & Lighting Engine for CustomPainter
// ---------------------------------------------------------------------------

class Vec3 {
  const Vec3(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;

  Vec3 cross(Vec3 o) => Vec3(
        y * o.z - z * o.y,
        z * o.x - x * o.z,
        x * o.y - y * o.x,
      );

  Vec3 normalized() {
    final len = math.sqrt(x * x + y * y + z * z);
    if (len < 1e-6) return const Vec3(0, 0, 1);
    return Vec3(x / len, y / len, z / len);
  }

  Vec3 rotateX(double a) {
    final c = math.cos(a), s = math.sin(a);
    return Vec3(x, y * c - z * s, y * s + z * c);
  }

  Vec3 rotateY(double a) {
    final c = math.cos(a), s = math.sin(a);
    return Vec3(x * c + z * s, y, -x * s + z * c);
  }

  Vec3 rotateZ(double a) {
    final c = math.cos(a), s = math.sin(a);
    return Vec3(x * c - y * s, x * s + y * c, z);
  }
}

Offset projectPoint3D(Vec3 v, Size size, {double scale = 1.0, double fov = 3.8}) {
  final zSafe = (fov + v.z).clamp(0.6, 20.0);
  final factor = (fov / zSafe) * math.min(size.width, size.height) * 0.34 * scale;
  return Offset(size.width * 0.5 + v.x * factor, size.height * 0.5 + v.y * factor);
}

Color shadeColor3D(Color base, Vec3 normal, {Vec3 lightDir = const Vec3(-0.45, -0.65, 0.62)}) {
  final n = normal.normalized();
  final l = lightDir.normalized();
  final diffuse = n.dot(l).clamp(0.0, 1.0);
  final ambient = 0.38;
  final intensity = (ambient + diffuse * 0.62).clamp(0.25, 1.0);
  if (intensity >= 0.72) {
    return Color.lerp(base, const Color(0xFFFFFFFF), (intensity - 0.72) * 0.65)!;
  }
  return Color.lerp(const Color(0xFF0A1016), base, intensity / 0.72)!;
}
