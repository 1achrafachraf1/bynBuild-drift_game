import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'engine.dart';
import 'sim.dart';
import 'track.dart';

class _It {
  _It(this.depth, this.draw);
  final double depth;
  final VoidCallback draw;
}

class GamePainter extends CustomPainter {
  GamePainter(this.s, this.body) : super(repaint: s);
  final Sim s;
  final int body;
  final _rnd = Random();

  @override
  void paint(Canvas canvas, Size size) {
    final cam = Cam()..set(s.camX, s.camY, s.camZ, s.camYaw);
    final r = Rn(canvas, size, cam, focalMul: s.focalMul);
    canvas.save();
    if (s.shake > 0) {
      canvas.translate((_rnd.nextDouble() - .5) * s.shake * 22, (_rnd.nextDouble() - .5) * s.shake * 22);
    }
    paintSky(canvas, size, r, s.camYaw);
    _road(r);
    _skids(r);
    _items(r);
    canvas.restore();
  }

  void _road(Rn r) {
    final t = s.trk;
    final n = t.n;
    for (var k = 46; k >= -8; k--) {
      final i = ((s.idx + k) % n + n) % n;
      _seg(r, t, i, (i + 1) % n);
    }
  }

  void _seg(Rn r, Track t, int i, int j) {
    double x(int q, double d) => t.px[q] + t.nx[q] * d;
    double z(int q, double d) => t.pz[q] + t.nz[q] * d;
    List<double> quad(double d1, double d2, double y1, double y2) => [
          x(i, d1), y1, z(i, d1), x(j, d1), y1, z(j, d1),
          x(j, d2), y2, z(j, d2), x(i, d2), y2, z(i, d2),
        ];
    const hw = Track.hw, kb = 1.7, gr = Track.grass;
    final alt = i.isEven;
    final gc = alt ? 0x2F8050 : 0x2A7249;
    r.poly(quad(-hw - gr, -hw - kb, 0, 0), gc);
    r.poly(quad(hw + kb, hw + gr, 0, 0), gc);
    r.poly(quad(-hw, hw, 0, 0), alt ? 0x474A5C : 0x41445A);
    final kc = alt ? 0xE53935 : 0xF2F2F2;
    r.poly(quad(-hw - kb, -hw, 0, 0), kc);
    r.poly(quad(hw, hw + kb, 0, 0), kc);
    r.poly(quad(-hw + 0.4, -hw + 0.65, 0, 0), 0xDDDDDD);
    r.poly(quad(hw - 0.65, hw - 0.4, 0, 0), 0xDDDDDD);
    if (i % 4 < 2) r.poly(quad(-0.17, 0.17, 0, 0), 0xE8E8E8);
    if (i == 0 || i == 1) {
      const cells = 8;
      for (var c = 0; c < cells; c++) {
        if ((c + i) % 2 == 0) {
          r.poly(quad(-hw + c * (2 * hw / cells), -hw + (c + 1) * (2 * hw / cells), 0, 0), 0x111111);
        } else {
          r.poly(quad(-hw + c * (2 * hw / cells), -hw + (c + 1) * (2 * hw / cells), 0, 0), 0xF5F5F5);
        }
      }
    }
    final wc = (i ~/ 2).isEven ? 0xD32F2F : 0xEEEEEE;
    r.poly([
      x(i, -hw - gr), 0, z(i, -hw - gr), x(j, -hw - gr), 0, z(j, -hw - gr),
      x(j, -hw - gr), 1.2, z(j, -hw - gr), x(i, -hw - gr), 1.2, z(i, -hw - gr),
    ], wc, k: 0.92);
    r.poly([
      x(i, hw + gr), 0, z(i, hw + gr), x(j, hw + gr), 0, z(j, hw + gr),
      x(j, hw + gr), 1.2, z(j, hw + gr), x(i, hw + gr), 1.2, z(i, hw + gr),
    ], wc, k: 0.92);
  }

  void _skids(Rn r) {
    for (final q in s.skids) {
      final d = r.cam.depth(q[0], q[1]);
      if (d < -6 || d > 160) continue;
      r.poly([q[0], 0.02, q[1], q[2], 0.02, q[3], q[4], 0.02, q[5], q[6], 0.02, q[7]], 0x0A0A10,
          a: 150, fog: false);
    }
  }

  void _items(Rn r) {
    final items = <_It>[];
    final cam = r.cam;
    for (final p in s.trk.props) {
      final f = cam.depth(p.x, p.z);
      if (f < 2 || f > 250) continue;
      final v = cam.toCam(p.x, 0, p.z);
      if (v.r.abs() > f * 1.5 + 12) continue;
      items.add(_It(f, () => _prop(r, p, v)));
    }
    for (final p in s.parts) {
      final f = cam.depth(p.x, p.z);
      if (f < 1.2) continue;
      items.add(_It(f, () => _particle(r, p)));
    }
    items.add(_It(cam.depth(s.x, s.z), () {
      drawCar(r, s.x, s.z, s.th, s.steer, body, brake: s.inBrake || s.inHand);
    }));
    items.sort((a, b) => b.depth.compareTo(a.depth));
    for (final it in items) {
      it.draw();
    }
  }

  void _particle(Rn r, Particle p) {
    final v = r.cam.toCam(p.x, p.y, p.z);
    if (v.f < Rn.near) return;
    final sx = r.cx + v.r / v.f * r.focal, sy = r.hy - v.u / v.f * r.focal;
    final a = (p.life / p.max * 120).clamp(0, 255).toInt();
    r.c.drawCircle(Offset(sx, sy), p.size * r.focal / v.f,
        Paint()..color = Color.fromARGB(a, (p.rgb >> 16) & 255, (p.rgb >> 8) & 255, p.rgb & 255));
  }

