import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:gpi_player/l10n/app_localizations.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/router/app_router.dart';
import 'package:gpi_player/features/library/domain/shelf.dart';

LibraryItem _story(String id, String title, {String? series, int? played}) =>
    LibraryItem(
      id: id,
      title: title,
      kind: ItemKind.audiobook,
      trackCount: 3,
      series: series,
      lastPlayed: played == null ? null : DateTime(2026, 1, played),
      coverUrl: 'http://gpi/covers/$id.jpg',
    );

LibraryItem _album(String id, String title, {String? series, int? played}) =>
    LibraryItem(
      id: id,
      title: title,
      kind: ItemKind.album,
      trackCount: 1,
      series: series,
      lastPlayed: played == null ? null : DateTime(2026, 1, played),
    );

final en = lookupAppLocalizations(const Locale('en'));
final sv = lookupAppLocalizations(const Locale('sv'));
final de = lookupAppLocalizations(const Locale('de'));

void main() {
  test('titles sort as a child counts', () {
    final titles = [
      'Folge 10',
      'folge 2',
      'Folge 1',
      'Folge 02 extra',
      'Abc',
      'Folge',
      '7 Zwerge',
      '12 Monate',
    ]..sort(naturalCompare);
    expect(titles, [
      '7 Zwerge',
      '12 Monate',
      'Abc',
      'Folge',
      'Folge 1',
      'folge 2',
      'Folge 02 extra',
      'Folge 10',
    ]);
    expect(naturalCompare('Conni', 'Conni'), 0);
    expect(naturalCompare('conni', 'Conni'), isNot(0), reason: 'a fixed order');
    expect((['Zebra', 'Äpfel', 'Apfelbaum', 'Öl']..sort(naturalCompare)), [
      'Äpfel',
      'Apfelbaum',
      'Öl',
      'Zebra',
    ], reason: 'Ä sorts as A, not after Z');
  });

  final library = Library(
    items: [
      _story('c10', 'Conni 10', series: 'Conni'),
      _story('c2', 'Conni 2', series: 'Conni', played: 5),
      _story('c1', 'Conni 1', series: 'Conni', played: 3),
      _story('zebra', 'Zebra', played: 9),
      _story('apple', 'apple'),
      _story('bear', 'Bear'),
      _story('p1', 'Muddy Puddles', series: 'Peppa Pig'),
      _album('songs', 'Songs', played: 20),
      _album('b1', 'Blue', series: 'Conni'),
    ],
    series: const [
      Series(
        name: 'Conni',
        kind: ItemKind.audiobook,
        coverUrl: 'http://gpi/covers/series/conni.jpg',
      ),
      Series(name: 'Conni', kind: ItemKind.album),
    ],
  );

  test('a shelf groups series; latest played first, the rest by title', () {
    final stories = shelfOf(library, ItemKind.audiobook);
    expect(stories.map((e) => e.title), [
      'Zebra', // played on the 9th
      'Conni', // its latest episode on the 5th
      'apple', // never played: by title
      'Bear',
      'Peppa Pig',
    ]);

    final conni = stories[1] as SeriesEntry;
    expect(conni.episodes.map((e) => e.title), [
      'Conni 1',
      'Conni 2',
      'Conni 10',
    ]);
    expect(conni.coverUrl, 'http://gpi/covers/series/conni.jpg');
    expect(episodesLabel(conni, en), '3 stories');

    // A series the service said nothing about: its first episode's cover.
    final peppa = stories[4] as SeriesEntry;
    expect(peppa.coverUrl, 'http://gpi/covers/p1.jpg');
    expect(episodesLabel(peppa, en), '1 story');
    expect(episodesLabel(conni, sv), '3 sagor');
    expect(episodesLabel(peppa, sv), '1 saga');
    expect(episodesLabel(conni, de), '3 Geschichten');
    expect(episodesLabel(peppa, de), '1 Geschichte');
  });

  test('series are per kind', () {
    final music = shelfOf(library, ItemKind.album);
    expect(music.map((e) => e.title), ['Songs', 'Conni']);
    final conni = music[1] as SeriesEntry;
    expect(conni.episodes.single.id, 'b1');
    expect(conni.coverUrl, isNull, reason: 'the service knows it has none');
    expect(episodesLabel(conni, en), '1 album');
    expect(tracksOf(conni.episodes.single, en), '1 song');
    expect(tracksOf(library.items.first, en), '3 chapters');
    expect(episodesLabel(conni, sv), '1 album');
    expect(episodesLabel(conni, de), '1 Album');
    expect(tracksOf(conni.episodes.single, sv), '1 låt');
    expect(tracksOf(library.items.first, de), '3 Kapitel');
  });

  test('what is in the player is the most recent', () {
    final stories = shelfOf(library, ItemKind.audiobook, loadedId: 'p1');
    expect(stories.map((e) => e.title).take(3), [
      'Peppa Pig',
      'Zebra',
      'Conni',
    ]);
  });

  test('a series opens on its latest episode, else the first', () {
    final conni = episodesOf(library, ItemKind.audiobook, 'Conni');
    expect(latestOf(conni)?.id, 'c2');
    expect(latestOf(conni, loadedId: 'c10')?.id, 'c10');
    final peppa = episodesOf(library, ItemKind.audiobook, 'Peppa Pig');
    expect(latestOf(peppa)?.id, 'p1');
    expect(latestOf(const []), isNull);
  });

  test('Home goes to the shelf of what is loaded, else stories', () {
    expect(Routes.homeButton(null), Routes.stories);
    expect(Routes.homeButton(_story('fox', 'Fox')), Routes.stories);
    expect(Routes.homeButton(_album('songs', 'Songs')), Routes.music);
  });

  test('paths keep odd names apart', () {
    expect(
      Routes.series(ItemKind.album, 'AC/DC & Friends'),
      '/home/music/series/AC%2FDC%20%26%20Friends',
    );
    final item = _story('c1', 'Conni 1', series: 'Conni');
    expect(Routes.item(item), '/home/stories/item/c1');
    expect(
      Routes.item(item, inSeries: true),
      '/home/stories/series/Conni/item/c1',
    );
  });
}
