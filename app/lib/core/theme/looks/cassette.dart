import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../features/library/domain/shelf.dart';
import '../../backend/models.dart';
import '../../l10n/language.dart';
import '../../widgets/button_hint.dart';
import '../../widgets/cover.dart';
import '../../widgets/cut_text.dart';
import '../../widgets/fit_text.dart';
import '../../widgets/scrolling_text.dart';
import '../../widgets/spotify_mark.dart';
import '../art/common.dart';
import '../art/loading_dots.dart';
import '../art/pulse.dart';
import '../art/shapes.dart';
import '../helma_style.dart';
import '../look.dart';

/// Cassette: an 80s tape deck. Home tiles are tapes, covers sit in J-cards
/// with rainbow stripes, and now playing is a tape whose reels turn and
/// wind from left to right as it plays.
class CassetteStyle extends HelmaStyle {
  const CassetteStyle();

  static const deck = Color(0xff2b2320);
  static const deckLight = Color(0xff3a302b);
  static const label = Color(0xfff3ebdd);
  static const marigold = Color(0xfff7b32b);
  static const orange = Color(0xfff26b1d);
  static const red = Color(0xffd62839);
  static const teal = Color(0xff1a8f8a);
  static const chrome = Color(0xffb9b0a6);
  static const muted = Color(0xffa89a8c);
  static const shell = Color(0xff463a33);
  static const shadow = Color(0xff1b1513);
  static const window = Color(0xff1d1715);
  static const key = Color(0xff4d4039);
  static const lcd = Color(0xff14100f);
  static const tape = Color(0xff4a2f22);

  static const stripes = [marigold, orange, red, teal];

  static TextStyle kanit(double size, {Color color = label, int w = 800}) =>
      TextStyle(
        fontFamily: 'Kanit',
        fontStyle: FontStyle.italic,
        fontWeight: w >= 900 ? FontWeight.w900 : FontWeight.w800,
        fontSize: size,
        height: 1.05,
        color: color,
      );

  static TextStyle barlow(double size, {Color color = label, int w = 700}) =>
      TextStyle(
        fontFamily: 'BarlowSemiCondensed',
        fontWeight: w >= 700 ? FontWeight.w700 : FontWeight.w600,
        fontSize: size,
        color: color,
      );

