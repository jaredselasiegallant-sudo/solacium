import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'core/library.dart';
import 'dev/smoke.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';
import 'ui/welcome_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final library = Library();
  await library.load();
  runApp(SolaciumApp(library: library));
  // Pick up files added or removed since last run.
  if (library.config.libraries.isNotEmpty) library.scan();
  library.checkForUpdates();
  SmokeRunner.run(library);
}

class SolaciumApp extends StatefulWidget {
  final Library library;
  const SolaciumApp({super.key, required this.library});

  @override
  State<SolaciumApp> createState() => _SolaciumAppState();
}

class _SolaciumAppState extends State<SolaciumApp> {
  late bool _showWelcome = !widget.library.config.hasTmdbKey && widget.library.config.libraries.isEmpty;

  @override
  Widget build(BuildContext context) {
    return LibraryScope(
      library: widget.library,
      child: MaterialApp(
        navigatorKey: SmokeRunner.navigatorKey,
        builder: (context, child) => RepaintBoundary(key: SmokeRunner.boundaryKey, child: child),
        title: 'Solacium',
        debugShowCheckedModeBanner: false,
        theme: YF.theme(),
        home: _showWelcome ? WelcomePage(onDone: () => setState(() => _showWelcome = false)) : const HomePage(),
      ),
    );
  }
}
