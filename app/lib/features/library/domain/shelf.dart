import 'package:equatable/equatable.dart';

import '../../../core/backend/models.dart';
import '../../../l10n/app_localizations.dart';

/// One cover on a shelf: an item, or a series that opens to its episodes.
sealed class ShelfEntry extends Equatable {
  const ShelfEntry();

  /// Stable while the library reorders; the selection is kept by it.
  String get key;
  String get title;
  ItemKind get kind;
  String? get coverUrl;
  int get color;

  /// An item's own; a series' pile carries no mark.
  ItemSource get source => ItemSource.local;
}

class ItemEntry extends ShelfEntry {
  const ItemEntry(this.item);

  final LibraryItem item;

  @override
  String get key => 'item:${item.id}';
  @override
  String get title => item.title;
  @override
  ItemKind get kind => item.kind;
  @override
  String? get coverUrl => item.coverUrl;
  @override
  int get color => item.color;
  @override
  ItemSource get source => item.source;

  @override
  List<Object?> get props => [item];
}

class SeriesEntry extends ShelfEntry {
  const SeriesEntry({
    required this.name,
    required this.kind,
    required this.episodes,
    this.coverUrl,
    this.color = 0xff4a6fa5,
  });

  final String name;
  @override
  final ItemKind kind;

  /// In episode order; never empty.
  final List<LibraryItem> episodes;
  @override
  final String? coverUrl;
  @override
  final int color;

  @override
  String get key => 'series:$name';
  @override
  String get title => name;

  @override
  List<Object?> get props => [name, kind, episodes, coverUrl, color];
}

/// Order of titles as a child counts: "Folge 2" before "Folge 10", upper
/// and lower case alike, and "Ä" as "A".
int naturalCompare(String a, String b) {
  final x = _fold(a), y = _fold(b);
  var i = 0, j = 0;
  while (i < x.length && j < y.length) {
    if (_isDigit(x, i) && _isDigit(y, j)) {
      final si = i, sj = j;
      while (i < x.length && _isDigit(x, i)) {
        i++;
      }
      while (j < y.length && _isDigit(y, j)) {
        j++;
      }
      // Without leading zeros the longer number is the bigger one.
      final n = x.substring(si, i).replaceFirst(RegExp(r'^0+(?=\d)'), '');
      final m = y.substring(sj, j).replaceFirst(RegExp(r'^0+(?=\d)'), '');
      final c = n.length != m.length
          ? n.length.compareTo(m.length)
          : n.compareTo(m);
      if (c != 0) return c;
    } else {
      final c = x.codeUnitAt(i).compareTo(y.codeUnitAt(j));
      if (c != 0) return c;
      i++;
      j++;
    }
  }
  final rest = (x.length - i).compareTo(y.length - j);
  return rest != 0 ? rest : a.compareTo(b);
}

/// Lower case without accents, for sorting ("Äpfel" next to "Apfel").
String _fold(String s) {
  final out = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    out.write(_plain[c] ?? c);
  }
  return out.toString();
}

const _plain = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', //
  'ç': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', //
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', //
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', //
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ÿ': 'y', 'ß': 'ss',
};

bool _isDigit(String s, int i) {
  final c = s.codeUnitAt(i);
  return c >= 0x30 && c <= 0x39;
}

/// The episodes of [series] in episode order: by title, naturally.
List<LibraryItem> episodesOf(Library library, ItemKind kind, String series) => [
  for (final i in library.items)
    if (i.kind == kind && i.series == series) i,
]..sort((a, b) => _or(naturalCompare(a.title, b.title), a.id.compareTo(b.id)));

/// The top of a kind's shelf: its series and the items without one, most
/// recently played first (a series counts as its latest episode), then the
/// never played by title. The item loaded in the player ([loadedId]) is the
/// most recent of all, whatever the service has saved so far.
List<ShelfEntry> shelfOf(Library library, ItemKind kind, {String? loadedId}) {
  final own = {
    for (final s in library.series)
      if (s.kind == kind) s.name: s,
  };
  final names = <String>{};
  final entries = <ShelfEntry>[];
  for (final item in library.items) {
    if (item.kind != kind) continue;
    final name = item.series;
    if (name == null) {
      entries.add(ItemEntry(item));
    } else if (names.add(name)) {
      final episodes = episodesOf(library, kind, name);
      final known = own[name];
      entries.add(
        SeriesEntry(
          name: name,
          kind: kind,
          episodes: episodes,
          // The service names the series' own cover, or its first
          // episode's; without its answer, the first episode's it is.
          coverUrl: known != null ? known.coverUrl : episodes.first.coverUrl,
          color: known?.color ?? episodes.first.color,
        ),
      );
    }
  }
  DateTime? played(ShelfEntry e) => switch (e) {
    ItemEntry(:final item) => _played(item, loadedId),
    SeriesEntry(:final episodes) =>
      episodes
          .map((i) => _played(i, loadedId))
          .nonNulls
          .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a),
  };
  final when = {for (final e in entries) e.key: played(e)};
  return entries..sort((a, b) {
    final pa = when[a.key], pb = when[b.key];
    if (pa != null && pb != null && pa != pb) return pb.compareTo(pa);
    if ((pa == null) != (pb == null)) return pa == null ? 1 : -1;
    return _or(naturalCompare(a.title, b.title), a.key.compareTo(b.key));
  });
}

/// The episode a series opens on: the most recently played, else the first.
LibraryItem? latestOf(List<LibraryItem> episodes, {String? loadedId}) {
  LibraryItem? best;
  DateTime? at;
  for (final e in episodes) {
    final t = _played(e, loadedId);
    if (t != null && (at == null || t.isAfter(at))) {
      best = e;
      at = t;
    }
  }
  return best ?? episodes.firstOrNull;
}

/// Later than any saved time: what is in the player played last.
final _now = DateTime.utc(9999);

DateTime? _played(LibraryItem item, String? loadedId) =>
    item.id == loadedId ? _now : item.lastPlayed;

int _or(int a, int b) => a != 0 ? a : b;

/// What an item holds: songs, or a story's chapters ("3 songs").
String tracksOf(LibraryItem item, AppLocalizations l10n) => switch (item.kind) {
  ItemKind.album => l10n.songCount(item.trackCount),
  ItemKind.audiobook => l10n.chapterCount(item.trackCount),
};

/// What a series holds: albums, or stories ("4 stories").
String episodesLabel(SeriesEntry series, AppLocalizations l10n) =>
    switch (series.kind) {
      ItemKind.album => l10n.albumCount(series.episodes.length),
      ItemKind.audiobook => l10n.storyCount(series.episodes.length),
    };