  void _prop(Rn r, Prop p, V v) {
    final sc = r.focal / v.f;
    final x = r.cx + v.r / v.f * r.focal;
    final y = r.hy - v.u / v.f * r.focal;
    final c = r.c;
    final paint = Paint()..isAntiAlias = true;
    if (p.type == 0) {
      paint.color = r.fogC(0x5D4037, 1, v.f);
      c.drawRect(Rect.fromLTWH(x - .28 * sc, y - 2.4 * sc, .56 * sc, 2.4 * sc), paint);
      paint.color = r.fogC(p.rgb, .7, v.f);
      c.drawPath(
          Path()
            ..moveTo(x - 2.5 * sc, y - 1.8 * sc)
            ..lineTo(x + 2.5 * sc, y - 1.8 * sc)
            ..lineTo(x, y - 6.2 * sc)
            ..close(),
          paint);
      paint.color = r.fogC(p.rgb, 1.0, v.f);
      c.drawPath(
          Path()
            ..moveTo(x - 1.9 * sc, y - 3.8 * sc)
            ..lineTo(x + 1.9 * sc, y - 3.8 * sc)
            ..lineTo(x, y - 7.8 * sc)
            ..close(),
          paint);
    } else if (p.type == 1) {
      paint.color = r.fogC(0x8A8FA3, 1, v.f);
      c.drawRect(Rect.fromLTWH(x - .09 * sc, y - 6 * sc, .18 * sc, 6 * sc), paint);
      c.drawRect(Rect.fromLTWH(x - .09 * sc, y - 6 * sc, .9 * sc, .14 * sc), paint);
      final lx = x + .85 * sc, ly = y - 5.9 * sc;
      paint.color = const Color(0x44FFE082);
      c.drawCircle(Offset(lx, ly), 1.6 * sc, paint);
      paint.color = const Color(0xFFFFF3C4);
      c.drawCircle(Offset(lx, ly), .35 * sc, paint);
    } else {
      paint.color = r.fogC(0x2A2A35, 1, v.f);
      c.drawRect(Rect.fromLTWH(x - 2.1 * sc, y - 3.4 * sc, .18 * sc, 3.4 * sc), paint);
      c.drawRect(Rect.fromLTWH(x + 1.9 * sc, y - 3.4 * sc, .18 * sc, 3.4 * sc), paint);
      paint.color = r.fogC(p.rgb, 1, v.f);
      c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x - 2.4 * sc, y - 5.4 * sc, 4.8 * sc, 2.2 * sc), Radius.circular(.2 * sc)),
          paint);
      paint.color = r.fogC(0xFFFFFF, 1, v.f, 200);
      c.drawRect(Rect.fromLTWH(x - 2.0 * sc, y - 4.5 * sc, 4.0 * sc, .3 * sc), paint);
    }
  }

  @override
  bool shouldRepaint(covariant GamePainter old) => true;
}

/// Sunset sky, sun, mountains and ground fill (shared by game and menu).
void paintSky(Canvas canvas, Size size, Rn r, double camYaw, {int ground = 0x245B3C}) {
  final w = size.width, h = size.height, hy = r.hy;
  final sky = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, Offset(0, hy), const [
      Color(0xFF14123A),
      Color(0xFF5B2A86),
      Color(0xFFD96A7A),
      Color(0xFFFFB86B),
    ], const [0, .45, .8, 1]);
  canvas.drawRect(Rect.fromLTRB(-40, -40, w + 40, hy + 1), sky);
  final diff = angDiff(0.55, camYaw);
  if (diff.abs() < 1.3) {
    final sx = r.cx + tan(diff) * r.focal;
    final rad = w * 0.15;
    final sy = hy - rad * 0.3;
    canvas.drawCircle(
        Offset(sx, sy),
        rad,
        Paint()
          ..shader = ui.Gradient.radial(Offset(sx, sy), rad, const [
            Color(0xFFFFF1B8),
            Color(0xFFFFB86B),
            Color(0x00FFB86B),
          ], const [0, .5, 1]));
  }
  void ridge(double par, double amp, int rgb, double seed) {
    final off = camYaw * r.focal * par;
    final p = Path()..moveTo(-40, hy + 1);
    for (var x = -40.0; x <= w + 40; x += 8) {
      final a = x + off;
      final y = hy - amp * (0.6 + 0.25 * sin(a * 0.011 + seed) + 0.15 * sin(a * 0.027 + seed * 2.1));
      p.lineTo(x, y);
    }
    p.lineTo(w + 40, hy + 1);
    p.close();
    canvas.drawPath(p, Paint()..color = Color(0xFF000000 | rgb));
  }

  ridge(0.8, h * 0.07, 0x4A2F7A, 1.0);
  ridge(1.0, h * 0.045, 0x2E2060, 4.0);
  canvas.drawRect(Rect.fromLTRB(-40, hy, w + 40, h + 40), Paint()..color = Color(0xFF000000 | ground));
  canvas.drawRect(
      Rect.fromLTRB(-40, hy, w + 40, hy + h * 0.1),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, hy), Offset(0, hy + h * 0.1), const [
          Color(0xFFC9708A),
          Color(0x00C9708A),
        ]));
}
