import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/models.dart';
import '../../library/domain/shelf.dart';

/// Where a saved item goes on its shelf.
sealed class SeriesChoice extends Equatable {
  const SeriesChoice();

  /// The series' name for the service; null: none.
  String? get name;

  @override
  List<Object?> get props => [runtimeType, name];
}

/// On its own.
class NoSeries extends SeriesChoice {
  const NoSeries();
  @override
  String? get name => null;
}

/// Into a series that is on the shelf.
class ExistingSeries extends SeriesChoice {
  const ExistingSeries(this.name);
  @override
  final String name;
}

/// Into a new series, named after the artist.
class NewSeries extends SeriesChoice {
  const NewSeries(this.name);
  @override
  final String name;
}

enum SaveStep {
  /// Stories or Music.
  kind,

  /// No series, one of the shelf's, or a new one.
  series,
  saving,
  failed,

  /// Saved: the screen closes.
  done,
}

class SaveSpotifyUiState extends Equatable {
  const SaveSpotifyUiState({
    required this.title,
    this.step = SaveStep.kind,
    this.kind = ItemKind.album,
    this.selected = 0,
    this.series = const [NoSeries()],
    this.error,
  });

  /// What is being saved: the album's name.
  final String title;
  final SaveStep step;

  /// The shelf picked (while [SaveStep.kind]: the one selected).
  final ItemKind kind;

  /// The selected row of [series].
  final int selected;

  /// The rows of [SaveStep.series], for [kind].
  final List<SeriesChoice> series;

  /// Why it [SaveStep.failed].
  final SpotifySaveError? error;

  /// The two shelves, in the order of the home screen.
  static const kinds = [ItemKind.audiobook, ItemKind.album];

  SaveSpotifyUiState _with({
    SaveStep? step,
    ItemKind? kind,
    int? selected,
    List<SeriesChoice>? series,
    SpotifySaveError? error,
  }) => SaveSpotifyUiState(
    title: title,
    step: step ?? this.step,
    kind: kind ?? this.kind,
    selected: selected ?? this.selected,
    series: series ?? this.series,
    error: error,
  );

  @override
  List<Object?> get props => [title, step, kind, selected, series, error];
}

abstract interface class SaveSpotifyActions {
  /// Up (-1) or down (+1).
  void moveSelection(int delta);

  /// A: the next step, save, or try again.
  void confirm();

  /// B: a step back. False when there is none: the screen closes.
  bool back();
}

final saveSpotifyViewModelProvider =
    NotifierProvider.autoDispose<SaveSpotifyViewModel, SaveSpotifyUiState>(
      SaveSpotifyViewModel.new,
    );

/// Saving what Spotify plays (a phone started it on the device): first the
/// shelf, then the series, then the save itself, which takes a few seconds.
class SaveSpotifyViewModel extends Notifier<SaveSpotifyUiState>
    implements SaveSpotifyActions {
  /// The track's artist: the name a new series gets.
  var _artist = '';

  @override
  SaveSpotifyUiState build() {
    // Read once: while saving, Spotify reports nothing playing.
    final playing = ref.read(spotifyProvider).value?.playing;
    if (playing == null || playing.itemId != null || !playing.saveable) {
      return SaveSpotifyUiState(
        title: playing?.title ?? '',
        step: SaveStep.failed,
        error: SpotifySaveError.nothingPlaying,
      );
    }
    _artist = playing.artist.trim();
    return SaveSpotifyUiState(title: playing.title, kind: playing.kind);
  }

  /// No series, the [kind]'s series by name, and a new one named after the
  /// artist unless there is one already.
  List<SeriesChoice> _choices(ItemKind kind) {
    final library = ref.read(libraryProvider).value ?? const Library();
    final names = {
      for (final s in library.series)
        if (s.kind == kind) s.name,
      for (final i in library.items)
        if (i.kind == kind) ?i.series,
    }.toList()..sort(naturalCompare);
    final known = names.any((n) => _same(n, _artist));
    return [
      const NoSeries(),
      for (final n in names) ExistingSeries(n),
      if (_artist.isNotEmpty && !known) NewSeries(_artist),
    ];
  }

  static bool _same(String a, String b) => a.toLowerCase() == b.toLowerCase();

  @override
  void moveSelection(int delta) {
    switch (state.step) {
      case SaveStep.kind:
        final kinds = SaveSpotifyUiState.kinds;
        final i = (kinds.indexOf(state.kind) + delta).clamp(
          0,
          kinds.length - 1,
        );
        state = state._with(kind: kinds[i]);
      case SaveStep.series:
        state = state._with(
          selected: (state.selected + delta).clamp(0, state.series.length - 1),
        );
      default:
    }
  }

  @override
  void confirm() {
    switch (state.step) {
      case SaveStep.kind:
        final series = _choices(state.kind);
        // The artist's own series, if the shelf has it.
        final own = series.indexWhere(
          (c) => c is ExistingSeries && _same(c.name, _artist),
        );
        state = state._with(
          step: SaveStep.series,
          series: series,
          selected: own < 0 ? 0 : own,
        );
      case SaveStep.series:
        _save();
      case SaveStep.failed when state.error == SpotifySaveError.failed:
        state = state._with(step: SaveStep.series);
      default:
    }
  }

  @override
  bool back() {
    switch (state.step) {
      case SaveStep.series:
        state = state._with(step: SaveStep.kind);
        return true;
      case SaveStep.saving:
        return true; // can't be stopped
      default:
        return false;
    }
  }

  Future<void> _save() async {
    final choice = state.series[state.selected];
    state = state._with(step: SaveStep.saving);
    try {
      await ref
          .read(playerBackendProvider)
          .saveSpotify(kind: state.kind, series: choice.name);
      if (ref.mounted) state = state._with(step: SaveStep.done);
    } on SpotifySaveException catch (e) {
      if (ref.mounted) {
        state = state._with(step: SaveStep.failed, error: e.error);
      }
    } on Object {
      if (ref.mounted) {
        state = state._with(
          step: SaveStep.failed,
          error: SpotifySaveError.failed,
        );
      }
    }
  }
}
