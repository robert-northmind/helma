import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../backend/models.dart';
import '../l10n/language.dart';
import '../widgets/flag.dart';
import '../widgets/spotify_mark.dart';
import '../../features/library/domain/shelf.dart';
import 'look.dart';

/// What a home tile opens; each look draws its own icon for it.
enum HomeTileKind { stories, music, learn, settings }

/// How a [Look] draws: colours, type and the pieces each screen hands it.
/// Screens own state, wording and navigation and pass plain data
/// ([ShelfView], [NowPlayingView], [RowValue]); the style owns layout and
/// drawing in the 640×452 below the status bar. Read with [HelmaStyle.of].
abstract class HelmaStyle extends ThemeExtension<HelmaStyle> {
  const HelmaStyle();

  static HelmaStyle of(BuildContext context) =>
      Theme.of(context).extension<HelmaStyle>()!;

  Look get look;

  // Colours.
  Color get background;
  Color get text;
  Color get dim;
  Color get accent;
  Brightness get brightness;

  // Type.
  TextStyle get screenTitle;
  TextStyle get title;
  TextStyle get body;
  TextStyle get statusText;

  /// The weight of words that stand out in running text. A look whose
  /// font has a single weight says normal: a bold made up from it fills
  /// the letters in.
  FontWeight get strong => FontWeight.w700;

