import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/backend/service_backend.dart';

/// A stand-in for the loopback API's Spotify endpoints
/// (`service/gpi_service/spotify_shelf.py`). [routes] maps a path to its
/// JSON; [save] answers `POST /api/spotify/save` with a status and JSON.
Future<(ServiceBackend, List<Object?> posted)> _backend(
  Map<String, Object?> routes, {
  (int, Object?)? save,
}) async {
  final posted = <Object?>[];
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final res = req.response;
    if (req.method == 'POST' && req.uri.path == '/api/spotify/save') {
      posted.add(jsonDecode(await utf8.decoder.bind(req).join()));
      res.statusCode = save?.$1 ?? HttpStatus.notFound;
      if (save != null) {
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode(save.$2));
      }
    } else if (routes.containsKey(req.uri.path)) {
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(routes[req.uri.path]));
    } else {
      res.statusCode = HttpStatus.notFound;
    }
    await res.close();
  });
  addTearDown(() => server.close(force: true));
  final backend = ServiceBackend(
    base: Uri.parse('http://127.0.0.1:${server.port}'),
  );
  addTearDown(backend.dispose);
  return (backend, posted);
}

Matcher _fails(SpotifySaveError error) =>
    throwsA(isA<SpotifySaveException>().having((e) => e.error, 'error', error));

void main() {
  test("library: an item's source", () async {
    Map<String, Object?> item(String id, [String? source]) => {
      'id': id,
      'title': id,
      'kind': 'album',
      'source': ?source,
      'trackCount': 1,
      'cover': null,
    };
    final (backend, _) = await _backend({
      '/api/library': [
        item('a', 'spotify'),
        item('b', 'local'),
        item('c'), // a service from before
      ],
    });
    final library = await backend.library();
    expect(
      [for (final i in library.items) i.source],
      [ItemSource.spotify, ItemSource.local, ItemSource.local],
    );
  });

  test('spotify: what a phone started', () async {
    final (backend, _) = await _backend({
      '/api/spotify': {
        'enabled': true,
        'available': true,
        'playing': {
          'uri': 'spotify:show:x',
          'type': 'show',
          'saveable': true,
          'title': 'A Story',
          'kind': 'audiobook',
          'trackTitle': 'Part 1',
          'artist': '',
          'cover': 'https://i.scdn.co/image/x',
          'playing': true,
          'itemId': null,
        },
      },
    });
    final info = await backend.spotify();
    expect(info.enabled, isTrue);
    expect(info.available, isTrue);
    expect(
      info.playing,
      const SpotifyPlaying(
        uri: 'spotify:show:x',
        title: 'A Story',
        saveable: true,
        kind: ItemKind.audiobook,
        trackTitle: 'Part 1',
        coverUrl: 'https://i.scdn.co/image/x',
        playing: true,
      ),
    );
  });

  test('spotify: off, nothing loaded, or a service without it', () async {
    final (off, _) = await _backend({
      '/api/spotify': {'enabled': false, 'available': false, 'playing': null},
    });
    expect(await off.spotify(), const SpotifyInfo());
    final (idle, _) = await _backend({
      '/api/spotify': {'enabled': true, 'available': true, 'playing': null},
    });
    expect(
      await idle.spotify(),
      const SpotifyInfo(enabled: true, available: true),
    );
    final (old, _) = await _backend({});
    expect(await old.spotify(), const SpotifyInfo());
  });

  test(
    'save: the shelf and series go to the service; its id comes back',
    () async {
      final (backend, posted) = await _backend(
        const {},
        save: (201, {'id': 'forest'}),
      );
      expect(
        await backend.saveSpotify(kind: ItemKind.audiobook, series: 'Animals'),
        'forest',
      );
      expect(await backend.saveSpotify(kind: ItemKind.album), 'forest');
      expect(posted, [
        {'kind': 'audiobook', 'series': 'Animals'},
        {'kind': 'album', 'series': null},
      ]);
    },
  );

  test('save: already saved is the item it is', () async {
    final (backend, _) = await _backend(
      const {},
      save: (
        409,
        {'error': 'already on the GPi', 'code': 'already_saved', 'id': 'fox'},
      ),
    );
    expect(await backend.saveSpotify(kind: ItemKind.album), 'fox');
  });

  test('save: why it failed', () async {
    for (final (status, code, error) in [
      (409, 'nothing_playing', SpotifySaveError.nothingPlaying),
      (409, 'unavailable', SpotifySaveError.unavailable),
      (409, 'busy', SpotifySaveError.failed),
      (502, 'not_loaded', SpotifySaveError.failed),
      (400, 'bad_type', SpotifySaveError.failed),
    ]) {
      final (backend, _) = await _backend(
        const {},
        save: (status, {'error': 'no', 'code': code}),
      );
      await expectLater(
        backend.saveSpotify(kind: ItemKind.album),
        _fails(error),
        reason: code,
      );
    }
    // Spotify off: 404 without JSON.
    final (off, _) = await _backend(const {});
    await expectLater(
      off.saveSpotify(kind: ItemKind.album),
      _fails(SpotifySaveError.failed),
    );
  });

  test('a "spotify" message says to ask again', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      final ws = await WebSocketTransformer.upgrade(req);
      ws.add(jsonEncode({'type': 'spotify'}));
    });
    final backend = ServiceBackend(
      base: Uri.parse('http://127.0.0.1:${server.port}'),
    );
    addTearDown(backend.dispose);
    await backend.spotifyChanges.first.timeout(const Duration(seconds: 5));
  });
}