  static TextStyle lcdText(double size) =>
      barlow(size, color: marigold).copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
        letterSpacing: 1.5,
      );

  @override
  Look get look => Look.cassette;
  @override
  Color get background => deck;
  @override
  Color get text => label;
  @override
  Color get dim => muted;
  @override
  Color get accent => marigold;
  @override
  Brightness get brightness => Brightness.dark;

  @override
  TextStyle get screenTitle => kanit(32);
  @override
  TextStyle get title => barlow(24);
  @override
  TextStyle get body => barlow(18, color: muted, w: 600);
  @override
  TextStyle get statusText => barlow(17);
  @override
  Color get statusBackground => const Color(0xff352b27);

  @override
  Widget backdrop({bool quiet = false}) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xff352b27), Color(0xff251e1b)],
      ),
    ),
    child: Align(alignment: Alignment.topCenter, child: Stripes(height: 16)),
  );

  @override
  Widget logo({double height = 80}) => SizedBox(
    height: height,
    width: height * 440 / 140,
    child: FittedBox(
      child: SizedBox(
        width: 440,
        height: 140,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 40,
              top: 56,
              child: Transform(
                transform: Matrix4.skewX(-16 * math.pi / 180),
                child: const Stripes(width: 380, height: 48),
              ),
            ),
            Positioned(
              left: 18,
              top: -10,
              child: Text(
                'Helma',
                style: kanit(112, w: 900).copyWith(
                  letterSpacing: -2,
                  foreground: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 10
                    ..strokeJoin = StrokeJoin.round
                    ..color = deck,
                ),
              ),
            ),
            Positioned(
              left: 18,
              top: -10,
              child: Text(
                'Helma',
                style: kanit(112, w: 900).copyWith(letterSpacing: -2),
              ),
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
        top: 16,
        left: 0,
        right: 0,
        child: Center(child: logo(height: 64)),
      ),
      Positioned(
        top: 116,
        left: 0,
        right: 0,
        child: Column(
          children: [
            for (var row = 0; row * 2 < tiles.length; row++) ...[
              if (row > 0) const SizedBox(height: 30),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (i, (kind, name))
                      in tiles.indexed.skip(row * 2).take(2)) ...[
                    if (i.isOdd) const SizedBox(width: 28),
                    _HomeThing(
                      kind: kind,
                      name: name,
                      selected: i == selected,
                      all: [for (final (_, n) in tiles) n],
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
  FlowLook get flow => const FlowLook(
    step: 212,
    farStep: 100,
    small: 0.66,
    farScale: 0.86,
    dimNear: 0.5,
    turn: 30 * math.pi / 180,
  );

  @override
  Widget flowCover(ShelfEntry entry, double focus, double darken) {
    final card = _JCard(
      size: flow.size,
      focus: focus,
      child: Cover(
        coverUrl: entry.coverUrl,
        color: entry.color,
        kind: entry.kind,
        source: entry.source,
        size: flow.size,
        dim: darken,
      ),
    );
    if (entry is! SeriesEntry) return card;
    // A stack of cases behind, up and to the right.
    final off = 12 + 2 * focus;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 2 * off - 2,
          top: -2 * off,
          child: _case(Color.lerp(const Color(0xff433832), deck, darken)!),
        ),
        Positioned(
          left: off,
          top: -off + 2,
          child: _case(Color.lerp(const Color(0xff5a4c44), deck, darken)!),
        ),
        card,
      ],
    );
  }

  Widget _case(Color c) => Container(
    width: flow.size,
    height: flow.size,
    decoration: BoxDecoration(
      color: c,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: const Color(0xff7a6a5f), width: 2),
    ),
  );

  @override
  Widget shelf(ShelfView v) => Stack(
    children: [
      Positioned(
        top: 26,
        left: 32,
        right: 32,
        child: oneLine(v.heading, kanit(20)),
      ),
      Positioned(top: 40, left: 0, right: 0, height: 270, child: v.carousel),
      Positioned(
        top: 318,
        left: 24,
        right: 24,
        child: ScrollingText(
          v.title,
          textAlign: TextAlign.center,
          style: kanit(30),
        ),
      ),
      Positioned(
        top: 362,
        left: 24,
        right: 24,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (v.loaded) ...[
              Icon(
                v.playing ? Icons.volume_up_rounded : Icons.pause_rounded,
                color: orange,
                size: 22,
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: ScrollingText(
                v.subtitle,
                style: barlow(20, color: orange),
              ),
            ),
          ],
        ),
      ),
      Positioned(
        bottom: 16,
        right: 28,
        child: _Lcd(
          text:
              '${(v.selected + 1).toString().padLeft(2, '0')} / '
              '${v.count.toString().padLeft(2, '0')}',
          size: 18,
        ),
      ),
    ],
  );

  @override
  Widget nowPlaying(NowPlayingView v) => Stack(
    children: [
      Positioned(
        top: 30,
        left: 32,
        child: _Deck(
          handwriting: v.item.title,
          progress: v.progress,
          turning: v.playing,
        ),
      ),
      Positioned(
        top: 30,
        left: 384,
        right: 16,
        bottom: 110,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The deck shows a tape, not a cover: what plays from Spotify
            // gets its cover here, small, with Spotify's mark.
            if (v.item.source == ItemSource.spotify)
              Row(
                children: [
                  Container(
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: key,
                        width: 2,
                        strokeAlign: BorderSide.strokeAlignOutside,
                      ),
                    ),
                    child: Cover.item(v.item, size: 64),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: oneLine(v.header, kanit(18, color: marigold)),
                  ),
                ],
              )
            else
              Text(v.header, style: kanit(18, color: marigold)),
            const SizedBox(height: 6),
            Flexible(
              child: CutText(v.item.title, maxLines: 3, style: kanit(24)),
            ),
            const SizedBox(height: 10),
            Flexible(child: CutText(v.line, maxLines: 2, style: barlow(22))),
            if (v.detail != null)
              oneLine(v.detail!, barlow(19, color: muted, w: 600)),
            if (v.hint case final hint?) ...[
              const SizedBox(height: 10),
              ButtonHint(button: hint.button, label: hint.label),
            ],
          ],
        ),
      ),
      Positioned(
        left: 32,
        right: 32,
        bottom: 26,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const _Key(icon: _KeyIcon.back),
            const SizedBox(width: 10),
            _Key(
              icon: v.playing ? _KeyIcon.pause : _KeyIcon.play,
              wide: true,
              // Loading: already pressed in, dots until it plays.
              down: v.playing || v.loading,
              loading: v.loading,
              // A cover's page: A plays it.
              lit: v.preview,
            ),
            const SizedBox(width: 10),
            const _Key(icon: _KeyIcon.forward),
            const Spacer(),
            if (v.progress case final progress?)
              ValueListenableBuilder(
                valueListenable: progress,
                builder: (context, p, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _Lcd(text: _clock(p.position), size: 30),
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.lengthOf(formatDuration(p.length)),
                      style: barlow(18, color: muted, w: 600),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );

  /// mm:ss, like a tape counter.
  static String _clock(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:'
      '${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget listRow({
    required IconData icon,
    Language? flag,
    required String label,
    required bool selected,
    required RowValue value,
  }) {
    final fg = selected ? deck : CassetteStyle.label;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      height: 52,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: selected ? CassetteStyle.label : deckLight,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [BoxShadow(color: shadow, offset: Offset(0, 4))],
      ),
      child: Row(
        children: [
          if (selected)
            const RotatedBox(
              quarterTurns: 1,
              child: Stripes(width: 52, height: 12),
            )
          else
            const SizedBox(width: 12),
          const SizedBox(width: 14),
          if (flag != null)
            languageFlag(flag)
          else
            Icon(icon, size: 26, color: selected ? red : muted),
          const SizedBox(width: 14),
          Expanded(
            child: ScrollingText(
              label,
              active: selected,
              style: kanit(22, color: fg),
            ),
          ),
          const SizedBox(width: 10),
          rowValue(
            value,
            selected ? deck : muted,
            barlow(
              value is RowChoice ? 22 : 18,
              w: value is RowChoice ? 700 : 600,
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
    );
  }

  @override
  Widget buttonBadge(String button) => Container(
    padding: const EdgeInsets.fromLTRB(8, 1, 8, 2),
    decoration: BoxDecoration(
      color: key,
      borderRadius: BorderRadius.circular(5),
      boxShadow: const [BoxShadow(color: shadow, offset: Offset(0, 3))],
    ),
    child: Text(button, style: barlow(17)),
  );

  @override
  Widget sourceMark(double size) => SpotifyMark(size: size, ring: deck);

  @override
  Widget coverPlaceholder(Color color, ItemKind kind, double size) =>
      ColoredBox(
        color: color,
        child: Center(
          child: MotifIcon(
            kind == ItemKind.audiobook ? Motif.book : Motif.note,
            color: HelmaStyle.onCover(color, light: label, dark: deck),
            size: size * 0.48,
          ),
        ),
      );
}

/// The four rainbow stripes, stacked.
class Stripes extends StatelessWidget {
  const Stripes({super.key, this.width, required this.height});
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: Column(
      children: [
        for (final c in CassetteStyle.stripes)
          Expanded(
            child: ColoredBox(color: c, child: const SizedBox.expand()),
          ),
      ],
    ),
  );
}

/// A home tile: a thing from beside the tape deck, with [name] on it.
/// Stories are a cassette, music a record in its sleeve, the learning
/// games a game cartridge and settings a panel of knobs and sliders.
class _HomeThing extends StatelessWidget {
  const _HomeThing({
    required this.kind,
    required this.name,
    required this.selected,
    required this.all,
  });
  final HomeTileKind kind;
  final String name;
  final bool selected;

  /// Every tile's name, so all get the same type.
  final List<String> all;

  static const _size = Size(184, 124);

  @override
  Widget build(BuildContext context) {
    final thing = Container(
      width: _size.width,
      height: _size.height,
      // Selected: framed in marigold. Otherwise dimmed, without an
      // offscreen layer: a veil of the deck colour on top.
      foregroundDecoration: BoxDecoration(
        color: selected ? null : CassetteStyle.deck.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(10),
        border: selected
            ? Border.all(
                color: CassetteStyle.marigold,
                width: 4,
                strokeAlign: BorderSide.strokeAlignOutside,
              )
            : null,
      ),
      child: switch (kind) {
        HomeTileKind.stories => _tape(),
        HomeTileKind.music => _record(),
        HomeTileKind.learn => _cartridge(),
        HomeTileKind.settings => _panel(),
      },
    );
    if (!selected) return thing;
    return Transform.translate(
      offset: const Offset(0, -14),
      child: Transform.scale(scale: 1.06, child: thing),
    );
  }

  /// The name in the first type that fits every tile, then the deck's
  /// narrower type ("Einstellungen").
  Widget _name() => FitText(
    name,
    together: all,
    textAlign: TextAlign.start,
    styles: [
      CassetteStyle.kanit(22, color: CassetteStyle.deck),
      CassetteStyle.kanit(19, color: CassetteStyle.deck),
      CassetteStyle.barlow(21, color: CassetteStyle.deck),
      CassetteStyle.barlow(19, color: CassetteStyle.deck),
    ],
  );

  /// A picture too, for children who can't read yet.
  Widget _icon(double size) => MotifIcon(
    switch (kind) {
      HomeTileKind.stories => Motif.book,
      HomeTileKind.music => Motif.note,
      HomeTileKind.learn => Motif.learn,
      HomeTileKind.settings => Motif.gear,
    },
    color: CassetteStyle.red,
    size: size,
    hole: CassetteStyle.label,
  );

  /// A paper label: the name, the picture, and the stripes along its foot.
  Widget _label({required double height, double stripes = 22}) => Container(
    height: height,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: CassetteStyle.label,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Stack(
      children: [
        // Clear of the picture on the right.
        Positioned(left: 10, right: 60, top: 4, child: _name()),
        Positioned(
          right: 4,
          top: 1,
          child: _icon((height - stripes - 2).clamp(0, 52)),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Stripes(height: stripes),
        ),
      ],
    ),
  );

  BoxDecoration _shell({BorderRadius? radius}) => BoxDecoration(
    color: CassetteStyle.shell,
    borderRadius: radius ?? BorderRadius.circular(10),
    boxShadow: [
      BoxShadow(
        color: CassetteStyle.shadow,
        offset: Offset(0, selected ? 14 : 6),
        spreadRadius: selected ? -6 : 0,
      ),
    ],
  );

  /// A cassette: its label, and the window with the two reels.
  Widget _tape() => Container(
    padding: const EdgeInsets.all(10),
    decoration: _shell(),
    child: Stack(
      children: [
        _label(height: 76),
        Positioned(
          left: 36,
          right: 36,
          bottom: 2,
          child: Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: CassetteStyle.window,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [for (var i = 0; i < 2; i++) const _Ring()],
            ),
          ),
        ),
      ],
    ),
  );

  /// A record half out of its sleeve.
  Widget _record() => Stack(
    children: [
      const Positioned(
        right: 2,
        top: 8,
        child: SizedBox(
          width: 108,
          height: 108,
          child: CustomPaint(painter: _Vinyl()),
        ),
      ),
      Positioned(
        left: 0,
        top: 0,
        bottom: 0,
        width: 126,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: CassetteStyle.label,
            borderRadius: BorderRadius.circular(5),
            boxShadow: const [
              BoxShadow(color: CassetteStyle.shadow, offset: Offset(4, 0)),
            ],
          ),
          child: Stack(
            children: [
              Positioned(left: 10, right: 10, top: 6, child: _name()),
              Positioned(left: 37, top: 40, child: _icon(52)),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Stripes(height: 22),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  /// A game cartridge: label on top, grip ridges, and the row of gold
  /// contacts it is pushed in by.
  Widget _cartridge() => Column(
    children: [
      Container(
        height: 104,
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
        decoration: _shell(
          radius: const BorderRadius.vertical(
            top: Radius.circular(10),
            bottom: Radius.circular(4),
          ),
        ),
        child: Column(
          children: [
            _label(height: 76),
            const Spacer(),
            for (var i = 0; i < 2; i++)
              Container(
                height: 3,
                margin: const EdgeInsets.fromLTRB(30, 0, 30, 3),
                color: CassetteStyle.deck,
              ),
          ],
        ),
      ),
      Container(
        width: 128,
        height: 20,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 5),
        decoration: const BoxDecoration(
          color: CassetteStyle.key,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(4)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < 10; i++)
              Container(width: 6, color: CassetteStyle.marigold),
          ],
        ),
      ),
    ],
  );

  /// A panel off the deck: a name plate, two knobs and three sliders.
  Widget _panel() => Container(
    padding: const EdgeInsets.all(10),
    decoration: _shell(),
    child: Column(
      children: [
        _label(height: 52, stripes: 8),
        const Spacer(),
        SizedBox(
          height: 44,
          child: Row(
            children: [
              const SizedBox(width: 6),
              for (final turn in const [-0.6, 0.9]) ...[
                Transform.rotate(angle: turn, child: const _Knob()),
                const SizedBox(width: 8),
              ],
              const Spacer(),
              for (final (at, color) in const [
                (0.2, CassetteStyle.marigold),
                (0.7, CassetteStyle.red),
                (0.45, CassetteStyle.teal),
              ]) ...[_Slider(at: at, color: color), const SizedBox(width: 8)],
            ],
          ),
        ),
      ],
    ),
  );
}

