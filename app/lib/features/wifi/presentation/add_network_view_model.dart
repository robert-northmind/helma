import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../../core/backend/upload_site.dart';
import 'wifi_view_model.dart';

/// Hotspot mode shows two QR codes in turn: join the GPi's Wi-Fi, then the
/// password page.
enum HotspotStep { join, page }

class AddNetworkUiState extends Equatable {
  const AddNetworkUiState({
    required this.ssid,
    this.started,
    this.site,
    this.adding,
    this.failed = false,
    this.hotspotBusy = false,
    this.hotspotFailed = false,
    this.step = HotspotStep.join,
  });

  final String ssid;

  /// Whether the service waits for the password; null until it answered.
  final bool? started;

  /// The upload site's links and code; null until the service answered.
  final UploadInfo? site;

  /// How adding goes, from the service.
  final AddingNetwork? adding;

  /// The service didn't answer.
  final bool failed;

  /// The hotspot is starting or stopping.
  final bool hotspotBusy;

  /// The hotspot didn't start.
  final bool hotspotFailed;

  /// Which QR code shows while the hotspot is on.
  final HotspotStep step;

  Hotspot? get hotspot => adding?.hotspot;

  @override
  List<Object?> get props => [
    ssid,
    started,
    site,
    adding,
    failed,
    hotspotBusy,
    hotspotFailed,
    step,
  ];
}

abstract interface class AddNetworkActions {
  /// Y: the GPi's own Wi-Fi on or off.
  Future<void> toggleHotspot();

  /// Left/right with the hotspot on: the other QR code.
  void otherStep();
}

/// Asks the service to wait for [ssid]'s password while the screen shows.
final _startedProvider = FutureProvider.autoDispose.family<bool, String>((
  ref,
  ssid,
) async {
  final backend = ref.watch(playerBackendProvider);
  ref.onDispose(() async {
    try {
      await backend.stopAddingWifi();
    } on Object catch (e) {
      debugPrint('stop adding wifi: $e');
    }
  });
  return backend.startAddingWifi(ssid);
});

final addNetworkViewModelProvider = NotifierProvider.autoDispose
    .family<AddNetworkViewModel, AddNetworkUiState, String>(
      AddNetworkViewModel.new,
    );

/// Parent mode → Wi-Fi → a network nearby with a password: a QR code opens
/// the upload site's Wi-Fi page on a phone, where only the password is
/// typed. Offline, the GPi opens its own Wi-Fi for the phone first (Y
/// switches between the two). The service joins and says how it went.
class AddNetworkViewModel extends Notifier<AddNetworkUiState>
    implements AddNetworkActions {
  AddNetworkViewModel(this.ssid);
  final String ssid;

  var _autoPicked = false;
  var _busy = false;
  var _hotspotFailed = false;

  /// Picked with left/right; null: follows whether a phone joined.
  HotspotStep? _step;

  @override
  AddNetworkUiState build() {
    ref.watch(uploadSiteOpenProvider);
    // The site's links go through the hotspot while it's on.
    ref.listen(
      wifiInfoProvider.select((w) => w.value?.adding?.hotspot != null),
      (_, _) => ref.invalidate(uploadInfoProvider),
    );
    final started = ref.watch(_startedProvider(ssid));
    final site = ref.watch(uploadInfoProvider);
    final info = ref.watch(wifiInfoProvider).value;
    final adding = info?.adding?.ssid == ssid ? info?.adding : null;
    final hotspot = adding?.hotspot;

    // Offline when the screen opens: the hotspot, at once.
    if (!_autoPicked && started.value == true && site.value != null) {
      _autoPicked = true;
      if (site.value!.wifiUrl == null && hotspot == null) {
        Future.microtask(toggleHotspot);
      }
    }
    return AddNetworkUiState(
      ssid: ssid,
      started: started.value,
      site: site.value,
      adding: adding,
      failed: started.hasError || site.hasError,
      hotspotBusy: _busy,
      hotspotFailed: _hotspotFailed && hotspot == null,
      step:
          _step ??
          (hotspot?.joined ?? false ? HotspotStep.page : HotspotStep.join),
    );
  }

  @override
  Future<void> toggleHotspot() async {
    if (!ref.mounted || _busy) return;
    if (state.adding?.state == AddingState.connecting) return;
    final on = state.hotspot == null;
    _busy = true;
    _step = null;
    ref.invalidateSelf();
    var ok = false;
    try {
      ok = await ref.read(playerBackendProvider).setWifiHotspot(on);
    } on Object catch (e) {
      debugPrint('wifi hotspot on=$on: $e');
    }
    if (!ref.mounted) return;
    _busy = false;
    _hotspotFailed = on && !ok;
    ref.invalidate(wifiInfoProvider);
    ref.invalidate(uploadInfoProvider);
    ref.invalidateSelf();
  }

  @override
  void otherStep() {
    if (state.hotspot == null) return;
    _step = state.step == HotspotStep.join
        ? HotspotStep.page
        : HotspotStep.join;
    ref.invalidateSelf();
  }
}
