import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../../core/backend/upload_site.dart';
import 'wifi_view_model.dart';

class AddNetworkUiState extends Equatable {
  const AddNetworkUiState({
    required this.ssid,
    this.started,
    this.site,
    this.adding,
    this.failed = false,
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

  @override
  List<Object?> get props => [ssid, started, site, adding, failed];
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
/// typed. The service joins and says how it went.
class AddNetworkViewModel extends Notifier<AddNetworkUiState> {
  AddNetworkViewModel(this.ssid);
  final String ssid;

  @override
  AddNetworkUiState build() {
    ref.watch(uploadSiteOpenProvider);
    final started = ref.watch(_startedProvider(ssid));
    final site = ref.watch(uploadInfoProvider);
    final adding = ref.watch(wifiInfoProvider).value?.adding;
    return AddNetworkUiState(
      ssid: ssid,
      started: started.value,
      site: site.value,
      adding: adding?.ssid == ssid ? adding : null,
      failed: started.hasError || site.hasError,
    );
  }
}
