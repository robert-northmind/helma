import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/themed_page.dart';
import '../../parent_mode/presentation/pin_pad.dart';
import '../../parent_mode/presentation/pin_view_model.dart';
import '../../time_zone/presentation/time_zone_screen.dart';
import '../../wifi/presentation/wifi_view_model.dart';
import 'welcome_view_model.dart';

/// What a fresh device shows first: a step at a time, A goes on and B goes
/// back. Home, Start and X do nothing until it is done.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(welcomeViewModelProvider);
    final WelcomeActions actions = ref.read(welcomeViewModelProvider.notifier);
    final l10n = context.l10n;
    return ThemedPage(
      quiet: true,
      // Keyed: each step has its own buttons.
      child: KeyedSubtree(
        key: ValueKey(state.step),
        child: switch (state.step) {
          WelcomeStep.language => _Language(state, actions),
          WelcomeStep.look => _Look(state, actions),
          WelcomeStep.pin => PinPad(
            purpose: PinPurpose.unlock,
            title: l10n.parentMode,
            onDone: actions.next,
            onBack: actions.back,
          ),
          WelcomeStep.wifi => _Wifi(state, actions),
          WelcomeStep.timeZone => TimeZonePicker(
            onDone: actions.next,
            onBack: actions.back,
          ),
          WelcomeStep.done => _Done(state, actions),
        },
      ),
    );
  }
}

/// A step's frame: [title] and where in the setup it is, [child], and the
/// buttons' [hints]. [onAction] gets every button.
class _Step extends StatelessWidget {
  const _Step({
    required this.state,
    required this.title,
    required this.onAction,
    required this.hints,
    required this.child,
  });

  final WelcomeUiState state;
  final String title;
  final bool Function(PadAction) onAction;
  final List<(String, String)> hints;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    return PadListener(
      takesEveryButton: true,
      onAction: (a) {
        onAction(a);
        return true;
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title, style: style.screenTitle, maxLines: 1),
                ),
                for (var i = 0; i < state.steps.length; i++)
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(left: 8),
                    decoration: BoxDecoration(
                      color: i == state.index ? style.accent : null,
                      border: Border.all(
                        color: i <= state.index ? style.accent : style.dim,
                        width: 2,
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
            Expanded(child: child),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (final (i, (button, label)) in hints.indexed) ...[
                  if (i > 0) const SizedBox(width: 24),
                  ButtonHint(button: button, label: label),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Up/down pick the language; the screen follows at once.
class _Language extends ConsumerWidget {
  const _Language(this.state, this.actions);
  final WelcomeUiState state;
  final WelcomeActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(currentLanguageProvider);
    final LanguageNotifier languages = ref.read(languageProvider.notifier);
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    return _Step(
      state: state,
      title: l10n.welcomeTitle,
      hints: [('A', l10n.next)],
      onAction: (a) {
        switch (a) {
          case PadAction.up:
            if (current != Language.values.first) languages.cycle(-1);
          case PadAction.down:
            if (current != Language.values.last) languages.cycle(1);
          case PadAction.a:
            actions.next();
          default:
            return false;
        }
        return true;
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.welcomeLanguage, style: style.title),
          const SizedBox(height: 12),
          for (final language in Language.values)
            style.listRow(
              icon: Icons.translate_rounded,
              flag: language,
              label: language.name,
              selected: language == current,
              value: const RowDetail(''),
            ),
        ],
      ),
    );
  }
}

/// Left/right change the look; the screen wears it at once.
class _Look extends ConsumerWidget {
  const _Look(this.state, this.actions);
  final WelcomeUiState state;
  final WelcomeActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(currentLookProvider);
    final LookNotifier looks = ref.read(lookProvider.notifier);
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    return _Step(
      state: state,
      title: l10n.welcomeLook,
      hints: [('A', l10n.next), ('B', l10n.back)],
      onAction: (a) {
        switch (a) {
          case PadAction.left:
            looks.cycle(-1);
          case PadAction.right:
            looks.cycle(1);
          case PadAction.a:
            actions.next();
          case PadAction.b:
            actions.back();
          default:
            return false;
        }
        return true;
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          style.logo(height: 90),
          const SizedBox(height: 20),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.chevron_left_rounded, size: 40, color: style.accent),
              SizedBox(
                width: 260,
                child: Text(
                  look.label(l10n),
                  key: const ValueKey('welcome-look'),
                  style: style.title,
                  textAlign: TextAlign.center,
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 40, color: style.accent),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l10n.welcomeLookNote,
            style: style.body.copyWith(color: style.dim),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Wi-Fi now, or later from Parent mode: A opens the Wi-Fi list (and goes
/// on once Helma is connected), Y leaves it out.
class _Wifi extends ConsumerWidget {
  const _Wifi(this.state, this.actions);
  final WelcomeUiState state;
  final WelcomeActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(wifiInfoProvider).value;
    final network = switch (info) {
      WifiInfo(enabled: true, link: WifiLink.connected, :final network?) =>
        network,
      _ => null,
    };
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    void choose() => context.go(Routes.welcomeWifi);
    return _Step(
      state: state,
      title: l10n.wifi,
      hints: network != null
          ? [('A', l10n.next), ('Y', l10n.chooseNetwork), ('B', l10n.back)]
          : [
              ('A', l10n.chooseNetwork),
              ('Y', l10n.skipForNow),
              ('B', l10n.back),
            ],
      onAction: (a) {
        switch (a) {
          case PadAction.a when network != null:
            actions.next();
          case PadAction.a:
            choose();
          case PadAction.y when network != null:
            choose();
          case PadAction.y:
            actions.next();
          case PadAction.b:
            actions.back();
          default:
            return false;
        }
        return true;
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            network != null ? Icons.wifi_rounded : Icons.wifi_find_rounded,
            size: 72,
            color: network != null ? style.accent : style.dim,
          ),
          const SizedBox(height: 16),
          if (network != null)
            Text(
              l10n.wifiConnectedTo(network),
              key: const ValueKey('welcome-wifi-connected'),
              style: style.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            )
          else
            Text(
              l10n.welcomeWifi,
              style: style.body,
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }
}

/// The end: where the stories and the music come from, then the home
/// screen.
class _Done extends StatelessWidget {
  const _Done(this.state, this.actions);
  final WelcomeUiState state;
  final WelcomeActions actions;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;
    return _Step(
      state: state,
      title: l10n.welcomeDone,
      hints: [('A', l10n.start), ('B', l10n.back)],
      onAction: (a) {
        switch (a) {
          case PadAction.a:
            actions.next();
          case PadAction.b:
            actions.back();
          default:
            return false;
        }
        return true;
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          style.logo(height: 90),
          const SizedBox(height: 24),
          Text(
            l10n.welcomeDoneNote(
              l10n.settings,
              l10n.parentMode,
              l10n.manageLibrary,
            ),
            style: style.body,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
