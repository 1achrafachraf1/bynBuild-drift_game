import 'dart:math';

class Prop {
  const Prop(this.type, this.x, this.z, this.rgb);
  final int type; // 0 tree, 1 lamp, 2 sign
  final double x, z;
  final int rgb;
}

class Track {
  Track() {
    _build();
  }

  static const hw = 9.0; // half width of asphalt
  static const grass = 22.0; // grass width beyond asphalt, then barrier wall
  static const _ctrl = <List<double>>[
    [0, 0], [0, 120], [40, 215], [125, 260], [220, 240], [275, 165], [245, 95],
    [190, 50], [190, -40], [230, -100], [220, -155], [160, -215], [65, -205], [15, -130],
  ];

  late int n;
  late List<double> px, pz, tx, tz, nx, nz;
  final props = <Prop>[];

  double ex(int i, double d) => px[i] + nx[i] * d;
  double ez(int i, double d) => pz[i] + nz[i] * d;

  List<double> _cr(List<double> a, List<double> b, List<double> c, List<double> d, double t) {
    double f(int i) =>
        0.5 *
        ((2 * b[i]) +
            (-a[i] + c[i]) * t +
            (2 * a[i] - 5 * b[i] + 4 * c[i] - d[i]) * t * t +
            (-a[i] + 3 * b[i] - 3 * c[i] + d[i]) * t * t * t);
    return [f(0), f(1)];
  }

  void _build() {
    final m = _ctrl.length;
    final dense = <List<double>>[];
    for (var i = 0; i < m; i++) {
      for (var s = 0; s < 40; s++) {
        dense.add(_cr(_ctrl[(i - 1 + m) % m], _ctrl[i], _ctrl[(i + 1) % m], _ctrl[(i + 2) % m], s / 40));
      }
    }
    final cum = <double>[0];
    for (var i = 1; i <= dense.length; i++) {
      final a = dense[i - 1], b = dense[i % dense.length];
      cum.add(cum.last + sqrt(pow(a[0] - b[0], 2) + pow(a[1] - b[1], 2)));
    }
    final total = cum.last;
    n = (total / 5).round();
    final ds = total / n;
    px = List<double>.filled(n, 0);
    pz = List<double>.filled(n, 0);
    var j = 0;
    for (var k = 0; k < n; k++) {
      final d = k * ds;
      while (cum[j + 1] < d) {
        j++;
      }
      final a = dense[j], b = dense[(j + 1) % dense.length];
      final t = (d - cum[j]) / (cum[j + 1] - cum[j]);
      px[k] = a[0] + (b[0] - a[0]) * t;
      pz[k] = a[1] + (b[1] - a[1]) * t;
    }
    tx = List<double>.filled(n, 0);
    tz = List<double>.filled(n, 0);
    nx = List<double>.filled(n, 0);
    nz = List<double>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      final a = (i - 1 + n) % n, b = (i + 1) % n;
      var dx = px[b] - px[a], dz = pz[b] - pz[a];
      final len = sqrt(dx * dx + dz * dz);
      dx /= len;
      dz /= len;
      tx[i] = dx;
      tz[i] = dz;
      nx[i] = dz; // right normal
      nz[i] = -dx;
    }
    _props();
  }

  void _props() {
    final rnd = Random(11);
    const greens = [0x2E7D32, 0x388E3C, 0x1B5E20, 0x43A047];
    const signs = [0xFF4081, 0x00E5FF, 0xFFD740, 0x7C4DFF];
    for (var i = 0; i < n; i++) {
      if (i % 2 == 0) {
        final side = rnd.nextBool() ? 1.0 : -1.0;
        final d = side * (hw + grass + 6 + rnd.nextDouble() * 30);
        props.add(Prop(0, ex(i, d), ez(i, d), greens[rnd.nextInt(4)]));
        if (rnd.nextDouble() < 0.35) {
          final s2 = rnd.nextBool() ? 1.0 : -1.0;
          final d2 = s2 * (hw + 6 + rnd.nextDouble() * 12);
          props.add(Prop(0, ex(i, d2), ez(i, d2), greens[rnd.nextInt(4)]));
        }
      }
      if (i % 9 == 0) {
        final d = ((i ~/ 9).isEven ? 1.0 : -1.0) * (hw + 3.0);
        props.add(Prop(1, ex(i, d), ez(i, d), 0xFFE082));
      }
      if (i % 31 == 5) {
        final d = ((i ~/ 31).isEven ? 1.0 : -1.0) * (hw + 8);
        props.add(Prop(2, ex(i, d), ez(i, d), signs[(i ~/ 31) % 4]));
      }
    }
  }
}
