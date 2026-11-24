import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/service_backend.dart';

/// A stand-in for the loopback API's upload endpoints
/// (`service/gpi_service/upload.py`). Everything else answers 404, so the
/// backend's WebSocket just keeps retrying until it is disposed.
Future<HttpServer> _serve(Map<String, Object?> Function() info) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final res = req.response;
    switch ((req.method, req.uri.path)) {
      case ('GET', '/api/upload'):
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode(info()));
      case ('POST', '/api/upload/reset'):
        info()['reset'] = true;
        res.statusCode = HttpStatus.noContent;
      default:
        res.statusCode = HttpStatus.notFound;
    }
    await res.close();
  });
  return server;
}

void main() {
  test('upload info: link, address and code; no link without Wi-Fi', () async {
    var json = <String, Object?>{
      'url': 'http://192.168.1.23:8080/?t=abc123',
      'address': 'gpi-music.local:8080',
      'code': '0420',
    };
    final server = await _serve(() => json);
    addTearDown(() => server.close(force: true));
    final backend = ServiceBackend(
      base: Uri.parse('http://127.0.0.1:${server.port}'),
    );
    addTearDown(backend.dispose);

    final info = await backend.uploadInfo();
    expect(info.url, 'http://192.168.1.23:8080/?t=abc123');
    expect(info.address, 'gpi-music.local:8080');
    expect(info.code, '0420', reason: 'a string: keeps its leading zero');

    await backend.resetUploadCode();
    expect(json['reset'], isTrue);

    json = {'url': null, 'address': 'gpi-music.local:8080', 'code': '1234'};
    expect((await backend.uploadInfo()).url, isNull);
  });

  test('upload info fails when the service does', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) {
      req.response.statusCode = HttpStatus.internalServerError;
      req.response.close();
    });
    addTearDown(() => server.close(force: true));
    final backend = ServiceBackend(
      base: Uri.parse('http://127.0.0.1:${server.port}'),
    );
    addTearDown(backend.dispose);

    await expectLater(backend.uploadInfo(), throwsA(isA<HttpException>()));
    await expectLater(backend.resetUploadCode(), throwsA(isA<HttpException>()));
  });
}
