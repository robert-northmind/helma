import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../backend/player_backend.dart';
import '../settings/stored_choice.dart';

/// The languages a parent picks from under Settings → Language. [code] is
/// what the device service stores (its `language` setting) and the
/// locale's language code; [name] is the language's own name for itself,
/// so a parent finds theirs whichever one is showing.
enum Language {
  english('en', 'English'),
  swedish('sv', 'Svenska'),
  german('de', 'Deutsch');

  const Language(this.code, this.name);
  final String code;
  final String name;

  /// For a fresh device, and when the stored one is unknown.
  static const fallback = english;

  static Language byCode(String? code) =>
      values.where((l) => l.code == code).firstOrNull ?? fallback;

  Locale get locale => Locale(code);
}

/// The current language: loaded from the service while the splash shows
/// (the splash waits for it), changed from Settings and saved back.
final languageProvider = AsyncNotifierProvider<LanguageNotifier, Language>(
  LanguageNotifier.new,
);

class LanguageNotifier extends StoredChoiceNotifier<Language> {
  @override
  List<Language> get all => Language.values;

  @override
  Language get fallback => Language.fallback;

  @override
  String get name => 'language';

  @override
  Future<Language> load(PlayerBackend backend) async =>
      Language.byCode(await backend.language());

  @override
  Future<void> store(PlayerBackend backend, Language value) =>
      backend.setLanguage(value.code);
}

/// The language on screen: the loaded or chosen one, the fallback until
/// then.
final currentLanguageProvider = Provider<Language>(
  (ref) => ref.watch(languageProvider).value ?? Language.fallback,
);

extension L10nContext on BuildContext {
  /// The words of the current language.
  AppLocalizations get l10n => AppLocalizations.of(this);
}
