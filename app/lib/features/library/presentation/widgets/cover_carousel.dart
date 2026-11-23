import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../../../../core/backend/models.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cover.dart';

const _big = 240.0;
const _small = 170.0;

/// Wrapping cover flow: the selected cover big and flat in the middle, its
/// neighbours smaller, dimmer and turned towards it.
///
/// A change of [selected] moves the strip the shortest way round on a
/// critically damped spring. A change mid-move starts from where the strip
/// is, keeping its speed, so fast presses never queue up. The controller
/// stops when the strip settles: no frames at rest.
class CoverCarousel extends StatefulWidget {
  const CoverCarousel({super.key, required this.items, required this.selected});

  final List<LibraryItem> items;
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

  int get _n => widget.items.length;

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
    if (old.items.length != _n) {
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

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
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
              child: _slot(d, widget.items[k % _n]),
            ),
        ],
      );
    },
  );

  /// Cover at distance [d] from the middle (in items, signed).
  Widget _slot(double d, LibraryItem item) {
    final a = d.abs();
    final t = math.min(a, 1.0);
    final x = d.sign * (t * 230 + math.max(a - 1, 0) * 95);
    final scale = (_big + (_small - _big) * t) / _big;
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.0012) // perspective
      ..translateByDouble(x, 0, -60 * t, 1)
      ..rotateY(-d.clamp(-1.0, 1.0) * 0.85)
      ..scaleByDouble(scale, scale, 1, 1);
    return Transform(
      transform: m,
      alignment: Alignment.center,
      child: _Framed(
        item: item,
        frame: 1 - t,
        dim: math.min(0.35 * t + 0.25 * math.max(a - 1, 0), 0.85),
      ),
    );
  }
}

/// Cover at the big size (decoded once, scaled by the transform), with the
/// accent frame faded by [frame] and darkened by [dim]. Neither uses an
/// offscreen layer.
class _Framed extends StatelessWidget {
  const _Framed({required this.item, required this.frame, required this.dim});
  final LibraryItem item;
  final double frame;
  final double dim;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(26),
      border: Border.all(
        color: Palette.accent.withValues(alpha: frame),
        width: 6,
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Cover(item: item, size: _big, dim: dim),
    ),
  );
}

/// Page dots; the wide one slides along with the selection.
class CarouselDots extends StatelessWidget {
  const CarouselDots({super.key, required this.count, required this.selected});
  final int count;
  final int selected;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < count; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: i == selected ? 22 : 10,
          height: 10,
          decoration: BoxDecoration(
            color: i == selected ? Palette.accent : Palette.surface,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
    ],
  );
}
