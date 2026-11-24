import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backend/backend_providers.dart';
import 'helma_style.dart';
import 'looks/cassette.dart';
import 'looks/picture_book.dart';
import 'looks/pocket.dart';

/// The looks a parent picks from under Settings → Theme. [id] is what the
/// device service stores (its `theme` setting).
enum Look {
  pocket('pocket', 'Pocket'),
  pictureBook('book', 'Picture book'),
  cassette('cassette', 'Cassette');

  const Look(this.id, this.label);
  final String id;
  final String label;

  /// For a fresh device, and when the stored one is unknown.
  static const fallback = pocket;

  static Look byId(String? id) =>
      values.where((l) => l.id == id).firstOrNull ?? fallback;

  HelmaStyle get style => switch (this) {
    pocket => const PocketStyle(),
    pictureBook => const PictureBookStyle(),
    cassette => const CassetteStyle(),
  };
}

/// The current look: loaded from the service while the splash shows (the
/// splash waits for it), changed from Settings and saved back.
final lookProvider = AsyncNotifierProvider<LookNotifier, Look>(
  LookNotifier.new,
);

class LookNotifier extends AsyncNotifier<Look> {
  @override
  Future<Look> build() async {
    try {
      return Look.byId(await ref.watch(playerBackendProvider).theme());
    } on Object catch (e) {
      debugPrint('theme: $e');
      return Look.fallback;
    }
  }

  /// The look on screen (see [currentLookProvider] for widgets).
  Look get current => state.value ?? Look.fallback;

  void select(Look look) {
    if (look == current) return;
    state = AsyncData(look);
    _save();
  }

  /// The next look, or with a negative [delta] the previous one; wraps.
  void cycle(int delta) {
    const all = Look.values;
    select(all[(current.index + delta) % all.length]);
  }

  var _saving = false;

  /// One write at a time, then the latest choice if it changed meanwhile,
  /// so quick presses can't store an older look than the one shown.
  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    final backend = ref.read(playerBackendProvider);
    Look? tried;
    // Each choice is tried once; a failed one stays shown until the next
    // start, which brings back the stored one.
    while (ref.mounted && current != tried) {
      tried = current;
      try {
        await backend.setTheme(tried.id);
      } on Object catch (e) {
        debugPrint('theme: not saved: $e');
      }
    }
    _saving = false;
  }
}

/// The look on screen: the loaded or chosen one, the fallback until then.
final currentLookProvider = Provider<Look>(
  (ref) => ref.watch(lookProvider).value ?? Look.fallback,
);

/// The current look's Material theme, built once per change of look.
final materialThemeProvider = Provider<ThemeData>(
  (ref) => ref.watch(currentLookProvider).style.materialTheme(),
);
