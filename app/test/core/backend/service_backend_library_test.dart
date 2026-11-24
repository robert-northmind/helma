import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/backend/service_backend.dart';

/// A stand-in for the loopback API's library endpoints
/// (`service/gpi_service/api.py`); [routes] maps a path to its JSON.
Future<ServiceBackend> _backend(Map<String, Object?> routes) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final res = req.response;
    if (routes.containsKey(req.uri.path)) {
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
  return backend;
}

void main() {
  final items = [
    {
      'id': 'conni-2',
      'title': 'Folge 2: Conni lernt reiten',
      'kind': 'audiobook',
      'source': 'local',
      'series': 'Conni',
      'trackCount': 5,
      'cover': '/covers/conni-2.jpg',
      'resumeTrack': 3,
      'resumeTrackTitle': 'Kapitel 4',
      'resumePosition': 61.5,
      'lastPlayed': 1767225600.25,
    },
    {
      'id': 'mix',
      'title': 'Our mix',
      'kind': 'album',
      'source': 'local',
      'series': null,
      'trackCount': 1,
      'cover': null,
      'resumeTrack': 0,
      'resumeTrackTitle': '',
      'resumePosition': 0,
      'lastPlayed': null,
    },
  ];

  test('library: items with series and last played, and the series', () async {
    final backend = await _backend({
      '/api/library': items,
      '/api/series': [
        {
          'name': 'Conni',
          'kind': 'audiobook',
          'cover': '/covers/series/conni.jpg',
        },
        {'name': 'Rolf', 'kind': 'album', 'cover': null},
      ],
    });
    final library = await backend.library();
    final base = backend.base;

    final [conni, mix] = library.items;
    expect(conni.kind, ItemKind.audiobook);
    expect(conni.series, 'Conni');
    expect(
      conni.lastPlayed,
      DateTime.fromMillisecondsSinceEpoch(1767225600250),
    );
    expect(conni.coverUrl, '$base/covers/conni-2.jpg');
    expect(conni.trackCount, 5);
    expect(conni.resumeTrack, 3);
    expect(conni.resumeTrackTitle, 'Kapitel 4');
    expect(conni.resumePosition, const Duration(milliseconds: 61500));

    expect(mix.kind, ItemKind.album);
    expect(mix.series, isNull);
    expect(mix.lastPlayed, isNull);
    expect(mix.coverUrl, isNull);
    expect(mix.startsFromBeginning, isTrue);

    expect(library.series, [
      Series(
        name: 'Conni',
        kind: ItemKind.audiobook,
        coverUrl: '$base/covers/series/conni.jpg',
        color: library.series[0].color,
      ),
      Series(
        name: 'Rolf',
        kind: ItemKind.album,
        color: library.series[1].color,
      ),
    ]);
  });

  test('library: older answers still read', () async {
    // No series or lastPlayed fields, a kind from before, no /api/series.
    final backend = await _backend({
      '/api/library': [
        {
          'id': 'old',
          'title': 'Old mix',
          'kind': 'playlist',
          'trackCount': 2,
          'cover': null,
        },
        {
          'id': 'blank',
          'title': 'Blank series',
          'kind': 'audiobook',
          'series': '  ',
          'trackCount': 2,
          'cover': null,
        },
      ],
    });
    final library = await backend.library();
    expect(library.items[0].kind, ItemKind.album);
    expect(library.items[0].series, isNull);
    expect(library.items[0].lastPlayed, isNull);
    expect(library.items[1].series, isNull);
    expect(library.series, isEmpty);
  });
}