  /// Large figures to read off or type in (the PIN, the upload code); the
  /// screen sets the size.
  TextStyle get figures => title.copyWith(
    fontWeight: FontWeight.w800,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  Color get statusBackground;

  /// Behind a screen's content: fills the whole 640×452. [quiet] for
  /// screens full of text (Settings), where scenery would get in the way.
  Widget backdrop({bool quiet = false});

  /// Over a screen's content (scanlines), or null. Left out on quiet
  /// screens.
  Widget? foreground() => null;

  /// The Helma wordmark, about [height] tall.
  Widget logo({double height = 80});

  /// The home screen: four tiles, two to a row, [selected] highlighted.
  Widget home(List<(HomeTileKind, String)> tiles, int selected);

  /// How the cover flow places its neighbours.
  FlowLook get flow;

  /// A cover in the flow at full size ([FlowLook.size]); [focus] is 1 in the
  /// middle, 0 one step away. [darken] (0–1) blends it into the background.
  Widget flowCover(ShelfEntry entry, double focus, double darken);

  /// A shelf: header, the cover flow, title, subtitle and where it is.
  Widget shelf(ShelfView view);

  /// Now playing, or a cover's page.
  Widget nowPlaying(NowPlayingView view);

  /// A row of a list (Settings) with its [value] on the right. With
  /// [flag], that language's flag stands in for the [icon].
  Widget listRow({
    required IconData icon,
    Language? flag,
    required String label,
    required bool selected,
    required RowValue value,
  });

  /// [value] drawn in [color] with [textStyle], for [listRow]s.
  @protected
  Widget rowValue(RowValue value, Color color, TextStyle textStyle) =>
      switch (value) {
        RowOpens() => Icon(Icons.chevron_right_rounded, size: 32, color: color),
        RowLater() => Builder(
          builder: (context) =>
              Text(context.l10n.later, style: textStyle.copyWith(color: color)),
        ),
        // Kept to about half a row, so a long one can't push out its label.
        RowDetail(:final text, :final warn) => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (warn) ...[
                Icon(Icons.warning_rounded, size: 24, color: accent),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: textStyle.copyWith(color: warn ? accent : color),
                ),
              ),
            ],
          ),
        ),
        RowChoice(:final label, :final flag) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.chevron_left_rounded, size: 28, color: color),
            if (flag != null) ...[languageFlag(flag), const SizedBox(width: 8)],
            Text(label, style: textStyle.copyWith(color: color)),
            Icon(Icons.chevron_right_rounded, size: 28, color: color),
          ],
        ),
      };

  /// [language]'s flag, about text high, for its row in Settings.
  Widget languageFlag(Language language) => Flag(language);

  /// A pad button in the look's style, e.g. Ⓨ.
  Widget buttonBadge(String button);

  /// Cover corners, as a fraction of the size.
  double get coverRadius => 0.08;

  /// Spotify's mark, [size] wide, on the cover of an item that plays from
  /// Spotify.
  Widget sourceMark(double size) => SpotifyMark(size: size, ring: background);

  /// In the status bar while the sound plays on a Bluetooth device: the
  /// Bluetooth rune and headphones, in [color], about 20 high.
  Widget bluetoothMark(Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.bluetooth_rounded, size: 18, color: color),
      Icon(Icons.headphones_rounded, size: 18, color: color),
    ],
  );

  /// Placeholder of a cover without a picture.
  Widget coverPlaceholder(Color color, ItemKind kind, double size);

  /// [light] on dark covers, [dark] on light ones, so a placeholder's icon
  /// stays visible.
  @protected
  static Color onCover(
    Color cover, {
    required Color light,
    required Color dark,
  }) => cover.computeLuminance() > 0.3 ? dark : light;

  ThemeData materialTheme() => ThemeData(
    brightness: brightness,
    scaffoldBackgroundColor: background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      primary: accent,
      onSurface: text,
    ),
    // Text outside the looks' own styles (e.g. a dialog) still fits.
    textTheme: TextTheme(bodyMedium: body),
    // No ink ripples: the D-pad drives everything.
    splashFactory: NoSplash.splashFactory,
    extensions: [this],
  );

  @override
  HelmaStyle copyWith() => this;

  @override
  HelmaStyle lerp(HelmaStyle? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// Where cover-flow neighbours go, by distance d from the middle (signed,
/// in covers).
class FlowLook {
  const FlowLook({
    this.size = 240,
    this.step = 210,
    this.farStep = 100,
    this.small = 0.65,
    this.farScale = 0.86,
    this.turn = 0,
    this.dimNear = 0.4,
    this.tilt,
    this.drop,
  });

  /// Middle cover's side.
  final double size;

  /// Offset of the first neighbour, and of each one after it.
  final double step, farStep;

  /// Scale of the first neighbour, and the extra factor further out.
  final double small, farScale;

  /// Turn towards the middle (radians) one step out.
  final double turn;

  /// Darkening one step out.
  final double dimNear;

  /// Rotation in the picture plane (radians) at d = -2..2, or null.
  final List<double>? tilt;

  /// Downward offset at d = -2..2, or null.
  final List<double>? drop;

  /// [table] (for d = -2..2) at [d], straight lines in between.
  static double at(List<double>? table, double d) {
    if (table == null) return 0;
    final x = d.clamp(-2.0, 2.0) + 2;
    final i = x.floor().clamp(0, 3);
    return table[i] + (table[i + 1] - table[i]) * (x - i);
  }
}

/// What a shelf shows, for [HelmaStyle.shelf].
class ShelfView {
  const ShelfView({
    required this.kind,
    required this.heading,
    required this.carousel,
    required this.title,
    required this.subtitle,
    required this.loaded,
    required this.playing,
    required this.count,
    required this.selected,
  });

  final ItemKind kind;

  /// "Stories", "Music", or a series' name.
  final String heading;

  /// The cover flow, sized by the look's [FlowLook].
  final Widget carousel;
  final String title;
  final String subtitle;

  /// The selected cover is the one in the player, and whether it plays.
  final bool loaded, playing;
  final int count, selected;
}

/// What now playing (or a cover's page) shows, for [HelmaStyle.nowPlaying].
class NowPlayingView {
  const NowPlayingView({
    required this.item,
    required this.header,
    required this.line,
    required this.detail,
    required this.playing,
    required this.progress,
    this.loading = false,
    this.hint,
  });

  final LibraryItem item;

  /// "Now playing", or on a cover's page "Continue" / "Ready".
  final String header;

  /// The track, or where it would start.
  final String line;

  /// "2 of 12", or null.
  final String? detail;

  /// Plays now (false on a cover's page).
  final bool playing;

  /// Asked to play and not heard yet (Spotify is loading it): the look
  /// shows [LoadingDots] where its play/pause is. Never with [playing].
  final bool loading;

  /// Something only this page offers, e.g. Ⓨ Save; null: nothing.
  final PadHint? hint;

  /// Where playback is, updated every second while playing; null on a
  /// cover's page. Listen only where it is drawn.
  final ValueListenable<Progress>? progress;

  /// A cover's page: shows where it would start; nothing plays yet.
  bool get preview => progress == null;
}

/// A pad button and what it does on a screen, e.g. Y: Save. Looks draw it
/// as a `ButtonHint`.
class PadHint {
  const PadHint(this.button, this.label);
  final String button, label;
}

/// Position in the current track.
class Progress {
  const Progress(this.position, this.length);
  final Duration position, length;

  /// 0–1.
  double get fraction => length.inMilliseconds <= 0
      ? 0
      : (position.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0);

  @override
  bool operator ==(Object other) =>
      other is Progress &&
      other.position.inSeconds == position.inSeconds &&
      other.length == length;

  @override
  int get hashCode => Object.hash(position.inSeconds, length);
}

/// What a list row shows on its right, for [HelmaStyle.listRow].
sealed class RowValue {
  const RowValue();
}

/// A opens another screen.
class RowOpens extends RowValue {
  const RowOpens();
}

/// Not there yet.
class RowLater extends RowValue {
  const RowLater();
}

/// A short fact, e.g. a song's length. [warn]: something a parent should
/// see to (too hot, low on space), drawn in the look's accent with a
/// warning sign; for rows that aren't selected.
class RowDetail extends RowValue {
  const RowDetail(this.text, {this.warn = false});
  final String text;
  final bool warn;
}

/// One of several, switched with left/right: ‹ [label] ›, after [flag]'s
/// flag if given.
class RowChoice extends RowValue {
  const RowChoice(this.label, {this.flag});
  final String label;
  final Language? flag;
}

/// m:ss, e.g. 4:07.
String formatDuration(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
