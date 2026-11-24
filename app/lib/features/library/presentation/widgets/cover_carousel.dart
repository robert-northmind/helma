import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/shelf.dart';

/// Wrapping cover flow: the selected cover big in the middle, its
/// neighbours smaller and dimmer. The look ([HelmaStyle.flow]) decides how
/// far they sit, whether they turn or tilt, and draws each cover
/// ([HelmaStyle.flowCover]); a series shows as a pile.
///
/// A change of [selected] moves the strip the shortest way round on a
/// critically damped spring. A change mid-move starts from where the strip
/// is, keeping its speed, so fast presses never queue up. The controller
/// stops when the strip settles: no frames at rest. When the covers
/// themselves change (another order, one added), the strip jumps.
class CoverCarousel extends StatefulWidget {
  const CoverCarousel({
    super.key,
    required this.entries,
    required this.selected,
  });

  final List<ShelfEntry> entries;
  final int selected;

  @override
  State<CoverCarousel> createState() => _CoverCarouselState();
}

class _CoverCarouselState extends State<CoverCarousel>
    with SingleTickerProviderStateMixin {
  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 400,
    ratio: 1,
  );

  /// Strip position in unwrapped item units; slot k shows item k mod n.
  late final AnimationController _pos;
  late int _target;

  int get _n => widget.entries.length;

  @override
  void initState() {
    super.initState();
    _target = widget.selected;
    _pos = AnimationController.unbounded(
      vsync: this,
      value: _target.toDouble(),
    );
  }

  @override
  void didUpdateWidget(CoverCarousel old) {
    super.didUpdateWidget(old);
    if (!_sameCovers(old.entries, widget.entries)) {
      _target = widget.selected;
      _pos.value = _target.toDouble();
      return;
    }
    var d = (widget.selected - _target) % _n;
    if (d == 0) return;
    if (d > _n / 2) d -= _n;
    _target += d;
    _pos.animateWith(
      SpringSimulation(
        _spring,
        _pos.value,
        _target.toDouble(),
        _pos.velocity,
        tolerance: const Tolerance(distance: 0.002, velocity: 0.02),
      ),
    );
  }

  static bool _sameCovers(List<ShelfEntry> a, List<ShelfEntry> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].key != b[i].key) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    return AnimatedBuilder(
      animation: _pos,
      builder: (context, _) {
        final pos = _pos.value;
        // Up to three per side, fewer in a short list so no cover shows twice.
        final reach = math.min(3.0, (_n - 1) / 2 + 1);
        final slots = <(double, int)>[
          for (var k = (pos - reach).ceil(); k <= pos + reach; k++)
            if ((k - pos).abs() < reach) (k - pos, k),
        ];
        // Farthest first, so the middle one is drawn on top.
        slots.sort((a, b) => b.$1.abs().compareTo(a.$1.abs()));
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            for (final (d, k) in slots)
              KeyedSubtree(
                key: ValueKey(k),
                child: _slot(style, d, widget.entries[k % _n]),
              ),
          ],
        );
      },
    );
  }

  /// Cover at distance [d] from the middle (in items, signed).
  Widget _slot(HelmaStyle style, double d, ShelfEntry entry) {
    final look = style.flow;
    final a = d.abs();
    final t = math.min(a, 1.0);
    final x = d.sign * (t * look.step + math.max(a - 1, 0) * look.farStep);
    final scale =
        (1 + (look.small - 1) * t) *
        (a > 1 ? 1 + (look.farScale - 1) * math.min(a - 1, 1) : 1);
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.0012) // perspective
      ..translateByDouble(x, FlowLook.at(look.drop, d), -60 * t, 1)
      ..rotateY(-d.clamp(-1.0, 1.0) * look.turn)
      ..rotateZ(FlowLook.at(look.tilt, d))
      ..scaleByDouble(scale, scale, 1, 1);
    return Transform(
      transform: m,
      alignment: Alignment.center,
      child: SizedBox.square(
        dimension: look.size,
        child: style.flowCover(
          entry,
          1 - t,
          math.min(look.dimNear * t + 0.2 * math.max(a - 1, 0), 0.85),
        ),
      ),
    );
  }
}
