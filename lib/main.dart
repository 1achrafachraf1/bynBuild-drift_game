import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'engine.dart';
import 'game.dart';
import 'render.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF0E0F25),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'تفحيط 3D',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFFFF6D00),
        scaffoldBackgroundColor: const Color(0xFF0E0F25),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child ?? const SizedBox()),
      home: const Menu(),
    );
  }
}

class Menu extends StatefulWidget {
  const Menu({super.key});
  @override
  State<Menu> createState() => _MenuState();
}

class _MenuState extends State<Menu> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();
  int _color = 0;

  @override
  void initState() {
    super.initState();
    _color = Store.getExact('drift_color').clamp(0, kCarColors.length - 1).toInt();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    HapticFeedback.mediumImpact();
    await Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, __, ___) => GamePage(colorIdx: _color),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final best = Store.get('drift_best');
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _ShowPainter(_c, kCarColors[_color]))),
        SafeArea(
          child: Column(children: [
            const SizedBox(height: 22),
            const Text('تفحيط 3D',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 44,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    shadows: [Shadow(color: Color(0xFFFF4081), blurRadius: 26)])),
            const SizedBox(height: 4),
            const Text('انزلق · اجمع النقاط · كون الأفضل',
                style: TextStyle(color: Colors.white70, fontSize: 14)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(color: const Color(0x33FFD740), borderRadius: BorderRadius.circular(16)),
              child: Text('🏆 أفضل نتيجة: $best',
                  style: const TextStyle(color: Color(0xFFFFD740), fontWeight: FontWeight.w800)),
            ),
            const Spacer(),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < kCarColors.length; i++)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _color = i);
                    Store.set('drift_color', i);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    width: _color == i ? 42 : 34,
                    height: _color == i ? 42 : 34,
                    decoration: BoxDecoration(
                      color: Color(0xFF000000 | kCarColors[i]),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withAlpha(_color == i ? 255 : 80), width: 3),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 20),
            _PlayButton(onTap: _play),
            const SizedBox(height: 14),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 28),
              child: Text(
                '◀ ▶ للتوجيه • اضغط «دريفت» وانت منعطف باش تنزلق\nكل ما طوّلتي الانزلاقة زاد المضاعِف 🔥 • لا تضرب الحيط!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.6),
              ),
            ),
            const SizedBox(height: 18),
          ]),
        ),
      ]),
    );
  }
}

class _PlayButton extends StatefulWidget {
  const _PlayButton({required this.onTap});
  final VoidCallback onTap;
  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton> with SingleTickerProviderStateMixin {
  late final AnimationController _p =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  bool _down = false;

  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _p,
        builder: (_, child) => Transform.scale(
          scale: (_down ? 0.95 : 1.0) * (1 + 0.03 * _p.value),
          child: child,
        ),
        child: Container(
          width: 260,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFF4081), Color(0xFFFF9100)]),
            borderRadius: BorderRadius.circular(32),
            boxShadow: const [BoxShadow(color: Color(0x99FF4081), blurRadius: 24, offset: Offset(0, 8))],
          ),
          alignment: Alignment.center,
          child: const Text('ابدأ التفحيط 🏎️',
              style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
        ),
      ),
    );
  }
}

/// Rotating showroom: the same 3D renderer, camera orbiting the car.
class _ShowPainter extends CustomPainter {
  _ShowPainter(this.t, this.rgb) : super(repaint: t);
  final Animation<double> t;
  final int rgb;

  @override
  void paint(Canvas canvas, Size size) {
    final a = t.value * 2 * pi;
    final cam = Cam()..set(-sin(a) * 8.8, 2.7, -cos(a) * 8.8, a);
    final r = Rn(canvas, size, cam, focalMul: 1.3, horizon: 0.5)..fogOn = false;
    paintSky(canvas, size, r, a * 0.3, ground: 0x141735);
    List<double> ring(double r0, double r1, double a0, double a1) => [
          cos(a0) * r0, 0.0, sin(a0) * r0, cos(a1) * r0, 0.0, sin(a1) * r0,
          cos(a1) * r1, 0.0, sin(a1) * r1, cos(a0) * r1, 0.0, sin(a0) * r1,
        ];
    for (var i = 0; i < 40; i++) {
      final a0 = i / 40 * 2 * pi, a1 = (i + 1) / 40 * 2 * pi;
      r.poly(ring(0, 14, a0, a1), i.isEven ? 0x1B1F4A : 0x181B42, fog: false);
    }
    for (var i = 0; i < 40; i++) {
      final a0 = i / 40 * 2 * pi, a1 = (i + 1) / 40 * 2 * pi;
      r.poly(ring(5.6, 6.1, a0, a1), i % 8 < 4 ? 0xFF4081 : 0x00E5FF, fog: false);
    }
    drawCar(r, 0, 0, 0.0, 0, rgb);
  }

  @override
  bool shouldRepaint(covariant _ShowPainter old) => old.rgb != rgb;
}
