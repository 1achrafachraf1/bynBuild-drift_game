import 'dart:math';

import 'package:flutter/foundation.dart';

import 'track.dart';

double angDiff(double a, double b) {
  var d = (a - b) % (2 * pi);
  if (d > pi) d -= 2 * pi;
  return d;
}

class Particle {
  Particle(this.x, this.y, this.z, this.vx, this.vy, this.vz, this.life, this.size, this.rgb)
      : max = life;
  double x, y, z, vx, vy, vz, life, size;
  final double max;
  final int rgb;
}

class Sim extends ChangeNotifier {
  Sim(this.trk) {
    reset();
  }
  static const roundTime = 90.0;
  static const maxV = 52.0;
  final Track trk;
  final _rnd = Random();

  // input
  bool inL = false, inR = false, inHand = false, inBrake = false;

  // state
  double x = 0, z = 0, th = 0, vx = 0, vz = 0, steer = 0;
  double speed = 0, slipV = 0, lateral = 0;
  int idx = 2;
  int phase = 0; // 0 countdown, 1 running, 2 finished
  double cd = 3.4, time = roundTime, clock = 0;
  double score = 0, chain = 0, driftT = 0, noDrift = 0;
  int combo = 1, lap = 0;
  double lapTime = 0, bestLap = 0, lapAcc = 0;
  double shake = 0, crashCool = 0;
  String pop = '';
  double popT = 0;
  bool popGood = true;
  bool drifting = false, offRoad = false;
  final events = <String>[];
  final parts = <Particle>[];
  final skids = <List<double>>[];
  List<double>? _lastL, _lastR;

  // camera
  double camX = 0, camY = 3, camZ = 0, camYaw = 0, focalMul = 1.0;

  int get total => (score + chain).round();
  double get kmh => speed * 3.6;

  void reset() {
    idx = 2;
    x = trk.px[idx];
    z = trk.pz[idx];
    th = atan2(trk.tx[idx], trk.tz[idx]);
    vx = vz = steer = speed = slipV = 0;
    phase = 0;
    cd = 3.4;
    time = roundTime;
    clock = 0;
    score = chain = driftT = noDrift = 0;
    combo = 1;
    lap = 0;
    lapTime = bestLap = lapAcc = 0;
    shake = crashCool = popT = 0;
    pop = '';
    drifting = offRoad = false;
    events.clear();
    parts.clear();
    skids.clear();
    _lastL = _lastR = null;
    camYaw = th;
    _camera(1);
    notifyListeners();
  }

  void _locate() {
    var best = idx;
    var bd = 1e18;
    final n = trk.n;
    for (var k = -8; k <= 12; k++) {
      final i = ((idx + k) % n + n) % n;
      final dx = x - trk.px[i], dz = z - trk.pz[i];
      final d = dx * dx + dz * dz;
      if (d < bd) {
        bd = d;
        best = i;
      }
    }
    idx = best;
    lateral = (x - trk.px[idx]) * trk.nx[idx] + (z - trk.pz[idx]) * trk.nz[idx];
  }

  void _bank() {
    if (chain > 0) {
      final g = chain.round();
      score += chain;
      chain = 0;
      if (g > 5) {
        pop = '+$g';
        popT = 1.3;
        popGood = true;
        events.add('bank');
      }
    }
    driftT = 0;
    combo = 1;
    noDrift = 0;
  }

  void _lose(bool hard) {
    if (chain > 30) {
      pop = 'ضاعت النقاط!';
      popT = 1.2;
      popGood = false;
    }
    chain = 0;
    driftT = 0;
    combo = 1;
    noDrift = 0;
    if (hard) {
      shake = 0.55;
      events.add('crash');
    }
  }

