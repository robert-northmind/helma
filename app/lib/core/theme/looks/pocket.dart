import 'package:flutter/material.dart';

import '../../../features/library/domain/shelf.dart';
import '../../backend/models.dart';
import '../../l10n/language.dart';
import '../../widgets/button_hint.dart';
import '../../widgets/cover.dart';
import '../../widgets/cut_text.dart';
import '../../widgets/fit_text.dart';
import '../../widgets/flag.dart';
import '../../widgets/scrolling_text.dart';
import '../../widgets/spotify_mark.dart';
import '../art/common.dart';
import '../art/loading_dots.dart';
import '../art/pixel.dart';
import '../art/pulse.dart';
import '../helma_style.dart';
import '../look.dart';

/// Pocket: an 8-bit handheld in grape and bubblegum. Pixel letters,
/// notched pixel boxes, scanlines, a bouncing cursor and a progress bar of
/// blocks.
class PocketStyle extends HelmaStyle {
  const PocketStyle();

  static const ink = Color(0xff1e1433);
  static const grape = Color(0xff5b3f99);
  static const bubblegum = Color(0xfff2709c);
  static const butter = Color(0xffffe07a);
  static const mist = Color(0xffede6f7);
  static const lilac = Color(0xff9c8dc0);
  static const groove = Color(0xff33245a);

  static const _jersey = 'Jersey15';
  static const _silk = 'Silkscreen';
  static const _vt = 'VT323';

  static const _label = TextStyle(
    fontFamily: _silk,
    fontWeight: FontWeight.w700,
    fontSize: 18,
    color: lilac,
    height: 1,
  );

  @override
  Look get look => Look.pocket;
  @override
  Color get background => ink;
  @override
  Color get text => mist;
  @override
  Color get dim => lilac;
  @override
  Color get accent => butter;
  @override
  Brightness get brightness => Brightness.dark;

  @override
  TextStyle get screenTitle =>
      const TextStyle(fontFamily: _jersey, fontSize: 40, color: mist);
  @override
  TextStyle get title =>
      const TextStyle(fontFamily: _jersey, fontSize: 30, color: mist);
  @override
  TextStyle get body => const TextStyle(
    fontFamily: _jersey,
    fontSize: 22,
    height: 1.2,
    color: lilac,
  );
  @override
  // Jersey has one, heavy weight: small, or with a bold made up from it,
  // its figures fill in (the hole of an 8). The clock and the figures to
  // read off are in VT323, a thin terminal font.
  TextStyle get statusText =>
      const TextStyle(fontFamily: _vt, fontSize: 24, height: 1, color: mist);
  @override
  FontWeight get strong => FontWeight.w400;
  @override
  TextStyle get figures => const TextStyle(fontFamily: _vt, color: mist);
  @override
  Color get statusBackground => ink;

  @override
  double get coverRadius => 0;

  @override
  Widget backdrop({bool quiet = false}) => const ColoredBox(color: ink);

  @override
  Widget foreground() => const IgnorePointer(
    child: RepaintBoundary(child: CustomPaint(painter: _Scanlines())),
  );

  @override
  Widget logo({double height = 80}) =>
      PixelWord('HELMA', color: butter, shadow: grape, cell: height / 8);

