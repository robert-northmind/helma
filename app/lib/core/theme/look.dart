import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../backend/player_backend.dart';
import '../settings/stored_choice.dart';
import 'helma_style.dart';
import 'looks/cassette.dart';
import 'looks/picture_book.dart';
import 'looks/pocket.dart';

/// The looks a parent picks from under Settings → Theme. [id] is what the
/// device service stores (its `theme` setting).
enum Look {
  pocket('pocket'),
  pictureBook('book'),
  cassette('cassette');

  const Look(this.id);
  final String id;

  /// The look's name in [l10n]'s language.
  String label(AppLocalizations l10n) => switch (this) {
    pocket => l10n.lookPocket,
    pictureBook => l10n.lookPictureBook,
    cassette => l10n.lookCassette,
  };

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

class LookNotifier extends StoredChoiceNotifier<Look> {
  @override
  List<Look> get all => Look.values;

  @override
  Look get fallback => Look.fallback;

  @override
  String get name => 'theme';

  @override
  Future<Look> load(PlayerBackend backend) async =>
      Look.byId(await backend.theme());

  @override
  Future<void> store(PlayerBackend backend, Look value) =>
      backend.setTheme(value.id);
}

/// The look on screen: the loaded or chosen one, the fallback until then.
final currentLookProvider = Provider<Look>(
  (ref) => ref.watch(lookProvider).value ?? Look.fallback,
);

/// The current look's Material theme, built once per change of look.
final materialThemeProvider = Provider<ThemeData>(
  (ref) => ref.watch(currentLookProvider).style.materialTheme(),
);
