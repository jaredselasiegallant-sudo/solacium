import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

/// How this copy of YourFlix was installed, which decides how it gets updated.
enum InstallKind {
  /// The .deb, with the YourFlix APT repository set up: updates come through apt.
  apt,

  /// The .deb without the repository: download the new .deb.
  deb,

  /// The tarball's install.sh or install-local.sh, in the home folder.
  home,

  /// The AppImage, which is a single file to replace.
  appImage,

  /// The Windows installer's copy.
  windowsSetup,

  /// Anything else, such as the Windows zip or `flutter run`.
  other,
}

/// Checks GitHub for a newer release. Only the version number is compared; nothing
/// is downloaded or installed.
class Updates {
  /// The running version, compiled in by the build scripts with --dart-define=APP_VERSION.
  /// Empty in development builds, which never check.
  static const currentVersion = String.fromEnvironment('APP_VERSION');

  static const releasesPage = 'https://github.com/jaredselasiegallant-sudo/solacium/releases';
  static const _latestApi = 'https://api.github.com/repos/jaredselasiegallant-sudo/solacium/releases/latest';
  static const aptSourceFile = '/etc/apt/sources.list.d/yourflix.sources';

  static String releasePage(String version) => '$releasesPage/tag/v$version';

  static InstallKind get installKind {
    final exe = Platform.resolvedExecutable;
    if (Platform.isWindows) {
      // Inno Setup leaves its uninstaller next to the app.
      final uninstaller = File(p.join(p.dirname(exe), 'unins000.exe'));
      return uninstaller.existsSync() ? InstallKind.windowsSetup : InstallKind.other;
    }
    if (exe.startsWith('/opt/yourflix/')) {
      return File(aptSourceFile).existsSync() ? InstallKind.apt : InstallKind.deb;
    }
    // The AppImage runtime sets both. Another AppImage that starts YourFlix passes
    // them on too, so check that this copy runs from inside it.
    final appDir = Platform.environment['APPDIR'];
    if (Platform.environment.containsKey('APPIMAGE') && appDir != null && p.isWithin(appDir, exe)) {
      return InstallKind.appImage;
    }
    final home = Platform.environment['HOME'];
    if (home != null && exe.startsWith('$home/.local/opt/yourflix/')) return InstallKind.home;
    return InstallKind.other;
  }

  /// The latest published version on GitHub, like "0.1.3". Null if GitHub can't be
  /// reached or answers with something unexpected.
  static Future<String?> latestVersion() async {
    try {
      final res = await http.get(Uri.parse(_latestApi), headers: {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'Solacium/$currentVersion',
      }).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final tag = (jsonDecode(res.body) as Map<String, dynamic>)['tag_name'] as String?;
      final v = tag?.replaceFirst(RegExp('^v'), '');
      return (v != null && _parts(v) != null) ? v : null;
    } catch (e) {
      debugPrint('Update check failed: ${e.runtimeType}');
      return null;
    }
  }

  static List<int>? _parts(String v) {
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(v.trim());
    return m == null ? null : [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
  }

  /// True if [candidate] is a later version than [current]. Unparseable versions never are.
  static bool isNewer(String candidate, String current) {
    final a = _parts(candidate), b = _parts(current);
    if (a == null || b == null) return false;
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }
}
