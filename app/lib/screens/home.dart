import 'package:flutter/material.dart';

import '../app.dart';
import '../ui/input.dart';
import '../ui/theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _tiles = [
    ('Music', Icons.library_music_rounded, Routes.library),
    ('Settings', Icons.settings_rounded, Routes.settings),
  ];
  int _selected = 0;

  bool _onAction(PadAction a) {
    switch (a) {
      case PadAction.left || PadAction.right:
        setState(() => _selected = 1 - _selected);
      case PadAction.a:
        Navigator.of(context).pushNamed(_tiles[_selected].$3);
      case PadAction.home:
        goToLibrary(context);
      default:
        return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PadListener(
      onAction: _onAction,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, (label, icon, _)) in _tiles.indexed) ...[
              if (i > 0) const SizedBox(width: 32),
              _Tile(label: label, icon: icon, selected: i == _selected),
            ],
          ],
        ),
      ),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.icon,
    required this.selected,
  });
  final String label;
  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 240,
    height: 240,
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(
        color: selected ? Palette.accent : Colors.transparent,
        width: 6,
      ),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 110, color: selected ? Palette.accent : Palette.dim),
        const SizedBox(height: 12),
        Text(label, style: Theme.of(context).textTheme.headlineMedium),
      ],
    ),
  );
}
