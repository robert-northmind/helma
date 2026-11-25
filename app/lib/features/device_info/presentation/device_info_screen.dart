import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import 'device_info_view_model.dart';

/// For a parent: free space, temperature, power and the like, read again
/// every few seconds. Nothing to pick; up/down scroll. Values a parent
/// should see to (too hot, weak power, nearly full) are marked.
class DeviceInfoScreen extends ConsumerStatefulWidget {
  const DeviceInfoScreen({super.key});

  @override
  ConsumerState<DeviceInfoScreen> createState() => _DeviceInfoScreenState();
}

class _DeviceInfoScreenState extends ConsumerState<DeviceInfoScreen> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    _scroll.animateTo(
      (p.pixels + delta).clamp(p.minScrollExtent, p.maxScrollExtent),
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deviceInfoViewModelProvider);
    final items = ref.watch(libraryProvider.select((l) => l.value?.items));
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up:
          _scrollBy(-_step);
        case PadAction.down:
          _scrollBy(_step);
        case PadAction.b:
          goBack(context);
        case PadAction.home:
          goToLibrary(context);
        default:
          return false;
      }
      return true;
    }

    final facts = deviceFacts(
      state.info ?? const DeviceInfo(),
      items,
      l10n,
      Localizations.localeOf(context).toString(),
    );
    return ThemedPage(
      quiet: true,
      child: PadListener(
        onAction: onAction,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.deviceInfo, style: style.screenTitle),
              const SizedBox(height: 12),
              Expanded(
                child: state.info == null
                    ? state.failed
                          ? Center(
                              child: Text(
                                l10n.somethingWentWrong,
                                style: style.title,
                                textAlign: TextAlign.center,
                              ),
                            )
                          : const SizedBox()
                    : SingleChildScrollView(
                        controller: _scroll,
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final f in facts)
                              style.listRow(
                                icon: f.icon,
                                label: f.label,
                                selected: false,
                                value: RowDetail(f.value, warn: f.warn),
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// About one row.
  static const _step = 60.0;
}

/// A row of Device info.
typedef DeviceFact = ({IconData icon, String label, String value, bool warn});

/// Hot enough to matter: the Pi Zero 2 W slows down from 80 °C.
const hotCelsius = 75.0;

/// Low on space for more stories and music.
const lowSpaceBytes = 1000000000;

/// The rows, what a parent most likely looks for first. A value that
/// couldn't be read is a dash. [items]: the library, null until loaded.
@visibleForTesting
List<DeviceFact> deviceFacts(
  DeviceInfo info,
  List<LibraryItem>? items,
  AppLocalizations l10n,
  String locale,
) {
  const none = '–';
  final whole = NumberFormat.decimalPattern(locale);
  final tenths = NumberFormat('0.0', locale);
  String bytes(int b) => b >= 1e9
      ? '${tenths.format(b / 1e9)} GB'
      : '${whole.format((b / 1e6).round())} MB';
  String of(int? free, int? total) => free == null || total == null
      ? none
      : l10n.amountOf(bytes(free), bytes(total));
  int count(ItemKind kind) => items!.where((i) => i.kind == kind).length;
  final temperature = info.temperature;
  final storageFree = info.storageFree;
  DeviceFact fact(
    IconData icon,
    String label,
    String value, [
    bool warn = false,
  ]) => (icon: icon, label: label, value: value, warn: warn);
  return [
    fact(
      Icons.sd_storage_rounded,
      l10n.freeSpace,
      of(storageFree, info.storageTotal),
      storageFree != null && storageFree < lowSpaceBytes,
    ),
    fact(
      Icons.thermostat_rounded,
      l10n.temperature,
      temperature == null ? none : '${tenths.format(temperature)} °C',
      temperature != null && temperature >= hotCelsius,
    ),
    fact(Icons.bolt_rounded, l10n.power, switch (info.power) {
      null => none,
      PowerState.ok => l10n.powerOk,
      PowerState.low => l10n.powerLow,
      PowerState.wasLow => l10n.powerWasLow,
    }, info.power == PowerState.low || info.power == PowerState.wasLow),
    fact(Icons.wifi_rounded, l10n.wifi, switch (info.wifiConnected) {
      false => l10n.notConnected,
      true => info.wifi ?? none,
      null => none, // the service couldn't tell
    }),
    fact(Icons.lan_rounded, l10n.ipAddress, info.address ?? none),
    fact(
      Icons.library_music_rounded,
      l10n.library,
      items == null
          ? none
          : '${l10n.storyCount(count(ItemKind.audiobook))} · '
                '${l10n.albumCount(count(ItemKind.album))}',
    ),
    fact(
      Icons.memory_rounded,
      l10n.freeMemory,
      of(info.memoryFree, info.memoryTotal),
    ),
    fact(
      Icons.schedule_rounded,
      l10n.runningFor,
      info.uptime == null ? none : _uptime(info.uptime!, l10n),
    ),
    fact(
      Icons.system_update_rounded,
      l10n.version,
      info.version == null ? none : _version(info.version!),
    ),
  ];
}

String _uptime(Duration d, AppLocalizations l10n) => d.inDays > 0
    ? l10n.uptimeDays(d.inDays, d.inHours % 24)
    : d.inHours > 0
    ? l10n.uptimeHours(d.inHours, d.inMinutes % 60)
    : l10n.uptimeMinutes(d.inMinutes);

/// `20261125-111327-2da53d2` (deploy.sh's names) as `2026-11-25 · 2da53d2`;
/// anything else as it is.
String _version(String release) {
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})-\d{6}-([0-9a-f]+)(-dirty)?$')
      .firstMatch(release);
  if (m == null) return release;
  return '${m[1]}-${m[2]}-${m[3]} · ${m[4]}${m[5] ?? ''}';
}
