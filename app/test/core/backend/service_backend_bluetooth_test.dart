import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/backend/service_backend.dart';

/// A stand-in for the loopback API's Bluetooth endpoints: answers GET
/// `/api/bluetooth` with [info] and records the rest in `calls`, answering
/// with [status] (default 204).
Future<(ServiceBackend, List<String> calls)> _backend(
  Object? info, {
  int Function(String call)? status,
}) async {
  final calls = <String>[];
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final res = req.response;
    if (req.uri.path == '/api/ws') {
      final ws = await WebSocketTransformer.upgrade(req);
      ws.add(jsonEncode({'type': 'bluetooth'}));
      ws.add(
        jsonEncode({'type': 'status', 'wifi': 'off', 'audio': 'bluetooth'}),
      );
      return;
    }
    if (req.method == 'GET' &&
        req.uri.path == '/api/bluetooth' &&
        info != null) {
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(info));
    } else if (req.method == 'GET') {
      res.statusCode = HttpStatus.notFound;
    } else {
      final body = await utf8.decoder.bind(req).join();
      final call = '${req.method} ${req.uri.path} $body'.trim();
      calls.add(call);
      res.statusCode = status?.call(call) ?? HttpStatus.noContent;
    }
    await res.close();
  });
  addTearDown(() => server.close(force: true));
  final backend = ServiceBackend(
    base: Uri.parse('http://127.0.0.1:${server.port}'),
  );
  addTearDown(backend.dispose);
  return (backend, calls);
}

void main() {
  test('bluetooth: devices, nearby, and why one failed', () async {
    final (backend, _) = await _backend({
      'enabled': true,
      'available': true,
      'scanning': true,
      'audio': 'bluetooth',
      'devices': [
        {
          'id': 'a1',
          'name': 'Kids headphones',
          'kind': 'headphones',
          'connected': true,
          'busy': null,
          'error': null,
        },
        {
          'id': 'b2',
          'name': null,
          'kind': 'speaker',
          'connected': false,
          'busy': null,
          'error': 'paired_elsewhere',
        },
      ],
      'nearby': [
        {
          'id': 'c3',
          'name': '  ',
          'kind': 'headphones',
          'connected': false,
          'busy': 'pairing',
          'error': 'something_new',
        },
      ],
    });
    expect(
      await backend.bluetooth(),
      const BluetoothInfo(
        enabled: true,
        available: true,
        scanning: true,
        audio: AudioRoute.bluetooth,
        devices: [
          BluetoothDevice(id: 'a1', name: 'Kids headphones', connected: true),
          BluetoothDevice(
            id: 'b2',
            kind: BluetoothKind.speaker,
            error: BluetoothError.pairedElsewhere,
          ),
        ],
        nearby: [
          BluetoothDevice(
            id: 'c3',
            busy: BluetoothBusy.pairing,
            error: BluetoothError.failed,
          ),
        ],
      ),
    );
  });

  test('bluetooth: a service without it', () async {
    final (backend, _) = await _backend(null);
    expect(await backend.bluetooth(), const BluetoothInfo());
  });

  test('bluetooth: switch, search, connect, disconnect, forget', () async {
    final (backend, calls) = await _backend(
      const {},
      status: (call) => switch (call) {
        _ when call.contains('/scan') && call.contains('true') => 409,
        _ when call.contains('/connect') && call.contains('gone') => 404,
        _ when call.contains('/connect') => 202,
        _ when call.contains('/disconnect') => 202,
        _ when call.contains('/devices/gone') => 404,
        _ => 204,
      },
    );
    await backend.setBluetoothEnabled(false);
    expect(await backend.setBluetoothScan(true), isFalse, reason: '409: off');
    expect(await backend.setBluetoothScan(false), isTrue);
    expect(await backend.connectBluetooth('a1'), isTrue);
    expect(await backend.connectBluetooth('gone'), isFalse);
    await backend.disconnectBluetooth('a1');
    expect(await backend.forgetBluetooth('a/1'), ForgetResult.done);
    expect(await backend.forgetBluetooth('gone'), ForgetResult.failed);
    expect(calls, [
      'POST /api/bluetooth/enabled {"on":false}',
      'POST /api/bluetooth/scan {"on":true}',
      'POST /api/bluetooth/scan {"on":false}',
      'POST /api/bluetooth/connect {"id":"a1"}',
      'POST /api/bluetooth/connect {"id":"gone"}',
      'POST /api/bluetooth/disconnect {"id":"a1"}',
      'DELETE /api/bluetooth/devices/a%2F1',
      'DELETE /api/bluetooth/devices/gone',
    ]);
  });

  test(
    'a "bluetooth" message says to ask again; status says where sound goes',
    () async {
      final (backend, _) = await _backend(const {});
      await backend.bluetoothChanges.first.timeout(const Duration(seconds: 5));
      if (backend.status.value.audio != AudioRoute.bluetooth) {
        final done = Completer<void>();
        void check() {
          if (backend.status.value.audio == AudioRoute.bluetooth &&
              !done.isCompleted) {
            done.complete();
          }
        }

        backend.status.addListener(check);
        await done.future.timeout(const Duration(seconds: 5));
        backend.status.removeListener(check);
      }
      expect(backend.status.value.audio, AudioRoute.bluetooth);
    },
  );
}
