import 'dart:io';

import 'package:flutter/material.dart';

import 'app.dart';
import 'backend/backend.dart';
import 'backend/fake_backend.dart';
import 'backend/service_backend.dart';

/// `--dart-define=GPI_BACKEND=fake|service`; default: the service on Linux
/// (the device), the fake elsewhere (the Mac).
const _backend = String.fromEnvironment('GPI_BACKEND');

void main() {
  final useService = _backend.isEmpty
      ? Platform.isLinux
      : _backend == 'service';
  final PlayerBackend backend = useService ? ServiceBackend() : FakeBackend();
  runApp(GpiApp(backend: backend));
}