/// A record: black, a few grooves catching the light, a red label.
class _Vinyl extends CustomPainter {
  const _Vinyl();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = CassetteStyle.lcd);
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = CassetteStyle.chrome.withValues(alpha: 0.25);
    for (final f in const [0.9, 0.76, 0.62, 0.5]) {
      canvas.drawCircle(c, r * f, groove);
    }
    canvas
      ..drawCircle(c, r * 0.36, Paint()..color = CassetteStyle.red)
      ..drawCircle(c, r * 0.07, Paint()..color = CassetteStyle.label);
  }

  @override
  bool shouldRepaint(_Vinyl old) => false;
}

/// A chrome knob with its pointer.
class _Knob extends StatelessWidget {
  const _Knob();

  @override
  Widget build(BuildContext context) => Container(
    width: 34,
    height: 34,
    alignment: Alignment.topCenter,
    padding: const EdgeInsets.only(top: 4),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: CassetteStyle.chrome,
      border: Border.all(color: CassetteStyle.window, width: 3),
    ),
    child: Container(width: 4, height: 12, color: CassetteStyle.deck),
  );
}

/// A slider in its slot, [at] 0 (top) to 1 (bottom).
class _Slider extends StatelessWidget {
  const _Slider({required this.at, required this.color});
  final double at;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 16,
    child: Stack(
      alignment: Alignment.topCenter,
      children: [
        Container(
          width: 6,
          decoration: BoxDecoration(
            color: CassetteStyle.window,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        Align(
          alignment: Alignment(0, at * 2 - 1),
          child: Container(
            height: 10,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Ring extends StatelessWidget {
  const _Ring();

  @override
  Widget build(BuildContext context) => Container(
    width: 14,
    height: 14,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: CassetteStyle.chrome, width: 3),
    ),
  );
}

/// A cover in its J-card case: a stripe band down the left edge, a glint,
/// and a frame that turns marigold in the middle ([focus]).
class _JCard extends StatelessWidget {
  const _JCard({required this.size, required this.focus, required this.child});
  final double size, focus;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    foregroundDecoration: BoxDecoration(
      borderRadius: BorderRadius.circular(6),
      border: Border.all(
        color: Color.lerp(CassetteStyle.key, CassetteStyle.marigold, focus)!,
        width: 3 + 2 * focus,
        strokeAlign: BorderSide.strokeAlignOutside,
      ),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Stack(
        children: [
          child,
          const Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: RotatedBox(
              quarterTurns: 1,
              child: Stripes(width: 240, height: 18),
            ),
          ),
          const Positioned.fill(child: CustomPaint(painter: _Glint())),
        ],
      ),
    ),
  );
}

class _Glint extends CustomPainter {
  const _Glint();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas
      ..drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(w * 0.3, 0)
          ..lineTo(0, h * 0.42)
          ..close(),
        Paint()..color = const Color(0x40ffffff),
      )
      ..drawPath(
        Path()
          ..moveTo(w * 0.95, 0)
          ..lineTo(w, 0)
          ..lineTo(w, h * 0.1)
          ..lineTo(w * 0.2, h)
          ..lineTo(w * 0.13, h)
          ..close(),
        Paint()..color = const Color(0x14ffffff),
      );
  }

  @override
  bool shouldRepaint(_Glint old) => false;
}

/// The tape in the deck: a handwritten label, side A, and the window with
/// both reels. Tape winds from the left reel to the right as [progress]
/// grows; the hubs turn while [turning].
class _Deck extends StatelessWidget {
  const _Deck({
    required this.handwriting,
    required this.progress,
    required this.turning,
  });
  final String handwriting;

