import 'package:flutter/material.dart';

import '../app.dart';
import '../ui/theme.dart';

/// Shown while the library loads. Never starts playback.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.minTime});
  final Duration minTime;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final scope = AppScope.of(context);
    final library = scope.backend.library();
    await Future.wait([library, Future<void>.delayed(widget.minTime)]);
    scope.library.value = await library;
    if (mounted) Navigator.of(context).pushReplacementNamed(Routes.home);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.headphones_rounded,
            size: 120,
            color: Palette.accent,
          ),
          const SizedBox(height: 16),
          Text('GPi Player', style: Theme.of(context).textTheme.headlineMedium),
        ],
      ),
    ),
  );
}
