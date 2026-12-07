import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/backend/models.dart';
import 'package:gpi_player/core/backend/service_backend.dart';

/// A stand-in for the loopback API's update endpoints: answers GET
/// `/api/update` with [info] (404 without one) and records the rest in
/// `calls`, answering with [status] (default 204).
Future<(ServiceBackend, List<String> calls)> _backend(
  Object? info, {
  int status = HttpStatus.noContent,
}) async {
  final calls = <String>[];
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final res = req.response;
    if (req.uri.path == '/api/ws') {
      final ws = await WebSocketTransformer.upgrade(req);
      ws.add(jsonEncode({'type': 'update'}));
      return;
    }
    if (req.method == 'GET' && req.uri.path == '/api/update' && info != null) {
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(info));
    } else if (req.method == 'GET') {
      res.statusCode = HttpStatus.notFound;
    } else {
      await utf8.decoder.bind(req).join();
      calls.add('${req.method} ${req.uri.path}');
      res.statusCode = status;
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
  test('update: a release found, downloading', () async {
    final (backend, _) = await _backend({
      'state': 'downloading',
      'version': '0.1.0+77',
      'available': {
        'version': '0.2.0+124',
        'size': 187000000,
        'notes': 'New games.',
      },
      'progress': 0.42,
      'error': null,
      'notice': null,
    });
    expect(
      await backend.update(),
      const UpdateInfo(
        phase: UpdatePhase.downloading,
        version: '0.1.0+77',
        available: AvailableUpdate(
          version: '0.2.0+124',
          size: 187000000,
          notes: 'New games.',
        ),
        progress: 0.42,
      ),
    );
  });

  test('update: the step an install is at, also one not known', () async {
    for (final (step, expected) in [
      ('copy', UpdateStep.copy),
      ('unpack', UpdateStep.unpack),
      ('link', UpdateStep.link),
      ('restart', UpdateStep.restart),
      ('check', UpdateStep.check),
      ('rollback', UpdateStep.rollback),
      ('something new', null),
      (null, null), // an updater that doesn't say
    ]) {
      final (backend, _) = await _backend({
        'state': 'restarting',
        'version': '0.1.0+77',
        'available': {'version': '0.2.0+124', 'size': 1, 'notes': ''},
        'progress': step == null ? null : 0.8,
        'step': step,
        'error': null,
        'notice': null,
      });
      final info = await backend.update();
      expect(info.phase, UpdatePhase.restarting);
      expect(info.step, expected, reason: '$step');
      expect(info.progress, step == null ? null : 0.8);
      expect(info.covers, isTrue);
    }
  });

  test('update: why it failed, and how the last install ended', () async {
    for (final (code, error) in [
      ('offline', UpdateError.offline),
      ('unreachable', UpdateError.unreachable),
      ('signature', UpdateError.signature),
      ('power', UpdateError.power),
      ('disk', UpdateError.disk),
      ('checksum', UpdateError.checksum),
      ('needs_setup', UpdateError.needsSetup),
      ('interrupted', UpdateError.interrupted),
      ('unhealthy', UpdateError.unhealthy),
      ('bad_package', UpdateError.failed),
      ('something new', UpdateError.failed),
    ]) {
      final (backend, _) = await _backend({
        'state': 'failed',
        'version': null,
        'available': null,
        'progress': null,
        'error': code,
        'notice': {
          'id': '1',
          'result': 'rolledBack',
          'version': '0.2.0+124',
          'error': code,
        },
      });
      expect(
        await backend.update(),
        UpdateInfo(
          phase: UpdatePhase.failed,
          error: error,
          notice: UpdateNotice(
            result: UpdateResult.rolledBack,
            version: '0.2.0+124',
            error: error,
          ),
        ),
        reason: code,
      );
    }
  });

  test('update: after an install, with the size not known', () async {
    final (backend, _) = await _backend({
      'state': 'restarting',
      'version': '0.2.0+124',
      'available': {'version': '0.2.0+124', 'size': null, 'notes': ''},
      'progress': null,
      'error': null,
      'notice': {
        'id': '2',
        'result': 'done',
        'version': '0.2.0+124',
        'error': null,
      },
    });
    final info = await backend.update();
    expect(info.phase, UpdatePhase.restarting);
    expect(info.phase.locked, isTrue);
    expect(info.available, const AvailableUpdate(version: '0.2.0+124'));
    expect(
      info.notice,
      const UpdateNotice(result: UpdateResult.done, version: '0.2.0+124'),
    );
  });

  test('update: a service without it has nothing to update with', () async {
    final (backend, _) = await _backend(null);
    expect(
      await backend.update(),
      const UpdateInfo(
        phase: UpdatePhase.failed,
        error: UpdateError.needsSetup,
      ),
    );
  });

  test('update: check, install, cancel and seen', () async {
    final (backend, calls) = await _backend(null, status: HttpStatus.accepted);
    final changed = backend.updateChanges.first;
    expect(await backend.checkForUpdate(), isTrue);
    expect(await backend.installUpdate(), isTrue);
    await backend.cancelUpdate();
    await backend.updateSeen();
    expect(calls, [
      'POST /api/update/check',
      'POST /api/update/install',
      'POST /api/update/cancel',
      'POST /api/update/seen',
    ]);
    await changed.timeout(const Duration(seconds: 5));
  });

  test('update: the service says no', () async {
    final (backend, _) = await _backend(null, status: HttpStatus.conflict);
    expect(await backend.checkForUpdate(), isFalse);
    expect(await backend.installUpdate(), isFalse);
  });

  test('version label', () {
    expect(versionLabel('0.1.0+42'), '0.1.0 (42)');
    expect(versionLabel('0.1.0+42-dirty'), '0.1.0 (42, dirty)');
    expect(versionLabel('something'), 'something');
  });
}
