import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'engine.dart';
import 'render.dart';
import 'sim.dart';
import 'store.dart';
import 'track.dart';

const _bg = Color(0xFF0E0F25);

class GamePage extends StatefulWidget {
  const GamePage({super.key, required this.colorIdx});
  final int colorIdx;
  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> with SingleTickerProviderStateMixin {
  late final Sim _sim = Sim(Track());
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _paused = false, _done = false;
  int _best = 0;

  @override
  void initState() {
    super.initState();
    _best = Store.get('drift_best');
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _sim.dispose();
    super.dispose();
  }

  void _onTick(Duration e) {
    final dt = (e - _last).inMicroseconds / 1e6;
    _last = e;
    if (_paused || _done) return;
    _sim.update(dt);
    if (_sim.events.isEmpty) return;
    for (final ev in List<String>.from(_sim.events)) {
      switch (ev) {
        case 'crash':
          HapticFeedback.heavyImpact();
        case 'bank':
          HapticFeedback.lightImpact();
        case 'combo':
          HapticFeedback.selectionClick();
        case 'end':
          Future.delayed(const Duration(milliseconds: 900), _finish);
      }
    }
    _sim.events.clear();
  }

  void _releaseInputs() {
    _sim.inL = _sim.inR = _sim.inHand = _sim.inBrake = false;
  }

  Future<void> _pause() async {
    if (_paused || _done) return;
    _releaseInputs();
    setState(() => _paused = true);
    final quit = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1B1E45),
        title: const Text('⏸ إيقاف مؤقت', textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('خروج')),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('كمّل')),
        ],
      ),
    );
    if (!mounted) return;
    if (quit == true) {
      Navigator.of(context).pop();
    } else {
      setState(() => _paused = false);
    }
  }

  Future<void> _finish() async {
    if (!mounted || _done) return;
    _done = true;
    _releaseInputs();
    final score = _sim.total;
    final prev = Store.get('drift_best');
    final record = score > prev && score > 0;
    if (record) await Store.set('drift_best', score);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'result',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 420),
      pageBuilder: (ctx, _, __) => _Result(
        score: score,
        best: max(prev, score),
        record: record,
        laps: _sim.lap,
        onReplay: () {
          Navigator.of(ctx).pop();
          _sim.reset();
          setState(() {
            _done = false;
            _best = Store.get('drift_best');
          });
        },
        onExit: () {
          Navigator.of(ctx).pop();
          if (mounted) Navigator.of(context).pop();
        },
      ),
      transitionBuilder: (ctx, a, _, child) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: child),
      ),
    );
  }

  String? _label() {
    if (_sim.phase == 0) {
      final c = _sim.cd;
      if (c > 2.4) return '3';
      if (c > 1.4) return '2';
      if (c > 0.4) return '1';
      return 'انطلق!';
    }
    if (_sim.phase == 1 && _sim.time > Sim.roundTime - 0.8) return 'انطلق!';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _pause();
      },
      child: Scaffold(
        backgroundColor: _bg,
        body: Stack(children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: GamePainter(_sim, kCarColors[widget.colorIdx])),
            ),
          ),
          Positioned.fill(
            child: SafeArea(
              child: AnimatedBuilder(
                animation: _sim,
                builder: (_, __) => _Hud(sim: _sim, best: _best, onPause: _pause),
              ),
            ),
          ),
          Positioned(
            left: 14,
            bottom: 16 + bottom,
            child: Row(textDirection: TextDirection.ltr, children: [
              _HoldBtn(size: 76, color: const Color(0xFF29B6F6), label: '◀', onChange: (v) => _sim.inL = v),
              const SizedBox(width: 10),
              _HoldBtn(size: 76, color: const Color(0xFF29B6F6), label: '▶', onChange: (v) => _sim.inR = v),
            ]),
          ),
          Positioned(
            right: 14,
            bottom: 16 + bottom,
            child: Row(textDirection: TextDirection.ltr, crossAxisAlignment: CrossAxisAlignment.end, children: [
              _HoldBtn(size: 62, color: const Color(0xFFEF5350), label: 'فرامل', small: true, onChange: (v) => _sim.inBrake = v),
              const SizedBox(width: 10),
              _HoldBtn(size: 88, color: const Color(0xFFFF9100), label: 'دريفت', onChange: (v) => _sim.inHand = v),
            ]),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _sim,
                builder: (_, __) {
                  final l = _label();
                  return Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: a, child: c)),
                      child: l == null
                          ? const SizedBox.shrink(key: ValueKey('none'))
                          : Text(l,
                              key: ValueKey(l),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 84,
                                  fontWeight: FontWeight.w900,
                                  shadows: [Shadow(color: Color(0xFFFF4081), blurRadius: 28)])),
                    ),
                  );
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Hud extends StatelessWidget {
  const _Hud({required this.sim, required this.best, required this.onPause});
  final Sim sim;
  final int best;
  final VoidCallback onPause;

  String _lap(double t) {
    final m = t ~/ 60;
    final s = t - m * 60;
    return '$m:${s.toStringAsFixed(1).padLeft(4, '0')}';
  }

  Widget _chip(String t, {Color? c}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(14)),
        child: Text(t, style: TextStyle(color: c ?? Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
      );

  @override
  Widget build(BuildContext context) {
    final low = sim.time < 10;
    return Stack(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Column(children: [
          Row(textDirection: TextDirection.ltr, children: [
            _chip('⏱ ${sim.time.ceil()}', c: low ? const Color(0xFFFF5252) : null),
            Expanded(
              child: Column(children: [
                Text('${sim.total}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        shadows: [Shadow(color: Colors.black87, blurRadius: 8)])),
                Text('🏆 ${max(best, sim.total)}',
                    style: const TextStyle(color: Color(0xFFFFD740), fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ),
            Material(
              color: const Color(0x66000000),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onPause,
                child: const SizedBox(width: 42, height: 42, child: Icon(Icons.pause_rounded, color: Colors.white)),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(textDirection: TextDirection.ltr, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: sim.kmh.round().toString(),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                        shadows: [Shadow(color: Colors.black87, blurRadius: 8)])),
                const TextSpan(text: ' km/h', style: TextStyle(color: Colors.white70, fontSize: 13)),
              ]),
            ),
            _chip('🏁 ${sim.lap + 1}  •  ${_lap(sim.lapTime)}'),
          ]),
          const SizedBox(height: 10),
          AnimatedOpacity(
            opacity: sim.chain > 0 ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFFF4081), Color(0xFFFF9100)]),
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [BoxShadow(color: Color(0x88FF4081), blurRadius: 16)],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
                Text('DRIFT  x${sim.combo}',
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic)),
                const SizedBox(width: 12),
                Text('+${sim.chain.round()}',
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ]),
      ),
      if (sim.popT > 0)
        Align(
          alignment: const Alignment(0, -0.2),
          child: Opacity(
            opacity: min(1.0, sim.popT * 1.6),
            child: Transform.translate(
              offset: Offset(0, -40 * (1 - sim.popT / 1.3)),
              child: Text(sim.pop,
                  style: TextStyle(
                      color: sim.popGood ? const Color(0xFF69F0AE) : const Color(0xFFFF5252),
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                      shadows: const [Shadow(color: Colors.black87, blurRadius: 10)])),
            ),
          ),
        ),
    ]);
  }
}

