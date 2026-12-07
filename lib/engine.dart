import 'dart:math';

import 'package:flutter/material.dart';

const kCarColors = [0xE53935, 0x1E88E5, 0xFFB300, 0x00C853, 0xAB47BC, 0xFF6D00];

class V {
  const V(this.r, this.u, this.f);
  final double r, u, f;
}

class Cam {
  double x = 0, y = 3, z = 0, yaw = 0, s = 0, c = 1;
  void set(double nx, double ny, double nz, double nyaw) {
    x = nx;
    y = ny;
    z = nz;
    yaw = nyaw;
    s = sin(yaw);
    c = cos(yaw);
  }

  V toCam(double wx, double wy, double wz) {
    final dx = wx - x, dz = wz - z;
    return V(dx * c - dz * s, wy - y, dx * s + dz * c);
  }

  double depth(double wx, double wz) => (wx - x) * s + (wz - z) * c;
}

int _ch(int rgb, int shift, double k) =>
    ((((rgb >> shift) & 255) * k).clamp(0.0, 255.0)).round();

/// Tiny perspective renderer: projects world polygons onto the canvas.
class Rn {
  Rn(this.c, this.size, this.cam, {double focalMul = 0.95, double horizon = 0.40}) {
    cx = size.width / 2;
    hy = size.height * horizon;
    focal = size.width * focalMul;
  }
  final Canvas c;
  final Size size;
  final Cam cam;
  late final double cx, hy, focal;
  static const near = 0.4;
  bool fogOn = true;
  int fogRgb = 0xC9708A;
  double fogStart = 60, fogEnd = 290;
  final Paint _p = Paint()..isAntiAlias = true;

  Color fogC(int rgb, double k, double f, [int a = 255]) {
    final r0 = _ch(rgb, 16, k), g0 = _ch(rgb, 8, k), b0 = _ch(rgb, 0, k);
    if (!fogOn) return Color.fromARGB(a, r0, g0, b0);
    final t = ((f - fogStart) / (fogEnd - fogStart)).clamp(0.0, 1.0);
    final fr = (fogRgb >> 16) & 255, fg = (fogRgb >> 8) & 255, fb = fogRgb & 255;
    return Color.fromARGB(a, (r0 + (fr - r0) * t).round(), (g0 + (fg - g0) * t).round(),
        (b0 + (fb - b0) * t).round());
  }

  void poly(List<double> w, int rgb, {double k = 1, int a = 255, bool fog = true}) {
    final n = w.length ~/ 3;
    final pts = <V>[];
    for (var i = 0; i < n; i++) {
      pts.add(cam.toCam(w[i * 3], w[i * 3 + 1], w[i * 3 + 2]));
    }
    final out = <V>[];
    for (var i = 0; i < n; i++) {
      final p = pts[i], q = pts[(i + 1) % n];
      final pin = p.f >= near, qin = q.f >= near;
      if (pin) out.add(p);
      if (pin != qin) {
        final t = (near - p.f) / (q.f - p.f);
        out.add(V(p.r + (q.r - p.r) * t, p.u + (q.u - p.u) * t, near));
      }
    }
    if (out.length < 3) return;
    final path = Path();
    var sf = 0.0;
    for (var i = 0; i < out.length; i++) {
      final o = out[i];
      final sx = cx + o.r / o.f * focal;
      final sy = hy - o.u / o.f * focal;
      if (i == 0) {
        path.moveTo(sx, sy);
      } else {
        path.lineTo(sx, sy);
      }
      sf += o.f;
    }
    path.close();
    sf /= out.length;
    _p.color = fog ? fogC(rgb, k, sf, a) : Color.fromARGB(a, _ch(rgb, 16, k), _ch(rgb, 8, k), _ch(rgb, 0, k));
    c.drawPath(path, _p);
  }

