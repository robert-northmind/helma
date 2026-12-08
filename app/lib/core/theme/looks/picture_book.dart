import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/language.dart';
import '../../../features/library/domain/shelf.dart';
import '../../backend/models.dart';
import '../../widgets/button_hint.dart';
import '../../widgets/cover.dart';
import '../../widgets/cut_text.dart';
import '../../widgets/fit_text.dart';
import '../../widgets/scrolling_text.dart';
import '../../widgets/spotify_mark.dart';
import '../art/common.dart';
import '../art/loading_dots.dart';
import '../art/shapes.dart';
import '../helma_style.dart';
import '../look.dart';

/// Picture book: Nordic cut paper. A fjord-blue sky over paper hills,
/// covers pinned with tape, and a bird that hops along a dotted path as a
/// story plays. The logo has two birds perched on its letters.
class PictureBookStyle extends HelmaStyle {
  const PictureBookStyle();

  static const sky = Color(0xffd7e8ec);
  static const spruce = Color(0xff1f5450);
  static const moss = Color(0xff7fae79);
  static const lingonberry = Color(0xffc9314a);
  static const cloudberry = Color(0xfff4a93b);
  static const ink = Color(0xff14302d);
  static const paper = Color(0xffffffff);
  static const kraft = Color(0xffebddc4);
  static const muted = Color(0xff4e6e6a);
  static const cream = Color(0xfffff6e6);

  static TextStyle g(double size, int weight, Color color, {double? height}) =>
      TextStyle(
        fontFamily: 'Grandstander',
        fontSize: size,
        fontWeight: FontWeight.values[weight ~/ 100 - 1],
        fontVariations: [FontVariation('wght', weight.toDouble())],
        color: color,
        height: height,
      );

  @override
  Look get look => Look.pictureBook;
  @override
  Color get background => sky;
  @override
  Color get text => ink;
  @override
  Color get dim => muted;
  @override
  Color get accent => lingonberry;
  @override
  Brightness get brightness => Brightness.light;

  @override
  TextStyle get screenTitle => g(32, 800, ink);
  @override
  TextStyle get title => g(24, 800, ink);
  @override
  TextStyle get body => g(18, 600, muted);
  @override
  TextStyle get statusText => g(16, 700, ink);
  @override
  Color get statusBackground => sky;

  @override
  double get coverRadius => 0.015;

  @override
  Widget backdrop({bool quiet = false}) => quiet
      ? const ColoredBox(color: sky)
      : const RepaintBoundary(
          child: CustomPaint(painter: _Hills(), child: SizedBox.expand()),
        );

