import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/player_backend.dart';

/// Speaks the learning games' prompts: recorded clips, named by id (the
/// list is in `scripts/make_learn_speech.sh`).
abstract interface class Speaker {
  /// Plays [clips] one after the other. Whatever was still playing stops.
  Future<void> say(List<String> clips);

  void stop();
}

/// On the Mac the clips play through `afplay`. On the device, and in
/// tests, the backend says them.
final speakerProvider = Provider<Speaker>((ref) {
  final mac =
      Platform.isMacOS && !Platform.environment.containsKey('FLUTTER_TEST');
  final speaker = mac
      ? AfplaySpeaker()
      : BackendSpeaker(ref.watch(playerBackendProvider));
  ref.onDispose(speaker.stop);
  return speaker;
});

/// Hands the clips to the device service, which owns the sound.
class BackendSpeaker implements Speaker {
  BackendSpeaker(this._backend);
  final PlayerBackend _backend;

  @override
  Future<void> say(List<String> clips) async {
    try {
      await _backend.say(clips);
    } on Object catch (e) {
      // A game goes on without its voice.
      debugPrint('say: $e');
    }
  }

  @override
  void stop() => unawaited(say(const []));
}

/// Plays `assets/learn/<language>/<clip>.wav` with macOS's `afplay`. A
/// missing clip is skipped, so the games run without the sound files.
class AfplaySpeaker implements Speaker {
  AfplaySpeaker({this.language = 'de'});

  /// Only German clips exist so far, whatever the UI language.
  final String language;

  /// Counts [say] and [stop] calls, so an older one notices it was replaced.
  int _turn = 0;
  Process? _playing;
  final _files = <String, File?>{};

  @override
  Future<void> say(List<String> clips) async {
    stop();
    final turn = _turn;
    for (final clip in clips) {
      final file = _files[clip] ??= await _unpack(clip);
      if (turn != _turn) return;
      if (file == null) continue;
      try {
        final process = await Process.start('/usr/bin/afplay', [file.path]);
        if (turn != _turn) {
          process.kill();
          return;
        }
        _playing = process;
        await process.exitCode;
      } on ProcessException {
        return;
      }
      if (turn != _turn) return;
    }
  }

  @override
  void stop() {
    _turn++;
    _playing?.kill();
    _playing = null;
  }

  /// `afplay` needs a file, so the bundled clip is copied to a temporary
  /// one. Null when the clip isn't bundled.
  Future<File?> _unpack(String clip) async {
    try {
      final data = await rootBundle.load('assets/learn/$language/$clip.wav');
      final dir = Directory('${Directory.systemTemp.path}/gpi_learn/$language');
      await dir.create(recursive: true);
      final file = File('${dir.path}/$clip.wav');
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      return file;
    } on Exception {
      return null;
    }
  }
}
