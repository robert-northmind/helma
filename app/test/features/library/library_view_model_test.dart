import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/backend_providers.dart';
import 'package:gpi_player/core/backend/fake_backend.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/features/library/presentation/library_view_model.dart';

const Shelf _stories = (kind: ItemKind.audiobook, series: null);
const Shelf _music = (kind: ItemKind.album, series: null);
const Shelf _conni = (kind: ItemKind.audiobook, series: 'Conni');

void main() {
  late FakeBackend backend;
  late ProviderContainer container;

  setUp(() {
    backend = FakeBackend(latency: Duration.zero);
    container = ProviderContainer(
      overrides: [playerBackendProvider.overrideWithValue(backend)],
    );
    addTearDown(container.dispose);
  });

  Future<ProviderSubscription<LibraryUiState>> open(Shelf shelf) async {
    final sub = container.listen(libraryViewModelProvider(shelf), (_, _) {});
    await container.read(libraryProvider.future);
    return sub;
  }

  /// The library reloads when the loaded item changes.
  Future<void> reloaded() async {
    await pumpEventQueue();
    await container.read(libraryProvider.future);
  }

  List<String> titles(ProviderSubscription<LibraryUiState> sub) => [
    for (final e in sub.read().entries) e.title,
  ];

  test('each shelf has its kind: series and single covers', () async {
    final stories = await open(_stories);
    expect(titles(stories), [
      'Conni', // an episode was played before
      'A Trip to the Moon',
      'Peppa Pig',
      'The Brave Little Fox',
    ]);
    expect(stories.read().selected, 0);

    final music = await open(_music);
    expect(titles(music), [
      'Lullabies', // played before
      'Animal Sounds',
      'Dance Party',
      'Morning Songs',
      'Summer Hits', // Spotify's, among the others
      'The Jelly Beans',
    ]);
    expect(music.read().entries[4].source, ItemSource.spotify);
    expect(music.read().entries[5].source, ItemSource.local, reason: 'a pile');
  });

  test('selection wraps and the loaded cover is marked', () async {
    final sub = await open(_music);
    final vm = container.read(libraryViewModelProvider(_music).notifier);

    vm.moveSelection(-1);
    expect(sub.read().selected, sub.read().entries.length - 1);
    vm.moveSelection(2);
    expect(sub.read().selected, 1);
    expect(sub.read().selectedEntry?.title, 'Animal Sounds');
    expect(sub.read().selectedIsLoaded, isFalse);

    await backend.play('animals');
    await pumpEventQueue();
    expect(sub.read().selectedIsLoaded, isTrue);
    expect(sub.read().player.playing, isTrue);
  });

  test(
    'what plays moves to the front; the selection stays on its cover',
    () async {
      final sub = await open(_stories);
      final vm = container.read(libraryViewModelProvider(_stories).notifier);
      vm.moveSelection(1);
      expect(sub.read().selectedEntry?.title, 'A Trip to the Moon');

      await backend.play('fox');
      await reloaded();
      expect(titles(sub), [
        'The Brave Little Fox',
        'Conni',
        'A Trip to the Moon',
        'Peppa Pig',
      ]);
      expect(sub.read().selectedEntry?.title, 'A Trip to the Moon');
      expect(sub.read().selected, 2);

      // An episode: its series moves, and is marked as holding what plays.
      await backend.play('peppa-2');
      await reloaded();
      expect(titles(sub).take(2), ['Peppa Pig', 'The Brave Little Fox']);
      vm.moveSelection(1); // from the last cover round to the first
      expect(sub.read().selectedEntry?.title, 'Peppa Pig');
      expect(sub.read().selectedIsLoaded, isTrue);
      backend.togglePause(); // no timer left running
      await pumpEventQueue();
    },
  );

  test('a series: episodes in order, opening on the latest played', () async {
    final sub = await open(_conni);
    expect(titles(sub), [
      'Folge 1: Conni auf dem Bauernhof',
      'Folge 2: Conni lernt reiten',
      'Folge 3: Conni geht zelten',
      'Folge 10: Conni backt Pizza',
    ]);
    expect(sub.read().selected, 1, reason: 'Folge 2 was played before');

    // A series nothing was played in opens on its first episode.
    const Shelf peppa = (kind: ItemKind.audiobook, series: 'Peppa Pig');
    final other = await open(peppa);
    expect(other.read().selected, 0);
    expect(titles(other), [
      "Daddy Pig's Birthday",
      'Muddy Puddles',
      'The Tree House',
      'Windy Castle',
    ]);
    expect(
      [for (final e in other.read().entries) e.source],
      [...List.filled(3, ItemSource.local), ItemSource.spotify],
      reason: "Spotify's sits in the series with the others",
    );
  });

  test('the top shelf keeps its selection; a series opens afresh', () async {
    var top = await open(_stories);
    container
        .read(libraryViewModelProvider(_stories).notifier)
        .moveSelection(1);
    var series = await open(_conni);
    container.read(libraryViewModelProvider(_conni).notifier).moveSelection(2);
    expect(top.read().selected, 1);
    expect(series.read().selected, 3);

    // Both screens closed.
    top.close();
    series.close();
    await pumpEventQueue();

    top = await open(_stories);
    series = await open(_conni);
    expect(top.read().selected, 1);
    expect(series.read().selected, 1, reason: 'back on the latest played');
  });

  test('an unknown series is an empty shelf', () async {
    final sub = await open((kind: ItemKind.album, series: 'Conni'));
    expect(sub.read().entries, isEmpty);
    expect(sub.read().selectedEntry, isNull);
    container
        .read(
          libraryViewModelProvider((kind: ItemKind.album, series: 'Conni'))
              .notifier,
        )
        .moveSelection(1);
  });
}