  /// Null: the tape sits at the start.
  final ValueListenable<Progress>? progress;
  final bool turning;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 330,
      height: 210,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CassetteStyle.shell,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(color: CassetteStyle.shadow, offset: Offset(0, 8)),
        ],
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: CassetteStyle.label,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 14,
              right: 44,
              top: 2,
              child: ScrollingText(
                handwriting,
                style: const TextStyle(
                  fontFamily: 'Caveat',
                  fontSize: 30,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  fontVariations: [FontVariation('wght', 700)],
                  color: CassetteStyle.deck,
                ),
              ),
            ),
            Positioned(
              right: 12,
              top: 4,
              child: Text(
                'A',
                style: CassetteStyle.kanit(26, color: CassetteStyle.red),
              ),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Stripes(height: 42),
            ),
            Positioned(
              left: 52,
              right: 52,
              top: 52,
              height: 84,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: CassetteStyle.window,
                  borderRadius: BorderRadius.circular(42),
                  border: Border.all(color: const Color(0xff0e0b0a), width: 3),
                ),
                child: switch (progress) {
                  null => const CustomPaint(
                    painter: _Reels(fraction: 0, turn: 0),
                  ),
                  final progress => ValueListenableBuilder(
                    valueListenable: progress,
                    builder: (_, p, _) => Pulse(
                      every: const Duration(milliseconds: 90),
                      running: turning,
                      builder: (_, frame) => CustomPaint(
                        painter: _Reels(
                          fraction: p.fraction,
                          turn: frame * math.pi / 12,
                        ),
                      ),
                    ),
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Reels extends CustomPainter {
  const _Reels({required this.fraction, required this.turn});
  final double fraction, turn;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final tapePaint = Paint()..color = CassetteStyle.tape;
    for (final (x, r) in [
      (55.0, 20 + 38 * (1 - fraction)),
      (size.width - 55, 20 + 38 * fraction),
    ]) {
      final c = Offset(x, cy);
      canvas.drawCircle(c, r, tapePaint);
      // Hub: a cream ring with six teeth, turning.
      canvas.drawCircle(c, 15, Paint()..color = CassetteStyle.label);
      final tooth = Paint()..color = CassetteStyle.window;
      for (var k = 0; k < 6; k++) {
        final a = turn + k * math.pi / 3;
        canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * 9, 2.6, tooth);
      }
      canvas.drawCircle(c, 5, tooth);
    }
  }

  @override
  bool shouldRepaint(_Reels old) =>
      old.fraction != fraction || old.turn != turn;
}