  /// Oriented box. (px,py,pz) = centre of the base. yaw: heading (fwd = sin,cos).
  void box(double px, double py, double pz, double w, double h, double l, double yaw, int rgb,
      {double k = 1}) {
    final fx = sin(yaw), fz = cos(yaw), rx = cos(yaw), rz = -sin(yaw);
    final hw = w / 2, hl = l / 2;
    double wx(double lx, double lz) => px + rx * lx + fx * lz;
    double wz(double lx, double lz) => pz + rz * lx + fz * lz;
    // faces: [normal x, y, z (local)], corners (lx, ly, lz)
    final faces = <List<double>>[
      [0, 1, 0, -hw, h, -hl, hw, h, -hl, hw, h, hl, -hw, h, hl],
      [0, 0, 1, -hw, 0, hl, hw, 0, hl, hw, h, hl, -hw, h, hl],
      [0, 0, -1, hw, 0, -hl, -hw, 0, -hl, -hw, h, -hl, hw, h, -hl],
      [1, 0, 0, hw, 0, hl, hw, 0, -hl, hw, h, -hl, hw, h, hl],
      [-1, 0, 0, -hw, 0, -hl, -hw, 0, hl, -hw, h, hl, -hw, h, -hl],
    ];
    for (final f in faces) {
      final nx = rx * f[0] + fx * f[2], ny = f[1], nz = rz * f[0] + fz * f[2];
      var cxl = 0.0, cyl = 0.0, czl = 0.0;
      for (var i = 0; i < 4; i++) {
        cxl += f[3 + i * 3];
        cyl += f[4 + i * 3];
        czl += f[5 + i * 3];
      }
      final fcx = wx(cxl / 4, czl / 4), fcy = py + cyl / 4, fcz = wz(cxl / 4, czl / 4);
      if (nx * (cam.x - fcx) + ny * (cam.y - fcy) + nz * (cam.z - fcz) <= 0) continue;
      final lit = 0.5 + 0.5 * max(0.0, (nx * 0.4 + ny * 0.8 + nz * 0.3) / 0.95);
      poly([
        for (var i = 0; i < 4; i++) ...[
          wx(f[3 + i * 3], f[5 + i * 3]),
          py + f[4 + i * 3],
          wz(f[3 + i * 3], f[5 + i * 3]),
        ]
      ], rgb, k: k * lit);
    }
  }
}

/// Draws a stylised sports car. Position (x,z), heading yaw, front-wheel steer.
void drawCar(Rn r, double x, double z, double yaw, double steer, int body,
    {bool brake = false, bool ground = true}) {
  final fx = sin(yaw), fz = cos(yaw), rx = cos(yaw), rz = -sin(yaw);
  void part(double ox, double oy, double oz, double w, double h, double l, int rgb,
      {double yawAdd = 0, double k = 1}) {
    r.box(x + rx * ox + fx * oz, oy, z + rz * ox + fz * oz, w, h, l, yaw + yawAdd, rgb, k: k);
  }

  if (ground) {
    r.poly([
      for (final c in const [
        [-1.5, -2.9],
        [1.5, -2.9],
        [1.5, 2.9],
        [-1.5, 2.9]
      ]) ...[x + rx * c[0] + fx * c[1], 0.015, z + rz * c[0] + fz * c[1]]
    ], body, a: 70, fog: false);
    r.poly([
      for (final c in const [
        [-1.1, -2.3],
        [1.1, -2.3],
        [1.1, 2.3],
        [-1.1, 2.3]
      ]) ...[x + rx * c[0] + fx * c[1], 0.03, z + rz * c[0] + fz * c[1]]
    ], 0x000000, a: 120, fog: false);
  }

  final dxc = r.cam.x - x, dzc = r.cam.z - z;
  final behind = dxc * fx + dzc * fz < 0;
  const wheel = 0x16161C;

  void frontWheels() {
    part(-0.95, 0, 1.35, 0.32, 0.66, 0.7, wheel, yawAdd: steer * 0.5);
    part(0.95, 0, 1.35, 0.32, 0.66, 0.7, wheel, yawAdd: steer * 0.5);
  }

  void rearWheels() {
    part(-0.95, 0, -1.35, 0.34, 0.68, 0.74, wheel);
    part(0.95, 0, -1.35, 0.34, 0.68, 0.74, wheel);
  }

  void bodyParts() {
    part(0, 0.3, 0, 1.8, 0.52, 4.2, body);
    part(0, 0.3, 2.05, 1.9, 0.1, 0.34, 0x15151F);
    part(0, 0.835, 1.15, 0.36, 0.012, 1.5, 0xF4F4F4);
    part(0, 0.835, -1.35, 0.36, 0.012, 0.8, 0xF4F4F4);
    part(0, 0.82, -0.3, 1.5, 0.52, 1.9, 0x1A2438);
    part(0, 1.34, -0.35, 1.5, 0.07, 1.7, body, k: 0.85);
  }

  void rear() {
    part(-0.62, 0.82, -1.85, 0.09, 0.34, 0.14, 0x15151F);
    part(0.62, 0.82, -1.85, 0.09, 0.34, 0.14, 0x15151F);
    part(0, 1.16, -1.9, 1.84, 0.07, 0.5, 0x15151F);
    final tail = brake ? 0xFF3B4B : 0xB3122A;
    part(-0.58, 0.52, -2.12, 0.52, 0.14, 0.05, tail, k: brake ? 1.25 : 0.9);
    part(0.58, 0.52, -2.12, 0.52, 0.14, 0.05, tail, k: brake ? 1.25 : 0.9);
  }

  void headlights() {
    part(-0.6, 0.5, 2.1, 0.5, 0.13, 0.05, 0xFFF3B0, k: 1.1);
    part(0.6, 0.5, 2.1, 0.5, 0.13, 0.05, 0xFFF3B0, k: 1.1);
  }

  if (behind) {
    frontWheels();
    headlights();
    bodyParts();
    rearWheels();
    rear();
  } else {
    rearWheels();
    rear();
    bodyParts();
    frontWheels();
    headlights();
  }
}
