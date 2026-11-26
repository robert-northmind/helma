import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/models.dart';
import '../../../core/input/pad_listener.dart';
import '../../../core/l10n/language.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/button_hint.dart';
import '../../../core/widgets/scrolling_text.dart';
import '../../../core/widgets/themed_page.dart';
import '../../../l10n/app_localizations.dart';
import 'save_spotify_view_model.dart';

/// Saves what Spotify plays, opened with Y from now playing. Two lists in
/// turn: Stories or Music, then no series, one of that shelf's, or a new
/// one named after the artist. Up/down pick, A goes on (the second time:
/// saves), B goes a step back. Saving takes a few seconds; the screen then
/// closes, back to now playing.
class SaveSpotifyScreen extends ConsumerStatefulWidget {
  const SaveSpotifyScreen({super.key});

  @override
  ConsumerState<SaveSpotifyScreen> createState() => _SaveSpotifyScreenState();
}

class _SaveSpotifyScreenState extends ConsumerState<SaveSpotifyScreen> {
  final _rows = <int, GlobalKey>{};

  void _reveal(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _rows[index]?.currentContext;
      if (row == null || !mounted) return;
      Scrollable.ensureVisible(
        row,
        alignment: 0.5,
        duration: const Duration(milliseconds: 120),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(saveSpotifyViewModelProvider);
    final SaveSpotifyActions actions = ref.read(
      saveSpotifyViewModelProvider.notifier,
    );
    ref.listen(saveSpotifyViewModelProvider, (before, now) {
      if (now.step == SaveStep.done && before?.step != SaveStep.done) {
        goBack(context);
      } else if (now.step == SaveStep.series) {
        _reveal(now.selected);
      }
    });
    final style = HelmaStyle.of(context);
    final l10n = context.l10n;

    bool onAction(PadAction a) {
      switch (a) {
        case PadAction.up:
          actions.moveSelection(-1);
        case PadAction.down:
          actions.moveSelection(1);
        case PadAction.a:
          actions.confirm();
        case PadAction.b:
          if (!actions.back()) goBack(context);
        case PadAction.home when state.step != SaveStep.saving:
          goToLibrary(context);
        default:
          // Also X: now playing is right under this screen.
          return a == PadAction.x || a == PadAction.home;
      }
      return true;
    }

    return ThemedPage(
      quiet: true,
      child: PadListener(
        onAction: onAction,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
          child: switch (state.step) {
            SaveStep.kind || SaveStep.series => _choose(state, style, l10n),
            SaveStep.saving || SaveStep.done => _message(
              style,
              title: l10n.saving,
              note: l10n.savingNote,
            ),
            SaveStep.failed => _message(
              style,
              title: switch (state.error) {
                SpotifySaveError.unavailable => l10n.spotifyUnavailable,
                SpotifySaveError.nothingPlaying => l10n.spotifyStopped,
                _ => l10n.saveFailed,
              },
              hints: [
                if (state.error == SpotifySaveError.failed)
                  ButtonHint(button: 'A', label: l10n.tryAgain),
                ButtonHint(button: 'B', label: l10n.back),
              ],
            ),
          },
        ),
      ),
    );
  }

  Widget _choose(
    SaveSpotifyUiState state,
    HelmaStyle style,
    AppLocalizations l10n,
  ) {
    final kinds = state.step == SaveStep.kind;
    final story = state.kind == ItemKind.audiobook;
    final rows = kinds
        ? [
            for (final kind in SaveSpotifyUiState.kinds)
              style.listRow(
                icon: kind == ItemKind.audiobook
                    ? Icons.auto_stories_rounded
                    : Icons.music_note_rounded,
                label: kind == ItemKind.audiobook ? l10n.stories : l10n.music,
                selected: kind == state.kind,
                value: const RowOpens(),
              ),
          ]
        : [
            for (final (i, choice) in state.series.indexed)
              KeyedSubtree(
                key: _rows.putIfAbsent(i, GlobalKey.new),
                child: style.listRow(
                  icon: switch (choice) {
                    NoSeries() =>
                      story ? Icons.auto_stories_rounded : Icons.album_rounded,
                    ExistingSeries() => Icons.filter_none_rounded,
                    NewSeries() => Icons.add_rounded,
                  },
                  label: switch (choice) {
                    NoSeries() => l10n.noSeries,
                    ExistingSeries(:final name) => name,
                    NewSeries(:final name) => l10n.newSeries(name),
                  },
                  selected: i == state.selected,
                  value: const RowDetail(''),
                ),
              ),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          kinds ? l10n.saveWhere : l10n.saveWhichSeries,
          style: style.screenTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        // What is being saved, and once picked, onto which shelf.
        ScrollingText(
          kinds
              ? state.title
              : '${story ? l10n.stories : l10n.music} · ${state.title}',
          style: style.body.copyWith(color: style.dim),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ButtonHint(button: 'A', label: kinds ? l10n.next : l10n.save),
            const SizedBox(width: 20),
            ButtonHint(button: 'B', label: l10n.back),
          ],
        ),
      ],
    );
  }

  Widget _message(
    HelmaStyle style, {
    required String title,
    String? note,
    List<Widget> hints = const [],
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(title, style: style.title, textAlign: TextAlign.center),
            if (note != null) ...[
              const SizedBox(height: 10),
              Text(note, style: style.body, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        spacing: 20,
        children: hints,
      ),
    ],
  );
}