  @override
  Widget logo({double height = 80}) => SizedBox(
    height: height,
    width: height * 372 / 150,
    child: FittedBox(
      child: SizedBox(
        width: 372,
        height: 150,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 4,
              top: 6,
              child: Text(
                'Helma',
                style: g(
                  116,
                  900,
                  spruce,
                  height: 1.1,
                ).copyWith(letterSpacing: -2),
              ),
            ),
            // Perched on the H and on the l.
            const Positioned(
              left: 3,
              top: -12,
              child: Bird(body: lingonberry, scale: 1.15),
            ),
            const Positioned(
              left: 123,
              top: -10,
              child: Bird(body: cloudberry, scale: 0.82),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget home(List<(HomeTileKind, String)> tiles, int selected) => Stack(
    children: [
      Positioned(
        top: 44,
        left: 0,
        right: 0,
        child: Column(
          children: [
            for (var row = 0; row * 2 < tiles.length; row++) ...[
              if (row > 0) const SizedBox(height: 28),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (i, (kind, label))
                      in tiles.indexed.skip(row * 2).take(2)) ...[
                    if (i.isOdd) const SizedBox(width: 30),
                    _HomeTile(
                      kind: kind,
                      label: label,
                      selected: i == selected,
                      index: i,
                      all: [for (final (_, l) in tiles) l],
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    ],
  );

  @override
  FlowLook get flow => FlowLook(
    step: 212,
    farStep: 100,
    small: 0.66,
    farScale: 0.86,
    dimNear: 0.35,
    tilt: [
      for (final deg in [-7, -4, -2, 4, 7]) deg * math.pi / 180,
    ],
    drop: const [18, 8, 0, 8, 18],
  );

  @override
  Widget flowCover(ShelfEntry entry, double focus, double darken) {
    final card = _Pinned(
      size: flow.size,
      tape: focus,
      tapeTurn: -4,
      child: Cover(
        coverUrl: entry.coverUrl,
        color: entry.color,
        kind: entry.kind,
        source: entry.source,
        size: flow.size - 20,
        dim: darken,
      ),
    );
    if (entry is! SeriesEntry) return card;
    // A series: another card tucked behind, down to the left.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -14,
          top: 8,
          child: Container(
            width: flow.size,
            height: flow.size,
            decoration: BoxDecoration(
              color: Color.lerp(kraft, sky, darken),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: ink.withValues(alpha: 0.6), width: 1),
            ),
          ),
        ),
        card,
      ],
    );
  }

  @override
  Widget shelf(ShelfView v) => Stack(
    children: [
      Positioned(
        top: 8,
        left: 32,
        right: 32,
        child: Row(
          children: [
            const Bird(body: lingonberry, scale: 0.6),
            const SizedBox(width: 8),
            Flexible(child: oneLine(v.heading, g(20, 800, spruce))),
          ],
        ),
      ),
      Positioned(top: 22, left: 0, right: 0, height: 280, child: v.carousel),
      Positioned(
        top: 297,
        left: 24,
        right: 24,
        child: ScrollingText(
          v.title,
          textAlign: TextAlign.center,
          style: g(32, 800, ink, height: 1.2),
        ),
      ),
      Positioned(
        top: 338,
        left: 24,
        right: 24,
        child: Center(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
            decoration: BoxDecoration(
              color: spruce,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (v.loaded) ...[
                  Icon(
                    v.playing ? Icons.volume_up_rounded : Icons.pause_rounded,
                    color: cloudberry,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: ScrollingText(v.subtitle, style: g(19, 700, paper)),
                ),
              ],
            ),
          ),
        ),
      ),
      Positioned(
        bottom: 22,
        left: 0,
        right: 0,
        child: PageDots(
          count: v.count,
          selected: v.selected,
          gap: 10,
          dot: (on) => Container(
            width: on ? 13 : 11,
            height: on ? 13 : 11,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? cloudberry : paper.withValues(alpha: 0.55),
              border: on ? Border.all(color: ink, width: 3) : null,
            ),
          ),
          overflowStyle: g(19, 700, paper),
        ),
      ),
    ],
  );

  @override
  Widget nowPlaying(NowPlayingView v) {
    // A cover's page has no path below: sit lower instead.
    final dy = v.preview ? 40.0 : 0.0;
    return Stack(
      children: [
        Positioned(
          top: 34 + dy,
          left: 40,
          child: Transform.rotate(
            angle: -3 * math.pi / 180,
            child: _Pinned(
              size: 216,
              tape: 1,
              tapeTurn: 5,
              child: Cover.item(v.item, size: 196),
            ),
          ),
        ),
        Positioned(
          top: 34 + dy,
          left: 292,
          right: 32,
          bottom: v.preview ? 16 : 112,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(v.header, style: g(18, 700, lingonberry)),
              const SizedBox(height: 4),
              Flexible(
                child: CutText(
                  v.item.title,
                  maxLines: 2,
                  style: g(31, 800, ink, height: 1.05),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: CutText(
                  v.line,
                  maxLines: 2,
                  style: g(22, 700, spruce, height: 1.15),
                ),
              ),
              if (v.detail != null) Text(v.detail!, style: g(18, 600, muted)),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _Blob(playing: v.playing, loading: v.loading),
                  if (v.hint case final hint?) ...[
                    const Spacer(),
                    ButtonHint(button: hint.button, label: hint.label),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (v.progress case final progress?)
          Positioned(
            left: 32,
            right: 32,
            bottom: 8,
            child: ValueListenableBuilder(
              valueListenable: progress,
              builder: (_, p, _) => Column(
                children: [
                  SizedBox(
                    height: 70,
                    width: double.infinity,
                    child: _BirdPath(fraction: p.fraction),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          formatDuration(p.position),
                          style: g(19, 700, paper),
                        ),
                        Text(
                          formatDuration(p.length),
                          style: g(19, 700, paper),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget listRow({
    required IconData icon,
    Language? flag,
    required String label,
    required bool selected,
    required RowValue value,
  }) {
    final fg = selected ? paper : ink;
    return Container(
      margin: const EdgeInsets.only(bottom: 10, right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(
        color: selected ? lingonberry : paper,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(14),
          topRight: Radius.circular(18),
          bottomRight: Radius.circular(12),
          bottomLeft: Radius.circular(16),
        ),
        boxShadow: [
          BoxShadow(color: selected ? ink : spruce, offset: const Offset(4, 5)),
        ],
      ),
      child: Row(
        children: [
          if (flag != null)
            languageFlag(flag)
          else
            Icon(icon, size: 28, color: selected ? paper : spruce),
          const SizedBox(width: 14),
          Expanded(
            child: ScrollingText(
              label,
              active: selected,
              style: g(22, 800, fg),
            ),
          ),
          const SizedBox(width: 10),
          rowValue(
            value,
            selected ? paper : muted,
            g(
              value is RowChoice ? 22 : 18,
              value is RowChoice ? 800 : 600,
              muted,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget buttonBadge(String button) => Container(
    width: 28,
    height: 28,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: spruce, shape: BoxShape.circle),
    child: Text(button, style: g(16, 800, paper, height: 1)),
  );

  /// A sticker on paper, put on a little askew.
  @override
  Widget sourceMark(double size) => Transform.rotate(
    angle: -8 * math.pi / 180,
    child: SpotifyMark(size: size, ring: paper),
  );

  @override
  Widget coverPlaceholder(Color color, ItemKind kind, double size) =>
      ColoredBox(
        color: color,
        child: Center(
          child: MotifIcon(
            kind == ItemKind.audiobook ? Motif.book : Motif.note,
            color: HelmaStyle.onCover(color, light: cream, dark: spruce),
            size: size * 0.5,
          ),
        ),
      );
}

/// A cover on white paper with a hard shadow, and a strip of tape at the
/// top shown by [tape] (0–1).
class _Pinned extends StatelessWidget {
  const _Pinned({
    required this.size,
    required this.tape,
    required this.tapeTurn,
    required this.child,
  });

  final double size, tape, tapeTurn;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: PictureBookStyle.paper,
          borderRadius: BorderRadius.circular(6),
          boxShadow: [
            BoxShadow(
              color: PictureBookStyle.ink.withValues(alpha: 0.85),
              offset: const Offset(5, 6),
            ),
          ],
        ),
        child: child,
      ),
      if (tape > 0)
        Positioned(
          top: -12,
          left: size / 2 - 44,
          child: Transform.rotate(
            angle: tapeTurn * math.pi / 180,
            child: Container(
              width: 88,
              height: 26,
              color: PictureBookStyle.cloudberry.withValues(alpha: 0.78 * tape),
            ),
          ),
        ),
    ],
  );
}

class _HomeTile extends StatelessWidget {
  const _HomeTile({
    required this.kind,
    required this.label,
    required this.selected,
    required this.index,
    required this.all,
  });

  /// Every tile's label, so all get the same type.
  final List<String> all;
  final HomeTileKind kind;
  final String label;
  final bool selected;
  final int index;

  static const _turn = [-3.0, 2.0, 1.5, -2.0];
  static const _lift = [0.0, -8.0, -4.0, 2.0];

  @override
  Widget build(BuildContext context) {
    final (motif, color, size) = switch (kind) {
      HomeTileKind.stories => (Motif.book, PictureBookStyle.lingonberry, 70.0),
      HomeTileKind.music => (Motif.note, PictureBookStyle.spruce, 64.0),
      HomeTileKind.learn => (Motif.learn, PictureBookStyle.lingonberry, 64.0),
      HomeTileKind.settings => (Motif.gear, PictureBookStyle.moss, 62.0),
    };
    return Transform.translate(
      offset: Offset(0, _lift[index % 4] + (selected ? -6 : 0)),
      child: Transform.rotate(
        angle: _turn[index % 4] * math.pi / 180,
        child: Container(
          width: 180,
          height: 156,
          decoration: BoxDecoration(
            color: selected
                ? PictureBookStyle.lingonberry
                : PictureBookStyle.paper,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(22),
              bottomRight: Radius.circular(16),
              bottomLeft: Radius.circular(24),
            ),
            boxShadow: [
              BoxShadow(
                color: selected
                    ? PictureBookStyle.ink
                    : PictureBookStyle.spruce,
                offset: selected ? const Offset(8, 10) : const Offset(6, 7),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              MotifIcon(
                motif,
                color: selected ? PictureBookStyle.paper : color,
                size: size,
                hole: selected
                    ? PictureBookStyle.lingonberry
                    : PictureBookStyle.paper,
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: FitText(
                  label,
                  together: all,
                  styles: [
                    for (final size in const [26.0, 22.0, 20.0])
                      PictureBookStyle.g(
                        size,
                        800,
                        selected
                            ? PictureBookStyle.paper
                            : PictureBookStyle.ink,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The play/pause button: a hand-cut red blob.
class _Blob extends StatelessWidget {
  const _Blob({required this.playing, this.loading = false});
  final bool playing, loading;

  @override
  Widget build(BuildContext context) => Container(
    width: 86,
    height: 82,
    decoration: const BoxDecoration(
      color: PictureBookStyle.lingonberry,
      borderRadius: BorderRadius.only(
        topLeft: Radius.elliptical(40, 43),
        topRight: Radius.elliptical(46, 38),
        bottomRight: Radius.elliptical(43, 44),
        bottomLeft: Radius.elliptical(43, 39),
      ),
      boxShadow: [BoxShadow(color: PictureBookStyle.ink, offset: Offset(5, 6))],
    ),
    alignment: Alignment.center,
    child: loading
        ? const LoadingDots(color: PictureBookStyle.paper, size: 13)
        : Icon(
            playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: 52,
            color: PictureBookStyle.paper,
          ),
  );
}

/// Paper hills along the bottom, with a few spruce trees.
class _Hills extends CustomPainter {
  const _Hills();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = PictureBookStyle.sky);
    // Drawn in a 640×170 box at the bottom.
    canvas
      ..save()
      // Low enough that shelf titles stay on the sky.
      ..translate(0, size.height - 156)
      ..scale(size.width / 640, 1);
    canvas
      ..drawPath(
        Path()
          ..moveTo(0, 70)
          ..cubicTo(110, 20, 210, 100, 330, 62)
          ..cubicTo(450, 24, 560, 22, 640, 60)
          ..lineTo(640, 170)
          ..lineTo(0, 170)
          ..close(),
        Paint()..color = PictureBookStyle.moss,
      )
      ..drawPath(
        Path()
          ..moveTo(0, 120)
          ..cubicTo(140, 80, 260, 140, 380, 108)
          ..cubicTo(500, 76, 560, 86, 640, 112)
          ..lineTo(640, 170)
          ..lineTo(0, 170)
          ..close(),
        Paint()..color = PictureBookStyle.spruce,
      );
    final tree = Paint()..color = PictureBookStyle.ink;
    for (final (x, top, w, h) in [
      (592.0, 40.0, 28.0, 30.0),
      (618.0, 50.0, 22.0, 24.0),
      (34.0, 52.0, 24.0, 26.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, top)
          ..lineTo(x + w / 2, top + h)
          ..lineTo(x - w / 2, top + h)
          ..close(),
        tree,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Hills old) => false;
}

/// Progress: a dotted path over the hills, the part heard drawn in
/// cloudberry, and a bird standing where the story is.
class _BirdPath extends StatelessWidget {
  const _BirdPath({required this.fraction});
  final double fraction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      final path = _path(size);
      final metric = path.computeMetrics().first;
      final at = metric.getTangentForOffset(
        metric.length * fraction.clamp(0, 1),
      )!;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _PathPainter(path, fraction)),
          ),
          Positioned(
            left: at.position.dx - 20,
            top: at.position.dy - 30,
            child: const Bird(body: PictureBookStyle.lingonberry),
          ),
        ],
      );
    },
  );

  static Path _path(Size s) {
    final sx = s.width / 576, sy = s.height / 70;
    return Path()
      ..moveTo(6 * sx, 50 * sy)
      ..cubicTo(100 * sx, 10 * sy, 190 * sx, 66 * sy, 288 * sx, 36 * sy)
      ..cubicTo(386 * sx, 6 * sy, 480 * sx, 14 * sy, 570 * sx, 46 * sy);
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter(this.path, this.fraction);
  final Path path;
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final metric = path.computeMetrics().first;
    final dot = Paint()..color = PictureBookStyle.paper.withValues(alpha: 0.7);
    for (var d = 0.0; d < metric.length; d += 12) {
      canvas.drawCircle(metric.getTangentForOffset(d)!.position, 2.5, dot);
    }
    canvas.drawPath(
      metric.extractPath(0, metric.length * fraction.clamp(0, 1)),
      Paint()
        ..color = PictureBookStyle.cloudberry
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.fraction != fraction;
}
