import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../domain/parent_lock.dart';

/// What the PIN pad is for.
enum PinPurpose {
  /// Open Parent mode; the first time, choose a PIN instead.
  unlock,

  /// Change PIN, from inside Parent mode.
  change,
}

/// Which PIN the pad asks for now.
enum PinStep {
  /// Asking the service whether a PIN is set.
  loading,

  /// The parent PIN, to open Parent mode.
  enter,

  /// A new PIN: the first one ever, or Change PIN's.
  choose,

  /// The new PIN again, to rule out a slip.
  repeat,

  /// Opened, or changed: the screen moves on.
  done,
}

/// Something to say under the digits.
enum PinMessage { none, wrong, mismatch, failed }

class PinUiState extends Equatable {
  const PinUiState({
    this.step = PinStep.loading,
    this.digits = const [0, 0, 0, 0],
    this.cursor = 0,
    this.message = PinMessage.none,
    this.wait = 0,
    this.busy = false,
    this.firstPin = false,
  });

  final PinStep step;
  final List<int> digits;

  /// The digit up/down change.
  final int cursor;
  final PinMessage message;

  /// Seconds until the next try is allowed; counts down.
  final int wait;

  /// Waiting for the service's answer.
  final bool busy;

  /// Choosing the very first PIN (says what it's for).
  final bool firstPin;

  String get pin => digits.join();

  PinUiState copyWith({
    PinStep? step,
    List<int>? digits,
    int? cursor,
    PinMessage? message,
    int? wait,
    bool? busy,
  }) => PinUiState(
    step: step ?? this.step,
    digits: digits ?? this.digits,
    cursor: cursor ?? this.cursor,
    message: message ?? this.message,
    wait: wait ?? this.wait,
    busy: busy ?? this.busy,
    firstPin: firstPin,
  );

  /// A fresh pad for [step], keeping the [message] about the last try.
  PinUiState fresh(PinStep step, {PinMessage message = PinMessage.none}) =>
      copyWith(
        step: step,
        digits: const [0, 0, 0, 0],
        cursor: 0,
        message: message,
        busy: false,
      );

  @override
  List<Object?> get props => [
    step,
    digits,
    cursor,
    message,
    wait,
    busy,
    firstPin,
  ];
}

abstract interface class PinActions {
  /// Up (+1) or down (-1) on the digit under the cursor; 9 goes round to 0.
  void changeDigit(int delta);

  /// Left (-1) or right (+1).
  void moveCursor(int delta);

  /// A: the next digit, or on the last one, try the PIN.
  Future<void> confirm();

  /// B: back to the digit before. False on the first one: the screen
  /// goes back instead.
  bool stepBack();
}

final pinViewModelProvider = NotifierProvider.autoDispose
    .family<PinViewModel, PinUiState, PinPurpose>(PinViewModel.new);

/// Four digits picked with the D-pad, shown as dots except the one under
/// the cursor. Opens Parent mode, chooses the first PIN (twice, so a slip
/// can't lock a parent out) or changes it.
class PinViewModel extends Notifier<PinUiState> implements PinActions {
  PinViewModel(this.purpose);
  final PinPurpose purpose;

  /// The new PIN between [PinStep.choose] and [PinStep.repeat].
  String? _chosen;
  Timer? _tick;

  @override
  PinUiState build() {
    ref.onDispose(() => _tick?.cancel());
    if (purpose == PinPurpose.change) {
      return const PinUiState(step: PinStep.choose);
    }
    _load();
    return const PinUiState();
  }

  Future<void> _load() async {
    try {
      final pin = await ref.read(playerBackendProvider).parentPin();
      if (!ref.mounted) return;
      state = PinUiState(
        step: pin.isSet ? PinStep.enter : PinStep.choose,
        firstPin: !pin.isSet,
      );
      _countDown(pin.wait);
    } on Object catch (e) {
      debugPrint('parent pin: $e');
      if (ref.mounted) {
        state = const PinUiState(
          step: PinStep.enter,
          message: PinMessage.failed,
        );
      }
    }
  }

  bool get _editable =>
      !state.busy &&
      state.wait == 0 &&
      (state.step == PinStep.enter ||
          state.step == PinStep.choose ||
          state.step == PinStep.repeat);

  @override
  void changeDigit(int delta) {
    if (!_editable) return;
    final digits = [...state.digits];
    digits[state.cursor] = (digits[state.cursor] + delta) % 10;
    state = state.copyWith(digits: digits);
  }

  @override
  void moveCursor(int delta) {
    if (!_editable) return;
    state = state.copyWith(cursor: (state.cursor + delta).clamp(0, 3));
  }

  @override
  bool stepBack() {
    if (!_editable || state.cursor == 0) return false;
    moveCursor(-1);
    return true;
  }

  @override
  Future<void> confirm() async {
    if (!_editable) return;
    if (state.cursor < 3) return moveCursor(1);
    final pin = state.pin;
    switch (state.step) {
      case PinStep.enter:
        await _try(
          () => ref.read(playerBackendProvider).checkParentPin(pin),
          pin,
        );
      case PinStep.choose:
        _chosen = pin;
        state = state.fresh(PinStep.repeat);
      case PinStep.repeat when pin != _chosen:
        _chosen = null;
        state = state.fresh(PinStep.choose, message: PinMessage.mismatch);
      case PinStep.repeat:
        final current = ref.read(parentLockProvider);
        await _try(
          () => ref
              .read(playerBackendProvider)
              .setParentPin(pin, current: current),
          pin,
        );
      default:
    }
  }

  /// Asks the service; on ok Parent mode is open with [pin].
  Future<void> _try(Future<ParentPinState> Function() ask, String pin) async {
    state = state.copyWith(busy: true, message: PinMessage.none);
    try {
      final answer = await ask();
      if (!ref.mounted) return;
      if (answer.ok) {
        ref.read(parentLockProvider.notifier).unlock(pin);
        state = state.fresh(PinStep.done);
        return;
      }
      // Changing: only a wrong current PIN fails, e.g. reset over SSH
      // meanwhile. Start again from the new one.
      state = state.fresh(
        state.step == PinStep.repeat ? PinStep.choose : state.step,
        message: PinMessage.wrong,
      );
      _countDown(answer.wait);
    } on Object catch (e) {
      debugPrint('parent pin: $e');
      if (ref.mounted) {
        state = state.copyWith(busy: false, message: PinMessage.failed);
      }
    }
  }

  void _countDown(int seconds) {
    _tick?.cancel();
    state = state.copyWith(wait: seconds);
    if (seconds <= 0) return;
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!ref.mounted) return t.cancel();
      final left = state.wait - 1;
      state = state.copyWith(wait: left < 0 ? 0 : left);
      if (left <= 0) t.cancel();
    });
  }
}
