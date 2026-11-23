import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(
  const MaterialApp(debugShowCheckedModeBanner: false, home: DisplayProbe()),
);

/// Diagnostic only: keys do not control audio or the device power circuit.
class DisplayProbe extends StatefulWidget {
  const DisplayProbe({super.key});
  @override
  State<DisplayProbe> createState() => _DisplayProbeState();
}

class _DisplayProbeState extends State<DisplayProbe> {
  int selection = 0;
  bool playing = false;
  String lastKey = 'No key yet';
  final focus = FocusNode();

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    setState(() {
      lastKey = event.logicalKey.keyLabel;
      if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
        selection = (selection + 1) % 3;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
        selection = (selection + 2) % 3;
      } else if (event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.keyA) {
        playing = !playing;
      }
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff152820),
    body: Focus(
      focusNode: focus,
      autofocus: true,
      onKeyEvent: onKey,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white, width: 2),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'TOP LEFT - GPi display probe',
              style: TextStyle(color: Colors.white, fontSize: 22),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                children: [
                  for (int i = 0; i < 3; i++)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: [Colors.red, Colors.green, Colors.blue][i],
                          border: Border.all(
                            color: selection == i
                                ? Colors.white
                                : Colors.transparent,
                            width: 6,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          ['RED', 'GREEN', 'BLUE'][i],
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Card ${selection + 1} · ${playing ? 'Playing' : 'Paused'}',
              style: const TextStyle(color: Colors.white, fontSize: 22),
            ),
            Text(
              'Last key: $lastKey',
              maxLines: 1,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            const Text(
              'Left/Right select - A/Enter toggles - BOTTOM RIGHT',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
      ),
    ),
  );
}
