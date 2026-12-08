import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../domain/setup_done.dart';

/// The first-start setup's steps, in order.
enum WelcomeStep { language, look, pin, wifi, timeZone, done }

class WelcomeUiState extends Equatable {
  const WelcomeUiState({
    this.step = WelcomeStep.language,
    this.steps = WelcomeStep.values,
  });

  final WelcomeStep step;

  /// The steps this device goes through: without [WelcomeStep.pin] when it
  /// has a PIN already (the setup was cut short after it).
  final List<WelcomeStep> steps;

  int get index => steps.indexOf(step);

  @override
  List<Object?> get props => [step, steps];
}

abstract interface class WelcomeActions {
  /// The step after this one; on the last, the setup is done.
  void next();

  /// The step before this one; nothing on the first.
  void back();
}

/// Kept while the app runs, so coming back from the Wi-Fi list is on the
/// Wi-Fi step again.
final welcomeViewModelProvider =
    NotifierProvider<WelcomeViewModel, WelcomeUiState>(WelcomeViewModel.new);

/// A fresh device's first screens: language, look, parent PIN, Wi-Fi (or
/// not) and the time zone, then the home screen.
class WelcomeViewModel extends Notifier<WelcomeUiState>
    implements WelcomeActions {
  @override
  WelcomeUiState build() {
    _begin();
    return const WelcomeUiState();
  }

  Future<void> _begin() async {
    // From here it shows until finished, also once a PIN is chosen.
    await ref.read(setupDoneProvider.notifier).begin();
    try {
      final pin = await ref.read(playerBackendProvider).parentPin();
      if (!ref.mounted || !pin.isSet) return;
      state = WelcomeUiState(
        step: state.step == WelcomeStep.pin ? WelcomeStep.wifi : state.step,
        steps: [
          for (final s in WelcomeStep.values)
            if (s != WelcomeStep.pin) s,
        ],
      );
    } on Object catch (e) {
      debugPrint('welcome: parent pin: $e');
    }
  }

  @override
  void next() {
    final i = state.index + 1;
    if (i >= state.steps.length) {
      ref.read(setupDoneProvider.notifier).finish();
      return;
    }
    state = WelcomeUiState(step: state.steps[i], steps: state.steps);
  }

  @override
  void back() {
    final i = state.index - 1;
    if (i < 0) return;
    state = WelcomeUiState(step: state.steps[i], steps: state.steps);
  }
}
