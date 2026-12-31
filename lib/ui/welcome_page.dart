import 'package:flutter/material.dart';

import 'settings_page.dart';
import 'theme.dart';

/// First run in a build without a built-in TMDB key: walks the user through getting their own.
/// Can be skipped; the library then shows file names only, and the home screen keeps a reminder.
class WelcomePage extends StatelessWidget {
  final VoidCallback onDone;
  const WelcomePage({super.key, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-0.6, -0.8),
            radius: 1.4,
            colors: [Color(0xFF3A1418), YF.background],
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('SOLACIUM',
                    style: TextStyle(color: YF.accent, fontSize: 44, fontWeight: FontWeight.w900, letterSpacing: 2)),
                const SizedBox(height: 12),
                const Text('Your movies. Your shows. Beautifully organised.',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                const Text('No server, no account. Everything stays on this computer.',
                    style: TextStyle(color: YF.textDim, fontSize: 16)),
                const SizedBox(height: 40),
                const Text('Connect TMDB for posters and details',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                const Text(
                  'Solacium gets posters, summaries, cast and ratings from TMDB, a free community movie database. '
                  'It needs a free API key, which takes about five minutes to get:',
                  style: TextStyle(color: YF.textDim, height: 1.5),
                ),
                const SizedBox(height: 18),
                const TmdbKeyGuide(),
                const SizedBox(height: 6),
                TmdbKeyForm(onSaved: onDone),
                const SizedBox(height: 28),
                TextButton(
                  onPressed: onDone,
                  child: const Text('Skip for now (show file names only)'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
