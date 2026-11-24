import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backend/backend_providers.dart';
import '../backend/player_backend.dart';

/// One of a few choices the device service keeps across restarts (the look,
/// the language): loaded while the splash shows, changed from Settings and
/// saved back one write at a time. A missing, unknown or unreadable one
/// gives [fallback].
abstract class StoredChoiceNotifier<T extends Enum> extends AsyncNotifier<T> {
  /// The choices in the order left/right steps through them.
  List<T> get all;
  T get fallback;

  /// For log lines.
  String get name;

  Future<T> load(PlayerBackend backend);
  Future<void> store(PlayerBackend backend, T value);

  @override
  Future<T> build() async {
    try {
      return await load(ref.watch(playerBackendProvider));
    } on Object catch (e) {
      debugPrint('$name: $e');
      return fallback;
    }
  }

  /// The choice on screen.
  T get current => state.value ?? fallback;

  void select(T value) {
    if (value == current) return;
    state = AsyncData(value);
    _save();
  }

  /// The next choice, or with a negative [delta] the previous one; wraps.
  void cycle(int delta) {
    select(all[(all.indexOf(current) + delta) % all.length]);
  }

  var _saving = false;

  /// One write at a time, then the latest choice if it changed meanwhile,
  /// so quick presses can't store an older choice than the one shown.
  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    final backend = ref.read(playerBackendProvider);
    T? tried;
    // Each choice is tried once; a failed one stays shown until the next
    // start, which brings back the stored one.
    while (ref.mounted && current != tried) {
      tried = current;
      try {
        await store(backend, tried);
      } on Object catch (e) {
        debugPrint('$name: not saved: $e');
      }
    }
    _saving = false;
  }
}
