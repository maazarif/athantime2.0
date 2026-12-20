import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'astro.dart';

/// Colours of the whole screen for a given sun altitude.
class SkyTheme {
  final Color top, mid, bot, ink, soft, hi, line, glass, accent;
  final bool light;
  final double starAlpha;
  const SkyTheme({
    required this.top, required this.mid, required this.bot, required this.ink,
    required this.soft, required this.hi, required this.line, required this.glass,
    required this.accent, required this.light, required this.starAlpha,
  });

  static const _keys = <(double, int, int, int)>[
    (-90, 0xFF08101F, 0xFF141E3A, 0xFF211E44),
    (-18, 0xFF0C1730, 0xFF1B2A4E, 0xFF2E2A5A),
    (-8, 0xFF1A2D52, 0xFF3A3F70, 0xFF5A4A7C),
    (-2, 0xFF2A4272, 0xFF6A5A86, 0xFFC58A86),
    (2, 0xFF32507E, 0xFF8A6C8E, 0xFFEFA77B),
    (8, 0xFF2A6FAA, 0xFF6FA6CC, 0xFFF3D2B0),
    (16, 0xFF2378B5, 0xFF5DB8E6, 0xFFEAF6FC),
    (90, 0xFF1F70AD, 0xFF58B2E2, 0xFFF2F9FD),
  ];

  factory SkyTheme.forAltitude(double alt) {
    var top = const Color(0xFF0C1730), mid = const Color(0xFF1B2A4E), bot = const Color(0xFF2E2A5A);
    for (var i = 0; i < _keys.length - 1; i++) {
      final a = _keys[i], b = _keys[i + 1];
      if (alt >= a.$1 && alt <= b.$1) {
        final t = (alt - a.$1) / (b.$1 - a.$1);
        top = Color.lerp(Color(a.$2), Color(b.$2), t)!;
        mid = Color.lerp(Color(a.$3), Color(b.$3), t)!;
        bot = Color.lerp(Color(a.$4), Color(b.$4), t)!;
        break;
      }
    }
    final light = alt > 9;
    const dark = Color(0xFF0D1B2A);
    return SkyTheme(
      top: top, mid: mid, bot: bot, light: light,
      ink: light ? dark : Colors.white,
      soft: light ? dark.withValues(alpha: .62) : Colors.white.withValues(alpha: .7),
      hi: Colors.white.withValues(alpha: light ? .55 : .12),
      line: light ? dark.withValues(alpha: .14) : Colors.white.withValues(alpha: .2),
      glass: Colors.white.withValues(alpha: light ? .35 : .09),
      accent: light ? dark : (alt > -6 ? const Color(0xFFFFD9A8) : const Color(0xFFB9C8FF)),
      starAlpha: ((-alt - 5) / 8).clamp(0.0, 1.0),
    );
  }

  static final night = SkyTheme.forAltitude(-30);
}

/// Full-screen gradient with stars.
class SkyBackground extends StatelessWidget {
  final SkyTheme theme;
  const SkyBackground({super.key, required this.theme});
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(seconds: 2),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [theme.top, theme.mid, theme.bot], stops: const [0, .55, 1],
          ),
        ),
        child: CustomPaint(painter: _StarsPainter(theme.starAlpha), size: Size.infinite),
      );
}

class _StarsPainter extends CustomPainter {
  final double alpha;
  _StarsPainter(this.alpha);
  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0) return;
    final r = math.Random(11);
    final n = (size.width * .35).round();
    final p = Paint()..color = Colors.white;
    for (var i = 0; i < n; i++) {
      final x = r.nextDouble(), y = r.nextDouble() * .5, rad = r.nextDouble() * 1.1 + .35, a = r.nextDouble() * .7 + .25;
      p.color = Colors.white.withValues(alpha: (a * (1 - y / .55) * alpha).clamp(0.0, 1.0));
      canvas.drawCircle(Offset(x * size.width, y * size.height), rad, p);
    }
  }

  @override
  bool shouldRepaint(_StarsPainter old) => old.alpha != alpha;
}

/// Today's sun path, horizon, prayer ticks, and the sun and moon where they really are.
class SkyPainter extends CustomPainter {
  final double lat, lng;
  final DateTime now;
  final List<Prayer> today;
  final SkyTheme theme;
  SkyPainter({required this.lat, required this.lng, required this.now, required this.today, required this.theme});

