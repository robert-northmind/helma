import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/models.dart';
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

  test(
    'the service backend reads the device, screen sleep and max volume',
    () async {
      int? stored;
      Map<Object?, Object?>? volume;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        final res = req.response;
        res.headers.contentType = ContentType.json;
        switch ((req.method, req.uri.path)) {
          case ('GET', '/api/screen-sleep'):
            res.write(jsonEncode({'seconds': stored ?? 120}));
          case ('POST', '/api/screen-sleep'):
            final body = await utf8.decoder.bind(req).join();
            stored = (jsonDecode(body) as Map)['seconds'] as int;
            res.write(body);
          case ('GET', '/api/max-volume'):
            res.write(
              jsonEncode(
                volume ??
                    {'active': 'speaker', 'speaker': 70, 'headphones': 50},
              ),
            );
          case ('POST', '/api/max-volume'):
            final body = await utf8.decoder.bind(req).join();
            volume = jsonDecode(body) as Map;
            res.write(body);
          case ('GET', '/api/device'):
            res.write(
              jsonEncode({
                'storageFree': 50097090560,
                'storageTotal': 53547008000,
                'memoryFree': null,
                'memoryTotal': null,
                'temperature': 43,
                'power': 'wasLow',
                'wifiConnected': true,
                'wifi': 'Home',
                'address': '192.168.1.5',
                'uptime': 3600.5,
                'version': null,
              }),
            );
          default:
            res.statusCode = HttpStatus.notFound;
        }
        await res.close();
      });
      final backend = ServiceBackend(
        base: Uri.parse('http://127.0.0.1:${server.port}'),
      );
      addTearDown(backend.dispose);

      expect(await backend.screenSleep(), 120);
      await backend.setScreenSleep(0);
      expect(stored, 0);
      expect(await backend.screenSleep(), 0);
      expect(await backend.volumeLimits(), const VolumeLimits());
      const quiet = VolumeLimits(
        active: VolumeOutput.headphones,
        speaker: 80,
        headphones: 30,
      );
      await backend.setVolumeLimits(quiet);
      expect(volume, {
        'active': 'headphones',
        'speaker': 80,
        'headphones': 30,
        'bluetooth': 50,
      });
      expect(await backend.volumeLimits(), quiet);
      // A Bluetooth device plays: its max applies.
      volume = {
        'active': 'speaker',
        'speaker': 70,
        'headphones': 50,
        'bluetooth': 40,
        'inUse': 'bluetooth',
      };
      expect(
        await backend.volumeLimits(),
        const VolumeLimits(bluetooth: 40, inUse: VolumeOutput.bluetooth),
      );
      expect(
        await backend.deviceInfo(),
        const DeviceInfo(
          storageFree: 50097090560,
          storageTotal: 53547008000,
          temperature: 43,
          power: PowerState.wasLow,
          wifiConnected: true,
          wifi: 'Home',
          address: '192.168.1.5',
          uptime: Duration(hours: 1),
        ),
      );
    },
  );
}
