import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/service_backend.dart';

void main() {
  test('the service backend reads and writes /api/language', () async {
    String? stored;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      final res = req.response;
      switch ((req.method, req.uri.path)) {
        case ('GET', '/api/language'):
          res.headers.contentType = ContentType.json;
          res.write(jsonEncode({'language': stored ?? 'en'}));
        case ('POST', '/api/language'):
          final body = await utf8.decoder.bind(req).join();
          stored = (jsonDecode(body) as Map)['language'] as String;
          res.headers.contentType = ContentType.json;
          res.write(body);
        default:
          res.statusCode = HttpStatus.notFound;
      }
      await res.close();
    });
    final backend = ServiceBackend(
      base: Uri.parse('http://127.0.0.1:${server.port}'),
    );
    addTearDown(backend.dispose);

    expect(await backend.language(), 'en');
    await backend.setLanguage('sv');
    expect(stored, 'sv');
    expect(await backend.language(), 'sv');
    // An older service without the setting: none stored.
    expect(await backend.theme(), isNull);
  });
}
