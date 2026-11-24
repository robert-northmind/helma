import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/backend/service_backend.dart';
import 'package:gpi_player/features/library/domain/shelf.dart';

/// Talks to a running service, e.g. `service/tests/dev_server.py`:
///   GPI_SERVICE_URL=http://127.0.0.1:8765 flutter test test/core/backend/service_backend_test.dart
void main() {
  final url = Platform.environment['GPI_SERVICE_URL'];

  test('library, play, skip and pause over the service API', () async {
    final backend = ServiceBackend(base: Uri.parse(url!));
    addTearDown(backend.dispose);

    Future<void> until(bool Function() check) async {
      final done = Completer<void>();
      void listener() {
        if (check() && !done.isCompleted) done.complete();
      }

      backend.state.addListener(listener);
      listener();
      await done.future.timeout(const Duration(seconds: 3));
      backend.state.removeListener(listener);
    }

    final library = await backend.library();
    final items = library.items;
    expect(items.map((i) => i.id), containsAll(['fox', 'songs']));
    final fox = items.firstWhere((i) => i.id == 'fox');
    expect(fox.title, 'The Brave Little Fox');
    expect(fox.coverUrl, contains('/covers/fox.jpg'));
    expect(fox.kind, ItemKind.audiobook);

    // The dev server's series: one cover on the shelf, episodes in order.
    final shelf = shelfOf(library, ItemKind.audiobook);
    final conni = shelf.whereType<SeriesEntry>().firstWhere(
      (s) => s.name == 'Conni',
    );
    expect(conni.episodes.map((e) => e.id), ['conni-1', 'conni-2', 'conni-10']);
    expect(conni.coverUrl, isNotNull);

    final cover = await HttpClient().getUrl(Uri.parse(fox.coverUrl!));
    expect((await cover.close()).statusCode, 200);

    await until(() => true); // connected
    await backend.play('fox');
    await until(
      () => backend.state.value.itemId == 'fox' && backend.state.value.playing,
    );
    final track = backend.state.value.trackIndex;
    await backend.nextTrack();
    await until(() => backend.state.value.trackIndex == track + 1);
    expect(backend.state.value.duration, greaterThan(Duration.zero));
    await backend.togglePause();
    await until(() => !backend.state.value.playing);
  }, skip: url == null ? 'set GPI_SERVICE_URL to run' : null);
}