  @override
  Widget home(List<(HomeTileKind, String)> tiles, int selected) => Stack(
    children: [
      Positioned(
        top: 14,
        left: 0,
        right: 0,
        child: Center(child: logo(height: 48)),
      ),
      Positioned(
        top: 96,
        left: 0,
        right: 0,
        child: Column(
          children: [
            for (var row = 0; row * 2 < tiles.length; row++) ...[
              if (row > 0) const SizedBox(height: 34),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (i, (kind, label))
                      in tiles.indexed.skip(row * 2).take(2)) ...[
                    if (i.isOdd) const SizedBox(width: 34),
                    _HomeTile(
                      kind: kind,
                      label: label,
                      selected: i == selected,
                      all: [for (final (_, l) in tiles) l.toUpperCase()],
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
    step: 205,
    farStep: 105,
    small: 0.64,
    farScale: 0.85,
    dimNear: 0.5,
  );

  @override
  Widget flowCover(ShelfEntry entry, double focus, double darken) {
    final cover = PixelBox(
      color: butter.withValues(alpha: focus),
      edge: 8,
      fill: false,
      child: Cover(
        coverUrl: entry.coverUrl,
        color: entry.color,
        kind: entry.kind,
        source: entry.source,
        size: flow.size,
        dim: darken,
      ),
    );
    if (entry is! SeriesEntry) return cover;
    // A pile: two more covers peeking out up and to the right.
    final off = 10 + 8 * focus;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 2 * off,
          top: -2 * off,
          child: _block(Color.lerp(const Color(0xff2e2150), ink, darken)!),
        ),
        Positioned(
          left: off,
          top: -off,
          child: _block(Color.lerp(const Color(0xff3b2b63), ink, darken)!),
        ),
        cover,
      ],
    );
  }

  Widget _block(Color c) => Container(width: 240, height: 240, color: c);

  @override
  Widget shelf(ShelfView v) => Stack(
    children: [
      Positioned(top: 30, left: 0, right: 0, height: 260, child: v.carousel),
      // Over the flow: a series' pile reaches up to a long heading
      // ("GESCHICHTEN", a series' name).
      Positioned(
        top: 8,
        left: 32,
        right: 32,
        child: Row(
          children: [
            PixelArt(
              v.kind == ItemKind.audiobook ? Bitmaps.book : Bitmaps.note,
              color: lilac,
              cell: 1,
            ),
            const SizedBox(width: 10),
            Flexible(child: oneLine(v.heading, _label)),
          ],
        ),
      ),
      Positioned(
        top: 300,
        left: 24,
        right: 24,
        child: ScrollingText(
          v.title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: _jersey,
            fontSize: 44,
            height: 1,
            color: mist,
          ),
        ),
      ),
      Positioned(
        top: 350,
        left: 24,
        right: 24,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (v.loaded) ...[
              PixelArt(
                v.playing ? Bitmaps.play : Bitmaps.pause,
                color: bubblegum,
                cell: 2.5,
              ),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: ScrollingText(
                v.subtitle,
                style: const TextStyle(
                  fontFamily: _jersey,
                  fontSize: 26,
                  color: butter,
                ),
              ),
            ),
          ],
        ),
      ),
      Positioned(
        bottom: 24,
        left: 0,
        right: 0,
        child: PageDots(
          count: v.count,
          selected: v.selected,
          dot: (on) => Container(
            width: on ? 26 : 10,
            height: 10,
            color: on ? bubblegum : grape,
          ),
          overflowStyle: body.copyWith(fontSize: 24),
        ),
      ),
    ],
  );