  static const _bottomPad = 26.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, horizon = h - _bottomPad, top = 44.0;
    final south = lat < 0;
    final rise = today[1].time, set = today[4].time;
    var azScale = math.pi / 2;
    if (rise != null && set != null) {
      final rz = bodyPos(rise, lat, lng, sunCoords).az, sz = bodyPos(set, lat, lng, sunCoords).az;
      azScale = [math.pi / 3, rz.abs(), sz.abs()].reduce(math.max);
    }
    Offset project(({double az, double alt}) p) {
      var a = p.az;
      if (south) a = a > 0 ? math.pi - a : -math.pi - a;
      final xn = (a / azScale).clamp(-1.15, 1.15);
      final y = p.alt >= 0
          ? horizon - (horizon - top) * math.pow(math.min(p.alt, 90) / 90, 0.62)
          : horizon - p.alt * 5;
      return Offset(w / 2 + xn * (w / 2 - 46), y);
    }

    final ink = theme.light ? const Color(0xFF0D1B2A) : Colors.white;

    // horizon
    canvas.drawLine(Offset(16, horizon), Offset(w - 16, horizon),
        Paint()..color = ink.withValues(alpha: .28)..strokeWidth = 1);

    // sun path, dotted
    if (rise != null && set != null) {
      final dot = Paint()..color = ink.withValues(alpha: theme.light ? .35 : .25);
      Offset? last;
      for (var t = rise; !t.isAfter(set); t = t.add(const Duration(minutes: 3))) {
        var q = project(bodyPos(t, lat, lng, sunCoords));
        q = Offset(q.dx, math.min(q.dy, horizon));
        if (last == null || (q - last).distance >= 7) {
          canvas.drawCircle(q, .9, dot);
          last = q;
        }
      }
      final tick = Paint()..color = ink.withValues(alpha: .55);
      for (final k in ['sunrise', 'dhuhr', 'asr', 'maghrib']) {
        final p = today.firstWhere((x) => x.key == k);
        if (p.time == null) continue;
        final q = project(bodyPos(p.time!, lat, lng, sunCoords));
        canvas.drawCircle(Offset(q.dx, math.min(q.dy, horizon)), 2.6, tick);
      }
    }

    final sp = bodyPos(now, lat, lng, sunCoords), mp = bodyPos(now, lat, lng, moonCoords);
    final sun = project(sp), moon = project(mp);
    final ill = moonIllumination(now);
    double glowFade(double alt) => ((alt + 7) / 8).clamp(0.0, 1.0);
    final warm = (sp.alt / 10).clamp(0.0, 1.0);

    // glows (not clipped, so they fade softly past the horizon)
    if (ill.fraction >= .02 && sp.alt <= 0) {
      final a = glowFade(mp.alt) * (.3 + ill.fraction * .7);
      _glow(canvas, moon, 57, const Color(0xFFCFE0F0), .35 * a, .45);
    }
    _glow(canvas, sun, 80, Color.lerp(const Color(0xFFFFB070), const Color(0xFFFFF4C8), warm)!, .55 * glowFade(sp.alt) * .9, .35);

    // discs, cut at the horizon like a real sunrise or sunset
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-2000, -2000, w + 2000, horizon));
    if (ill.fraction >= .02 && mp.alt > -1.5) {
      canvas.save();
      canvas.translate(moon.dx, moon.dy);
      if (sp.alt <= 0) canvas.drawCircle(Offset.zero, 30, Paint()..color = Colors.white.withValues(alpha: .08));
      canvas.drawPath(moonPath(ill.phase, 30, south),
          Paint()..color = const Color(0xFFE6EAEC).withValues(alpha: sp.alt > 0 ? .55 : 1));
      canvas.restore();
    }
    if (sp.alt > -1.5) {
      canvas.drawCircle(sun, 32, Paint()..color = Color.lerp(const Color(0xFFFFC48A), const Color(0xFFF6F3EA), warm)!);
    }
    canvas.restore();
  }

  void _glow(Canvas c, Offset at, double r, Color color, double alpha, double inner) {
    if (alpha <= 0) return;
    final rect = Rect.fromCircle(center: at, radius: r);
    c.drawCircle(at, r, Paint()
      ..shader = RadialGradient(colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)], stops: [inner, 1])
          .createShader(rect));
  }

  /// The lit part of the moon. [phase] 0 new → .5 full → 1 new.
  static Path moonPath(double phase, double r, bool flip) {
    final k = math.cos(phase * 2 * math.pi), rx = k.abs() * r, gibbous = k < 0;
    var right = phase < .5;
    if (flip) right = !right;
    final term = right ? gibbous : !gibbous;
    return Path()
      ..moveTo(0, -r)
      ..arcToPoint(Offset(0, r), radius: Radius.circular(r), clockwise: right)
      ..arcToPoint(Offset(0, -r), radius: Radius.elliptical(math.max(rx, .01), r), clockwise: term)
      ..close();
  }

  @override
  bool shouldRepaint(SkyPainter old) =>
      old.now != now || old.lat != lat || old.lng != lng || old.today != today || old.theme.light != theme.light;
}
