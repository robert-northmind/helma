import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../../core/input/hold_repeat.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/themed_page.dart';
import 'time_zone_view_model.dart';

/// Parent mode → Time zone.
class TimeZoneScreen extends StatelessWidget {
  const TimeZoneScreen({super.key});

  @override
  Widget build(BuildContext context) => ThemedPage(
    quiet: true,
    child: TimeZonePicker(
      onDone: () => goBack(context),
      onBack: () => goBack(context),
      onHome: () => goToLibrary(context),
    ),
  );
}

/// A list of cities, each with its time now: up/down pick one (left/right
/// go a screenful; held, they go on; the list goes round), A makes it the clock's time zone and calls [onDone], B
/// calls [onBack]. Without [onHome] the other buttons do nothing (the
/// first-start setup).
class TimeZonePicker extends ConsumerStatefulWidget {
  const TimeZonePicker({
    super.key,
    required this.onDone,
    required this.onBack,
    this.onHome,
  });

  final VoidCallback onDone;
  final VoidCallback onBack;
  final VoidCallback? onHome;

  /// Rows that left/right jump.
  static const page = 5;

  @override
  ConsumerState<TimeZonePicker> createState() => _TimeZonePickerState();
}

class _TimeZonePickerState extends ConsumerState<TimeZonePicker> {
  final _rows = <int, GlobalKey>{};
  late final _hold = HoldRepeat(
    stillMine: () => ModalRoute.of(context)?.isCurrent ?? true,
  );

  @override
  void dispose() {
    _hold.cancel();
    super.dispose();
  }

  void _reveal(int index, {bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _rows[index]?.currentContext;
      if (row == null || !mounted) return;
      Scrollable.ensureVisible(
        row,
        alignment: 0.5,
        duration: jump ? Duration.zero : const Duration(milliseconds: 120),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(timeZoneViewModelProvider);
    final TimeZoneActions actions = ref.read(
      timeZoneViewModelProvider.notifier,
    );
    ref.listen(timeZoneViewModelProvider, (before, next) {
      if (before?.selected != next.selected || before?.loaded != next.loaded) {
        _reveal(next.selected, jump: before?.loaded != next.loaded);
      }
    });
    // The cities' times are only right once the clock is.
    final clockSet = ref.watch(deviceStatusProvider.select((s) => s.clockSet));
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;

    bool onAction(PadAction a) {
      switch (a) {
        // Held, they go on.
        case PadAction.up:
          _hold.press(a, () => actions.moveSelection(-1));
        case PadAction.down:
          _hold.press(a, () => actions.moveSelection(1));
        case PadAction.left:
          _hold.press(a, () => actions.moveSelection(-TimeZonePicker.page));
        case PadAction.right:
          _hold.press(a, () => actions.moveSelection(TimeZonePicker.page));
        case PadAction.a:
          actions.confirm().then((ok) {
            if (ok && mounted) widget.onDone();
          });
        case PadAction.b:
          widget.onBack();
        case PadAction.home when widget.onHome != null:
          widget.onHome!();
        default:
          return widget.onHome == null;
      }
      return true;
    }

    return PadListener(
      takesEveryButton: widget.onHome == null,
      onAction: onAction,
      onRelease: _hold.release,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.timeZone, style: style.screenTitle),
            const SizedBox(height: 4),
            Text(
              state.failed ? l10n.somethingWentWrong : l10n.timeZoneNote,
              key: const ValueKey('time-zone-note'),
              style: style.body.copyWith(
                color: state.failed ? style.accent : style.dim,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, zone) in state.zones.indexed)
                      KeyedSubtree(
                        key: _rows.putIfAbsent(i, GlobalKey.new),
                        child: style.listRow(
                          icon: Icons.schedule_rounded,
                          label: zone.city,
                          selected: i == state.selected,
                          value: RowDetail(_detail(zone, clockSet)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Icon(Icons.swap_horiz_rounded, color: style.text, size: 26),
                const SizedBox(width: 6),
                Text(l10n.jump, style: style.body),
                const SizedBox(width: 24),
                ButtonHint(button: 'A', label: l10n.ok),
                const SizedBox(width: 24),
                ButtonHint(button: 'B', label: l10n.back),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// "14:05 · UTC+1": the time there now, which is what a parent checks
  /// against their phone.
  static String _detail(TimeZoneChoice zone, bool clockSet) {
    if (!clockSet) return zone.label;
    final t = DateTime.now().toUtc().add(Duration(minutes: zone.offset));
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)} · ${zone.label}';
  }
}