class _HoldBtn extends StatefulWidget {
  const _HoldBtn({
    required this.size,
    required this.color,
    required this.label,
    required this.onChange,
    this.small = false,
  });
  final double size;
  final Color color;
  final String label;
  final bool small;
  final ValueChanged<bool> onChange;
  @override
  State<_HoldBtn> createState() => _HoldBtnState();
}

class _HoldBtnState extends State<_HoldBtn> {
  bool _down = false;

  void _set(bool v) {
    if (_down == v) return;
    setState(() => _down = v);
    widget.onChange(v);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.9 : 1.0,
        duration: const Duration(milliseconds: 80),
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _down ? c.withAlpha(235) : c.withAlpha(120),
            border: Border.all(color: Colors.white.withAlpha(_down ? 230 : 110), width: 2.5),
            boxShadow: _down ? [BoxShadow(color: c.withAlpha(200), blurRadius: 22)] : const [],
          ),
          alignment: Alignment.center,
          child: Text(widget.label,
              style: TextStyle(
                  color: Colors.white,
                  fontSize: widget.small ? 14 : (widget.size > 80 ? 18 : 26),
                  fontWeight: FontWeight.w900)),
        ),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({
    required this.score,
    required this.best,
    required this.record,
    required this.laps,
    required this.onReplay,
    required this.onExit,
  });
  final int score, best, laps;
  final bool record;
  final VoidCallback onReplay, onExit;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Center(
        child: Container(
          width: 310,
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A2F66), Color(0xFF171A38)]),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: const Color(0x33FFFFFF)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 900),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: const Text('🏁', style: TextStyle(fontSize: 56)),
            ),
            const Text('سالا الوقت!',
                style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: score.toDouble()),
              duration: const Duration(milliseconds: 1000),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => Text('${v.round()}',
                  style: const TextStyle(color: Color(0xFFFFD740), fontSize: 52, fontWeight: FontWeight.w900)),
            ),
            const Text('نقطة تفحيط', style: TextStyle(color: Colors.white60)),
            const SizedBox(height: 8),
            Text('اللفات: $laps', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            if (record)
              const Text('🏆 رقم قياسي جديد!',
                  style: TextStyle(color: Color(0xFFFFD740), fontWeight: FontWeight.w800, fontSize: 16))
            else
              Text('أفضل نتيجة: $best', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0x55FFFFFF)),
                      padding: const EdgeInsets.symmetric(vertical: 12)),
                  onPressed: onExit,
                  child: const Text('رجوع'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                  onPressed: onReplay,
                  child: const Text('إعادة 🔁'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