  @override
  Widget nowPlaying(NowPlayingView v) {
    // A cover's page has no progress below: centre it instead.
    final dy = v.preview ? 50.0 : 0.0;
    return Stack(
      children: [
        Positioned(
          top: 10 + dy,
          left: 32,
          // Blinks while playing; steady otherwise.
          child: Pulse(
            every: const Duration(milliseconds: 600),
            running: v.playing,
            builder: (_, f) => Visibility.maintain(
              visible: !v.playing || f.isEven,
              child: Text(
                v.playing ? '♪ ${v.header}' : v.header,
                style: _label.copyWith(color: butter),
              ),
            ),
          ),
        ),
        Positioned(
          top: 58 + dy,
          left: 40,
          child: PixelBox(
            color: butter,
            edge: 6,
            fill: false,
            child: Cover.item(v.item, size: 210),
          ),
        ),
        if (v.hint case final hint?)
          Positioned(
            top: 6 + dy,
            right: 32,
            child: ButtonHint(button: hint.button, label: hint.label),
          ),
        Positioned(
          top: 52 + dy,
          left: 286,
          right: 32,
          bottom: v.preview ? 16 : 86,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: CutText(
                  v.item.title,
                  maxLines: 2,
                  style: const TextStyle(
                    fontFamily: _jersey,
                    fontSize: 42,
                    height: 0.95,
                    color: mist,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: CutText(
                  v.line,
                  maxLines: 2,
                  style: const TextStyle(
                    fontFamily: _jersey,
                    fontSize: 32,
                    height: 1,
                    color: bubblegum,
                  ),
                ),
              ),
              if (v.detail != null)
                Text(
                  v.detail!,
                  style: const TextStyle(
                    fontFamily: _jersey,
                    fontSize: 26,
                    color: lilac,
                  ),
                ),
              const SizedBox(height: 22),
              if (v.loading)
                // As tall as the play/pause it stands in for.
                const SizedBox(
                  height: 72,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: LoadingDots(color: butter, size: 18, square: true),
                  ),
                )
              else
                PixelArt(
                  v.playing ? Bitmaps.pause : Bitmaps.play,
                  color: butter,
                  cell: 9,
                ),
            ],
          ),
        ),
        if (v.progress case final progress?)
          Positioned(
            left: 40,
            right: 40,
            bottom: 12,
            child: ValueListenableBuilder(
              valueListenable: progress,
              builder: (_, p, _) => Column(
                children: [
                  _Blocks(fraction: p.fraction),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(formatDuration(p.position), style: _time),
                      Text(formatDuration(p.length), style: _time),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static const _time = TextStyle(
    fontFamily: _jersey,
    fontSize: 26,
    height: 1,
    color: mist,
  );

  @override
  Widget listRow({
    required IconData icon,
    Language? flag,
    required String label,
    required bool selected,
    required RowValue value,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
    child: PixelBox(
      color: selected ? bubblegum : const Color(0xff3a2a68),
      edge: 4,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 1),
        child: Row(
          children: [
            if (flag != null)
              languageFlag(flag)
            else
              Icon(icon, size: 28, color: selected ? ink : lilac),
            const SizedBox(width: 16),
            Expanded(
              child: ScrollingText(
                label,
                active: selected,
                style: title.copyWith(
                  fontSize: 28,
                  height: 1.25,
                  color: selected ? ink : mist,
                ),
              ),
            ),
            rowValue(
              value,
              selected ? ink : lilac,
              title.copyWith(fontSize: 26),
            ),
          ],
        ),
      ),
    ),
  );

  /// Blocky, with a dark frame like the pixel art. The Union Jack's
  /// diagonals need finer blocks to read.
  @override
  Widget languageFlag(Language language) => Flag(
    language,
    pixel: language == Language.english ? 1 : 2,
    radius: 0,
    border: const BorderSide(color: ink, width: 2),
  );

  @override
  Widget buttonBadge(String button) => Container(
    color: butter,
    padding: const EdgeInsets.fromLTRB(7, 3, 7, 3),
    child: Text(button, style: _label.copyWith(color: ink)),
  );

  /// In blocks, with a dark frame like the pixel art.
  @override
  Widget sourceMark(double size) => PixelSpotifyMark(size: size, edge: ink);

  /// In blocks, like the rest of the pixel art.
  @override
  Widget bluetoothMark(Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      PixelArt(Bitmaps.bluetooth, color: color, cell: 2),
      const SizedBox(width: 4),
      PixelArt(Bitmaps.headphones, color: color, cell: 2),
    ],
  );

  @override
  Widget coverPlaceholder(Color color, ItemKind kind, double size) =>
      ColoredBox(
        color: color,
        child: Center(
          child: PixelArt(
            kind == ItemKind.audiobook ? Bitmaps.book : Bitmaps.note,
            color: HelmaStyle.onCover(color, light: butter, dark: ink),
            cell: (size / 40).floorToDouble(),
          ),
        ),
      );
}

class _HomeTile extends StatelessWidget {
  const _HomeTile({
    required this.kind,
    required this.label,
    required this.selected,
    required this.all,
  });
  final HomeTileKind kind;
  final String label;
  final bool selected;

  /// Every tile's label, so all get the same type.
  final List<String> all;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? PocketStyle.ink : PocketStyle.mist;
    final tile = PixelBox(
      color: selected ? PocketStyle.bubblegum : PocketStyle.grape,
      child: SizedBox(
        width: 190,
        height: 148,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PixelArt(
              switch (kind) {
                HomeTileKind.stories => Bitmaps.book,
                HomeTileKind.music => Bitmaps.note,
                HomeTileKind.learn => Bitmaps.learn,
                HomeTileKind.settings => Bitmaps.gear,
              },
              color: fg,
              cell: 3,
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              // Sizes the pixel font stays crisp at, then the narrower
              // pixel font ("EINSTELLUNGEN").
              child: FitText(
                // Capitals in either font.
                label.toUpperCase(),
                together: all,
                styles: [
                  PocketStyle._label.copyWith(fontSize: 20, color: fg),
                  PocketStyle._label.copyWith(fontSize: 16, color: fg),
                  TextStyle(
                    fontFamily: PocketStyle._jersey,
                    fontSize: 30,
                    height: 0.8,
                    color: fg,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (!selected) return tile;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Hard shadow, down and to the right.
        const Positioned(
          left: 10,
          top: 10,
          right: -16,
          bottom: -16,
          child: ColoredBox(color: Color(0xff0f0a1c)),
        ),
        tile,
        Positioned(
          top: -30,
          left: 0,
          right: 0,
          child: Pulse(
            every: const Duration(milliseconds: 500),
            builder: (_, f) => Transform.translate(
              offset: Offset(0, f.isOdd ? 6 : 0),
              child: const Center(
                child: PixelArt(
                  Bitmaps.down,
                  color: PocketStyle.butter,
                  cell: 5,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Progress as 24 blocks; the newest one butter.
class _Blocks extends StatelessWidget {
  const _Blocks({required this.fraction});
  final double fraction;

  static const _n = 24;

  @override
  Widget build(BuildContext context) {
    // The first block shows as soon as playback starts.
    final on = (fraction.clamp(0, 1) * _n).ceil();
    return SizedBox(
      height: 22,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _n; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: ColoredBox(
                color: i < on - 1
                    ? PocketStyle.bubblegum
                    : i == on - 1
                    ? PocketStyle.butter
                    : PocketStyle.groove,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Faint horizontal lines every 3 px, like an old LCD.
class _Scanlines extends CustomPainter {
  const _Scanlines();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0x24000000);
    for (var y = 0.0; y < size.height; y += 3) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), p);
    }
  }

  @override
  bool shouldRepaint(_Scanlines old) => false;
}