  void update(double dtRaw) {
    final dt = dtRaw.clamp(0.0, 0.05).toDouble();
    clock += dt;
    if (shake > 0) shake = max(0.0, shake - dt * 1.6);
    if (popT > 0) popT = max(0.0, popT - dt);
    if (crashCool > 0) crashCool -= dt;

    if (phase == 0) {
      cd -= dt;
      if (cd <= 0) {
        phase = 1;
        events.add('go');
      }
    }
    final drive = phase == 1;
    if (drive) {
      time -= dt;
      lapTime += dt;
      if (time <= 0) {
        time = 0;
        _bank();
        phase = 2;
        events.add('end');
      }
    }

    final inS = drive ? (inL ? -1.0 : 0.0) + (inR ? 1.0 : 0.0) : 0.0;
    final hand = drive && inHand;
    final brake = (drive && inBrake) || phase == 2;
    steer += (inS - steer) * min(1.0, dt * (inS == 0 ? 9 : 6));

    // --- physics ---
    var fx = sin(th), fz = cos(th);
    var vF = vx * fx + vz * fz;
    final sf = min(1.0, vF.abs() / 7);
    final hi = 1 - 0.30 * min(1.0, vF.abs() / 50);
    var yaw = steer * 1.85 * sf * hi * (vF >= 0 ? 1 : -1);
    if (hand) yaw *= 1.3;
    th += yaw * dt;
    fx = sin(th);
    fz = cos(th);
    final rx = cos(th), rz = -sin(th);
    vF = vx * fx + vz * fz;
    var vR = vx * rx + vz * rz;
    if (brake) {
      vF -= (vF > 0.5 ? 38 : 12) * dt;
      if (vF < -10) vF = -10;
    } else if (drive) {
      vF += (hand ? 14 : 24) * max(0.0, 1 - vF / maxV) * dt;
    }
    vF -= vF * vF.abs() * 0.0009 * dt;
    vF -= (vF >= 0 ? 1 : -1) * min(vF.abs(), 1.5 * dt);
    final off = lateral.abs() > Track.hw + 1.8;
    if (off) {
      vF -= vF * 1.3 * dt;
    }
    final sp = min(1.0, vF.abs() / 50);
    var grip = hand ? 3.6 : 8.0 - 3.5 * steer.abs() * sp;
    if (vR.abs() > vF.abs() * 1.1 + 4) grip += 3;
    if (off) grip += 1.5;
    vR *= exp(-grip * dt);
    if (hand) vF -= vF * 0.12 * dt;
    vx = fx * vF + rx * vR;
    vz = fz * vF + rz * vR;
    x += vx * dt;
    z += vz * dt;
    speed = sqrt(vx * vx + vz * vz);
    slipV = vR.abs();
    offRoad = off;

    // --- track ---
    final old = idx;
    _locate();
    final n = trk.n;
    var d = idx - old;
    if (d > n / 2) d -= n;
    if (d < -n / 2) d += n;
    lapAcc += d;
    if (lapAcc >= n) {
      lapAcc -= n;
      lap++;
      bestLap = bestLap == 0 ? lapTime : min(bestLap, lapTime);
      lapTime = 0;
      events.add('lap');
    }
    if (lapAcc < -n) lapAcc += n;

    final limit = Track.hw + Track.grass - 1.6;
    if (lateral.abs() > limit) {
      final s = lateral > 0 ? 1.0 : -1.0;
      final push = lateral.abs() - limit + 0.2;
      x -= trk.nx[idx] * s * push;
      z -= trk.nz[idx] * s * push;
      final vn = vx * trk.nx[idx] + vz * trk.nz[idx];
      if (vn * s > 0) {
        vx -= trk.nx[idx] * vn * 1.5;
        vz -= trk.nz[idx] * vn * 1.5;
      }
      vx *= 0.65;
      vz *= 0.65;
      if (crashCool <= 0 && drive) {
        _lose(true);
        crashCool = 0.6;
      }
      _locate();
    }

    // --- drift scoring ---
    drifting = drive && !off && slipV > 4.0 && speed > 14;
    if (drifting) {
      driftT += dt;
      noDrift = 0;
      var nc = 1 + (driftT / 1.5).floor();
      if (nc > 5) nc = 5;
      if (nc > combo) {
        combo = nc;
        events.add('combo');
      }
      chain += slipV * speed * 0.2 * combo * dt;
    } else if (chain > 0 || driftT > 0) {
      if (off && chain > 0) {
        _lose(false);
      } else {
        noDrift += dt;
        if (noDrift > 0.7) _bank();
      }
    }

    // --- particles & skids ---
    final lwx = x + rx * -0.9 + fx * -1.35, lwz = z + rz * -0.9 + fz * -1.35;
    final rwx = x + rx * 0.9 + fx * -1.35, rwz = z + rz * 0.9 + fz * -1.35;
    final sliding = !off && speed > 8 && (slipV > 3.0 || (hand && speed > 10));
    if (sliding) {
      if (_lastL != null && _lastR != null) {
        _skid(_lastL!, lwx, lwz, rx, rz);
        _skid(_lastR!, rwx, rwz, rx, rz);
      }
      _lastL = [lwx, lwz];
      _lastR = [rwx, rwz];
    } else {
      _lastL = _lastR = null;
    }
    if (parts.length < 150) {
      if (drifting) {
        for (final w in [
          [lwx, lwz],
          [rwx, rwz]
        ]) {
          parts.add(Particle(w[0], 0.25, w[1], vx * 0.25 + (_rnd.nextDouble() - .5) * 1.6, 1.0 + _rnd.nextDouble(),
              vz * 0.25 + (_rnd.nextDouble() - .5) * 1.6, 0.9, 0.7, 0xF2F2F5));
        }
      } else if (off && speed > 8) {
        parts.add(Particle(lwx, 0.2, lwz, (_rnd.nextDouble() - .5) * 2, 1.4, (_rnd.nextDouble() - .5) * 2, 0.7,
            0.6, 0x9A7B4F));
        parts.add(Particle(rwx, 0.2, rwz, (_rnd.nextDouble() - .5) * 2, 1.4, (_rnd.nextDouble() - .5) * 2, 0.7,
            0.6, 0x9A7B4F));
      }
    }
    for (var i = parts.length - 1; i >= 0; i--) {
      final p = parts[i];
      p.life -= dt;
      if (p.life <= 0) {
        parts.removeAt(i);
        continue;
      }
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.z += p.vz * dt;
      p.size += dt * 2.4;
    }

    _camera(dt);
    notifyListeners();
  }

  void _skid(List<double> last, double cx, double cz, double rx, double rz) {
    const hw = 0.16;
    skids.add([
      last[0] - rx * hw, last[1] - rz * hw, last[0] + rx * hw, last[1] + rz * hw,
      cx + rx * hw, cz + rz * hw, cx - rx * hw, cz - rz * hw,
    ]);
    if (skids.length > 700) skids.removeRange(0, 120);
  }

  void _camera(double dt) {
    final sr = min(1.0, speed / 48);
    var want = th;
    if (speed > 10) want = th + angDiff(atan2(vx, vz), th) * 0.5;
    camYaw += angDiff(want, camYaw) * min(1.0, dt * 4.0);
    final dist = 6.6 + sr * 2.2;
    camX = x - sin(camYaw) * dist;
    camZ = z - cos(camYaw) * dist;
    camY = 2.5 + sr * 0.6;
    focalMul = 1.05 - 0.17 * sr;
  }
}