enum _KeyIcon { back, play, pause, forward }

/// A chunky deck key; [down] when it is the one pressed.
class _Key extends StatelessWidget {
  const _Key({
    required this.icon,
    this.wide = false,
    this.down = false,
    this.lit = false,
    this.loading = false,
  });
  final _KeyIcon icon;

  /// [LoadingDots] instead of the icon.
  final bool loading;

  /// [down]: pressed in; [lit]: orange but up, the key A presses.
  final bool wide, down, lit;

  @override
  Widget build(BuildContext context) {
    final fg = down || lit ? CassetteStyle.deck : CassetteStyle.label;
    return Transform.translate(
      offset: Offset(0, down ? 4 : 0),
      child: Container(
        width: wide ? 110 : 76,
        height: 64,
        decoration: BoxDecoration(
          color: down || lit ? CassetteStyle.orange : CassetteStyle.key,
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            BoxShadow(
              color: CassetteStyle.shadow,
              offset: Offset(0, down ? 2 : 6),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: loading
            ? LoadingDots(color: fg, size: 11)
            : Icon(
                switch (icon) {
                  _KeyIcon.back => Icons.fast_rewind_rounded,
                  _KeyIcon.play => Icons.play_arrow_rounded,
                  _KeyIcon.pause => Icons.pause_rounded,
                  _KeyIcon.forward => Icons.fast_forward_rounded,
                },
                size: 38,
                color: fg,
              ),
      ),
    );
  }
}

/// Amber digits in a dark window.
class _Lcd extends StatelessWidget {
  const _Lcd({required this.text, required this.size});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: size * 0.4, vertical: 2),
    decoration: BoxDecoration(
      color: CassetteStyle.lcd,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: CassetteStyle.key, width: 2),
    ),
    child: Text(text, style: CassetteStyle.lcdText(size)),
  );
}
