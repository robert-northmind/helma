import 'package:flutter/material.dart';

import 'app.dart';
import 'backend/fake_backend.dart';

void main() => runApp(GpiApp(backend: FakeBackend()));
