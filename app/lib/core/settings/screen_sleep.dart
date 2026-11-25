import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../backend/player_backend.dart';
import 'stored_choice.dart';

/// How long the screen stays on without a press, picked under Settings →
/// Screen timeout. [seconds] is what the device service stores (its
/// `screen_sleep_s` setting); 0 is never. The service sleeps the screen;
/// music keeps playing.
enum ScreenSleep {
  seconds30(30),
  minute1(60),
  minutes2(120),
  minutes5(300),
  minutes10(600),
  never(0);

  const ScreenSleep(this.seconds);
  final int seconds;

  /// The service's own default, for a fresh device.
  static const fallback = minutes2;

  /// The choice for [seconds]; a value set some other way (e.g. 90 over
  /// SSH) shows as the closest choice.
  static ScreenSleep bySeconds(int? seconds) {
    if (seconds == null || seconds < 0) return fallback;
    if (seconds == 0) return never;
    final timed = values.where((s) => s != never);
    return timed.reduce(
      (a, b) =>
          (a.seconds - seconds).abs() <= (b.seconds - seconds).abs() ? a : b,
    );
  }

  String label(AppLocalizations l10n) => switch (this) {
    never => l10n.never,
    _ when seconds < 60 => l10n.secondsShort(seconds),
    _ => l10n.minutesShort(seconds ~/ 60),
  };
}

/// The current screen timeout: loaded while the splash shows, changed from
/// Settings and saved back.
final screenSleepProvider =
    AsyncNotifierProvider<ScreenSleepNotifier, ScreenSleep>(
      ScreenSleepNotifier.new,
    );

class ScreenSleepNotifier extends StoredChoiceNotifier<ScreenSleep> {
  @override
  List<ScreenSleep> get all => ScreenSleep.values;

  @override
  ScreenSleep get fallback => ScreenSleep.fallback;

  @override
  String get name => 'screen sleep';

  /// From 30 sec up to Never and no further, not round to 30 sec again.
  @override
  bool get wraps => false;

  @override
  Future<ScreenSleep> load(PlayerBackend backend) async =>
      ScreenSleep.bySeconds(await backend.screenSleep());

  @override
  Future<void> store(PlayerBackend backend, ScreenSleep value) =>
      backend.setScreenSleep(value.seconds);
}
