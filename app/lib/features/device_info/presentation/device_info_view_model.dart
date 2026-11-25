import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';

class DeviceInfoUiState extends Equatable {
  const DeviceInfoUiState({this.info, this.failed = false});

  /// Null until the service has answered.
  final DeviceInfo? info;

  /// The last ask failed; [info] still shows the answer before it, if any.
  final bool failed;

  @override
  List<Object?> get props => [info, failed];
}

/// How often the numbers are read again while the screen shows.
final deviceInfoRefreshProvider = Provider<Duration>(
  (_) => const Duration(seconds: 5),
);

final deviceInfoViewModelProvider =
    NotifierProvider.autoDispose<DeviceInfoViewModel, DeviceInfoUiState>(
      DeviceInfoViewModel.new,
    );

/// Reads the device info when the screen opens and every few seconds while
/// it shows (temperature and memory move), and at once when the screen
/// wakes; not while it sleeps.
class DeviceInfoViewModel extends Notifier<DeviceInfoUiState> {
  @override
  DeviceInfoUiState build() {
    final timer = Timer.periodic(ref.watch(deviceInfoRefreshProvider), (_) {
      if (ref.read(screenOnProvider)) _read();
    });
    ref.onDispose(timer.cancel);
    ref.listen(screenOnProvider, (_, on) {
      if (on) _read();
    });
    _read();
    return const DeviceInfoUiState();
  }

  var _reading = false;

  Future<void> _read() async {
    if (_reading) return;
    _reading = true;
    try {
      final info = await ref.read(playerBackendProvider).deviceInfo();
      if (ref.mounted) state = DeviceInfoUiState(info: info);
    } on Object catch (e) {
      debugPrint('device info: $e');
      if (ref.mounted) {
        state = DeviceInfoUiState(info: state.info, failed: true);
      }
    } finally {
      _reading = false;
    }
  }
}
