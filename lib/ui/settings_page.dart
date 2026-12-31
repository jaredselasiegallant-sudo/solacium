import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../core/metadata_source.dart';
import '../core/models.dart';
import '../core/omdb.dart';
import '../core/paths.dart';
import '../core/storage.dart';
import '../core/tmdb.dart';
import '../core/updates.dart';
import 'home_page.dart';
import 'theme.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings'), backgroundColor: YF.background),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const _Section('Libraries'),
            const Text('Folders Solacium scans for movies and TV shows.', style: TextStyle(color: YF.textDim)),
            const SizedBox(height: 12),
            for (final dir in lib.config.libraries)
              Card(
                color: YF.surface,
                child: ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(dir),
                  trailing: IconButton(
                    tooltip: 'Remove library',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _confirmRemove(context, dir),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 12, children: [
              FilledButton.icon(
                onPressed: () => pickLibraryFolder(context),
                icon: const Icon(Icons.create_new_folder_outlined),
                label: const Text('Add folder'),
              ),
              OutlinedButton.icon(
                onPressed: lib.scanning ? null : lib.scan,
                icon: const Icon(Icons.refresh),
                label: Text(lib.scanning ? 'Scanning…' : 'Rescan'),
              ),
              OutlinedButton.icon(
                onPressed: lib.source == null ? null : lib.refreshMetadata,
                icon: const Icon(Icons.cloud_download_outlined),
                label: const Text('Refresh all details'),
              ),
            ]),
            if (lib.status.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(lib.status, style: const TextStyle(color: YF.textDim)),
            ],
            const SizedBox(height: 36),
            const _Section('Movie and TV details'),
            const SourcePicker(),
            const SizedBox(height: 20),
            const LanguagePicker(),
            const SizedBox(height: 36),
            const _Section('TMDB'),
            const TmdbStatus(),
            const SizedBox(height: 14),
            const TmdbKeyForm(),
            if (AppConfig.hasBuiltInTmdbKey)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: const ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: EdgeInsets.only(bottom: 8),
                  title: Text('How to get your own key', style: TextStyle(fontSize: 15)),
                  children: [TmdbKeyGuide()],
                ),
              )
            else ...[
              const SizedBox(height: 16),
              const TmdbKeyGuide(),
            ],
            const SizedBox(height: 36),
            const _Section('IMDb'),
            const ImdbStatus(),
            const SizedBox(height: 14),
            const OmdbKeyForm(),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                initiallyExpanded: !lib.config.hasOmdbKey,
                title: const Text('How to get an IMDb key', style: TextStyle(fontSize: 15)),
                children: const [OmdbKeyGuide()],
              ),
            ),
            const SizedBox(height: 36),
            const _Section('Subtitles'),
            Align(
              alignment: Alignment.centerLeft,
              child: DropdownMenu<String>(
                label: const Text('Preferred subtitle language'),
                width: 320,
                enableSearch: false,
                requestFocusOnTap: false,
                initialSelection: lib.config.subtitleLanguage,
                dropdownMenuEntries: [
                  for (final entry in subtitleLanguages.entries)
                    DropdownMenuEntry(value: entry.key, label: entry.value),
                ],
                onSelected: (value) async {
                  if (value == null) return;
                  lib.config.subtitleLanguage = value;
                  await lib.config.save();
                },
              ),
            ),
            const SizedBox(height: 8),
            const Text('Applies when you open a video with language-tagged subtitle tracks.',
                style: TextStyle(color: YF.textDim)),
            const SizedBox(height: 24),
            const _Section('Storage'),
            const StorageSection(),
            const SizedBox(height: 36),
            const _Section('Updates'),
            const UpdatesSection(),
            const SizedBox(height: 36),
            const _Section('About'),
            const AboutSection(),
          ]),
        ),
      ),
    );
  }

  Future<void> _confirmRemove(BuildContext context, String dir) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove library?'),
        content: Text('$dir will no longer appear in Solacium. Your files are not touched.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true && context.mounted) await LibraryScope.read(context).removeLibrary(dir);
  }
}

class _Section extends StatelessWidget {
  final String title;
  const _Section(this.title);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      );
}

/// One line saying which TMDB key is in use, or that there is none.
class TmdbStatus extends StatelessWidget {
  const TmdbStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final c = lib.config;
    final (IconData icon, Color color, String text) = switch (()) {
      _ when lib.tmdbKeyRejected && c.usingBuiltInTmdbKey => (
        Icons.error_outline,
        YF.accent,
        "Solacium's built-in key stopped working. Add your own free key below to keep getting posters and details.",
      ),
      _ when lib.tmdbKeyRejected => (
        Icons.error_outline,
        YF.accent,
        'TMDB rejected your key. Check it on your TMDB account page and paste it again.',
      ),
      _ when c.effectiveSource == MetaSource.imdb => (
        Icons.check_circle,
        Colors.greenAccent,
        c.usingBuiltInTmdbKey
            ? "IMDb is your source right now. Solacium's built-in TMDB key is ready if you switch back."
            : 'IMDb is your source right now. Your TMDB key is ready if you switch back.',
      ),
      _ when c.usingBuiltInTmdbKey => (
        Icons.check_circle,
        Colors.greenAccent,
        "Posters, summaries, cast and ratings come from TMDB, using Solacium's built-in key. "
            'You can use your own key instead if you prefer.',
      ),
      _ when c.hasOwnTmdbKey => (Icons.check_circle, Colors.greenAccent, 'Using your own TMDB key.'),
      _ => (
        Icons.info_outline,
        YF.textDim,
        'Posters, summaries, cast and ratings come from TMDB, which needs a free API key. '
            'Without one, Solacium shows file names only.',
      ),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(color: YF.textDim, height: 1.5)),
        ),
      ],
    );
  }
}

/// Step-by-step instructions for getting a TMDB key, with links.
class TmdbKeyGuide extends StatelessWidget {
  const TmdbKeyGuide({super.key});

  static Widget _link(String text, String url) => InkWell(
    onTap: () => launchUrl(Uri.parse(url)),
    child: Text(
      text,
      style: const TextStyle(color: YF.accent, decoration: TextDecoration.underline, decorationColor: YF.accent),
    ),
  );

  static Widget _step(int n, List<InlineSpan> spans) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: YF.surfaceHigh, shape: BoxShape.circle),
          child: Text('$n', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text.rich(
              TextSpan(children: spans),
              style: const TextStyle(color: YF.textDim, height: 1.5),
            ),
          ),
        ),
      ],
    ),
  );

  static InlineSpan _w(Widget w) =>
      WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: w);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _step(1, [
          const TextSpan(text: 'Create a free account at '),
          _w(_link('themoviedb.org', 'https://www.themoviedb.org/signup')),
          const TextSpan(text: ' and confirm your email address.'),
        ]),
        _step(2, [
          const TextSpan(text: 'Open your account\'s '),
          _w(_link('Settings → API', 'https://www.themoviedb.org/settings/api')),
          const TextSpan(
            text:
                ' page and request an API key. The form asks a few questions about how you will use it; '
                'personal, non-commercial use is free.',
          ),
        ]),
        _step(3, [
          const TextSpan(text: 'Copy the '),
          const TextSpan(
            text: 'API Key',
            style: TextStyle(fontWeight: FontWeight.w600, color: YF.text),
          ),
          const TextSpan(text: ' (or the longer '),
          const TextSpan(
            text: 'API Read Access Token',
            style: TextStyle(fontWeight: FontWeight.w600, color: YF.text),
          ),
          const TextSpan(text: ') and paste it into the box, then choose Test & Save.'),
        ]),
      ],
    );
  }
}

/// TMDB or IMDb as the source of titles, posters and details.
class SourcePicker extends StatelessWidget {
  const SourcePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final c = lib.config;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text(
        'Where Solacium gets titles, posters, summaries and ratings. TMDB has the most: backdrops, cast photos '
        'and episode thumbnails too. IMDb gives you IMDb ratings and plots, with posters but no backdrops, '
        'cast photos or episode thumbnails.',
        style: TextStyle(color: YF.textDim, height: 1.5),
      ),
      const SizedBox(height: 14),
      SegmentedButton<MetaSource>(
        showSelectedIcon: false,
        segments: [
          const ButtonSegment(value: MetaSource.tmdb, label: Text('TMDB'), icon: Icon(Icons.movie_outlined)),
          ButtonSegment(
            value: MetaSource.imdb,
            label: const Text('IMDb'),
            icon: const Icon(Icons.star_outline),
            enabled: c.hasOmdbKey,
            tooltip: c.hasOmdbKey ? null : 'Add an IMDb key below first',
          ),
        ],
        selected: {c.effectiveSource},
        onSelectionChanged: (s) => _switch(context, s.first),
      ),
      if (!c.hasOmdbKey) ...[
        const SizedBox(height: 8),
        const Text('To use IMDb, add your IMDb key below first.', style: TextStyle(color: YF.textDim, fontSize: 13)),
      ],
    ]);
  }

  Future<void> _switch(BuildContext context, MetaSource to) async {
    final lib = LibraryScope.read(context);
    final count = lib.items.where((i) => i.meta != null).length;
    if (count > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Switch to ${to.label}?'),
          content: Text(
            'Solacium will fetch details for your $count titles again from ${to.label}. Titles you fixed with '
            'Fix Match keep their match.'
            '${to == MetaSource.imdb ? '\n\nFree OMDb keys allow 1,000 requests a day. A movie takes one request, '
                'a TV show one more per season.' : ''}',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('Switch to ${to.label}')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await lib.setPreferredSource(to);
  }
}

/// The language of titles, summaries and other details from TMDB.
class LanguagePicker extends StatelessWidget {
  const LanguagePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final c = lib.config;
    final usingImdb = c.effectiveSource == MetaSource.imdb;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      DropdownMenu<String>(
        // Rebuilt when the language changes, so the field shows it.
        key: ValueKey(c.language),
        label: const Text('Language'),
        width: 320,
        enabled: !usingImdb,
        enableSearch: false,
        requestFocusOnTap: false,
        initialSelection: c.language,
        dropdownMenuEntries: [
          for (final l in metadataLanguages.entries) DropdownMenuEntry(value: l.key, label: l.value),
          // Set by hand in config.json.
          if (!metadataLanguages.containsKey(c.language)) DropdownMenuEntry(value: c.language, label: c.language),
        ],
        onSelected: (l) {
          if (l != null) LibraryScope.read(context).setLanguage(l);
        },
      ),
      const SizedBox(height: 8),
      Text(
        usingImdb
            ? 'Details from IMDb are only available in English. Switch to TMDB to pick a language.'
            : 'For titles, summaries, genres and episodes. Anything not translated yet is shown in English.',
        style: const TextStyle(color: YF.textDim, fontSize: 13),
      ),
    ]);
  }
}

/// One line saying whether an IMDb key is set and in use.
class ImdbStatus extends StatelessWidget {
  const ImdbStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final c = lib.config;
    final (IconData icon, Color color, String text) = switch (()) {
      _ when lib.omdbKeyRejected => (
          Icons.error_outline,
          YF.accent,
          'OMDb rejected your key. Check the key in the email OMDb sent you and paste it again.'
        ),
      _ when c.effectiveSource == MetaSource.imdb => (Icons.check_circle, Colors.greenAccent, 'IMDb is your source.'),
      _ when c.hasOmdbKey => (
          Icons.check_circle,
          Colors.greenAccent,
          'Your IMDb key is saved. Pick IMDb above to use it.'
        ),
      _ => (
          Icons.info_outline,
          YF.textDim,
          "Optional. IMDb doesn't give out API keys, so Solacium gets IMDb data through OMDb, "
              'an independent service with free keys.'
        ),
    };
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 18, color: color)),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: const TextStyle(color: YF.textDim, height: 1.5))),
    ]);
  }
}

/// Step-by-step instructions for getting a free OMDb key.
class OmdbKeyGuide extends StatelessWidget {
  const OmdbKeyGuide({super.key});

  @override
  Widget build(BuildContext context) {
    const strong = TextStyle(fontWeight: FontWeight.w600, color: YF.text);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TmdbKeyGuide._step(1, [
        const TextSpan(text: 'Request a key on the '),
        TmdbKeyGuide._w(TmdbKeyGuide._link('OMDb API key page', 'https://www.omdbapi.com/apikey.aspx')),
        const TextSpan(text: '. Pick the '),
        const TextSpan(text: 'FREE', style: strong),
        const TextSpan(text: ' plan (1,000 requests a day) and enter your email address.'),
      ]),
      TmdbKeyGuide._step(2, [
        const TextSpan(text: 'OMDb emails you the key with an activation link. Open the link to activate it.'),
      ]),
      TmdbKeyGuide._step(3, [
        const TextSpan(text: 'Paste the key into the box, choose Test & Save, then pick IMDb as the source above.'),
      ]),
    ]);
  }
}

/// Disk space used by Solacium's own files, measured in the background when Settings opens.
class StorageSection extends StatefulWidget {
  const StorageSection({super.key});

  @override
  State<StorageSection> createState() => _StorageSectionState();
}

class _StorageSectionState extends State<StorageSection> {
  late final Future<StorageUsage> _usage = StorageUsage.measure();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StorageUsage>(
      future: _usage,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Text("Couldn't measure disk usage.", style: TextStyle(color: YF.textDim));
        }
        final u = snap.data;
        if (u == null) return const Text('Measuring…', style: TextStyle(color: YF.textDim));
        String f(int b) => StorageUsage.format(b);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Solacium uses ${f(u.totalBytes)} on this computer. Your video files are not counted.',
              style: const TextStyle(color: YF.textDim, height: 1.5)),
          const SizedBox(height: 10),
          _row('Posters and images', '${f(u.imageBytes)} · ${u.imageCount} files', AppPaths.imageCacheDir),
          _row('Library and watch progress', f(u.libraryBytes), AppPaths.dataDir),
          _row('Settings', f(u.settingsBytes), AppPaths.configDir),
        ]);
      },
    );
  }

  Widget _row(String what, String size, String where) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 220, child: Text(what)),
          SizedBox(width: 170, child: Text(size, style: const TextStyle(fontWeight: FontWeight.w600))),
          Expanded(child: SelectableText(where, style: const TextStyle(color: YF.textDim, fontSize: 12))),
        ]),
      );
}

/// The running version, the daily update check, and a way to check right now.
class UpdatesSection extends StatefulWidget {
  const UpdatesSection({super.key});

  @override
  State<UpdatesSection> createState() => _UpdatesSectionState();
}

class _UpdatesSectionState extends State<UpdatesSection> {
  bool _checking = false;
  String? _result;

  Future<void> _checkNow() async {
    final lib = LibraryScope.read(context);
    setState(() {
      _checking = true;
      _result = null;
    });
    final latest = await lib.checkForUpdates(force: true);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _result = latest == null
          ? "Couldn't reach GitHub. Check your internet connection and try again."
          : Updates.isNewer(latest, Updates.currentVersion)
              ? 'Upstream YourFlix $latest is available. ${_howTo()}'
              : "You're on the latest version.";
    });
  }

  String _howTo() => switch (Updates.installKind) {
        InstallKind.apt => 'Install it from Software Updater, or run sudo apt upgrade.',
        _ => 'Get it from the release page.',
      };

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    const dim = TextStyle(color: YF.textDim, height: 1.5);
    if (Updates.currentVersion.isEmpty) {
      return const Text('This is a development build, so it never checks for updates.', style: dim);
    }
    final viaApt = Updates.installKind == InstallKind.apt;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        viaApt
            ? 'You have Solacium ${Updates.currentVersion}. New versions arrive through Software Updater, '
                'like your other apps.'
            : 'You have Solacium ${Updates.currentVersion}.',
        style: dim,
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: lib.config.checkUpdates,
        onChanged: lib.setCheckUpdates,
        title: const Text('Tell me when a new version is out'),
        subtitle: const Text(
          'Once a day, Solacium asks GitHub for the latest version number. Nothing else is sent, '
          'and nothing is downloaded.',
          style: TextStyle(color: YF.textDim, fontSize: 13),
        ),
      ),
      const SizedBox(height: 4),
      Wrap(spacing: 12, runSpacing: 12, children: [
        OutlinedButton.icon(
          onPressed: _checking ? null : _checkNow,
          icon: _checking
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.refresh, size: 18),
          label: const Text('Check now'),
        ),
        TextButton.icon(
          onPressed: () => launchUrl(Uri.parse(Updates.releasesPage)),
          icon: const Icon(Icons.open_in_new, size: 16),
          label: const Text('All releases'),
        ),
      ]),
      if (_result != null) ...[
        const SizedBox(height: 10),
        Text(_result!, style: dim),
      ],
    ]);
  }
}

/// Who makes Solacium, where to report bugs, and data credits.
class AboutSection extends StatelessWidget {
  const AboutSection({super.key});

  static const homepage = 'https://itsfoss.com/';
  static const issues = 'https://github.com/itsfoss/yourflix/issues';
  static const contact = 'https://itsfoss.com/contact-us/';
  static const donate = 'https://ko-fi.com/itsfoss';

  static InlineSpan _link(String text, String url) => TmdbKeyGuide._w(TmdbKeyGuide._link(text, url));

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(color: YF.textDim, height: 1.6);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.rich(TextSpan(children: [
        const TextSpan(text: 'Solacium is a fork of YourFlix by '),
        _link("It's FOSS", homepage),
        const TextSpan(text: '.'),
      ]), style: const TextStyle(height: 1.6)),
      const SizedBox(height: 6),
      Text.rich(TextSpan(children: [
        const TextSpan(text: 'Contact the original YourFlix team via their '),
        _link('GitHub repo', issues),
        const TextSpan(text: ' or '),
        _link('contact form', contact),
        const TextSpan(text: '.'),
      ]), style: body),
      const SizedBox(height: 6),
      const Text('You can support the original YourFlix developers with a donation.', style: body),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => launchUrl(Uri.parse(donate)),
        icon: const Icon(Icons.favorite_outline, size: 18),
        label: const Text('Support It\'s FOSS on Ko-fi'),
      ),
      const SizedBox(height: 18),
      const Text(
        'This product uses the TMDB API but is not endorsed or certified by TMDB. '
        'IMDb data is provided by OMDb (omdbapi.com).',
        style: TextStyle(color: YF.textDim, fontSize: 12, height: 1.5),
      ),
    ]);
  }
}

/// Paste, test and save the TMDB key. Used in Settings and on first run.
class TmdbKeyForm extends StatelessWidget {
  final VoidCallback? onSaved;
  const TmdbKeyForm({super.key, this.onSaved});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.read(context);
    return ApiKeyForm(
      initial: lib.config.tmdbKey,
      label: AppConfig.hasBuiltInTmdbKey
          ? 'Your own API key or Read Access Token (optional)'
          : 'API key or Read Access Token',
      test: (key) => Tmdb(key).validate(),
      save: lib.setTmdbKey,
      okMessage: 'Key works. Fetching posters and details…',
      removedMessage: AppConfig.hasBuiltInTmdbKey ? 'Your key removed. Using the built-in key again.' : 'Key removed.',
      service: 'TMDB',
      onSaved: onSaved,
    );
  }
}

/// Paste, test and save the user's OMDb key, for IMDb data.
class OmdbKeyForm extends StatelessWidget {
  const OmdbKeyForm({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.read(context);
    return ApiKeyForm(
      initial: lib.config.omdbKey,
      label: 'OMDb API key (optional)',
      test: (key) => Omdb(key).validate(),
      save: lib.setOmdbKey,
      okMessage: 'Key works. You can now pick IMDb as the source above.',
      removedMessage: 'Key removed. Solacium uses TMDB.',
      service: 'OMDb',
    );
  }
}

/// A key field with show/hide, and a button that tests the key before saving it.
/// Saving an empty field removes the key.
class ApiKeyForm extends StatefulWidget {
  final String initial;
  final String label;
  final Future<void> Function(String key) test;
  final Future<void> Function(String key) save;
  final String okMessage;
  final String removedMessage;
  final String service;
  final VoidCallback? onSaved;

  const ApiKeyForm({
    super.key,
    required this.initial,
    required this.label,
    required this.test,
    required this.save,
    required this.okMessage,
    required this.removedMessage,
    required this.service,
    this.onSaved,
  });

  @override
  State<ApiKeyForm> createState() => _ApiKeyFormState();
}

class _ApiKeyFormState extends State<ApiKeyForm> {
  late final _ctl = TextEditingController(text: widget.initial);
  bool _obscure = true;
  bool _busy = false;
  String? _message;
  bool _ok = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final key = _ctl.text.trim();
    if (key.isEmpty) {
      await widget.save('');
      if (mounted) {
        setState(() {
          _ok = true;
          _message = widget.removedMessage;
        });
      }
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.test(key);
      await widget.save(key);
      if (mounted) {
        setState(() {
          _ok = true;
          _message = widget.okMessage;
        });
      }
      widget.onSaved?.call();
    } catch (e) {
      if (mounted) {
        setState(() {
          _ok = false;
          _message = e is MetadataException ? e.message : 'Something went wrong talking to ${widget.service}.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: TextField(
            controller: _ctl,
            obscureText: _obscure,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              labelText: widget.label,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show' : 'Hide',
                icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        FilledButton(
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20)),
          onPressed: _busy ? null : _save,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Test & Save'),
        ),
      ]),
      if (_message != null) ...[
        const SizedBox(height: 10),
        Row(children: [
          Icon(_ok ? Icons.check_circle : Icons.error_outline, size: 18, color: _ok ? Colors.greenAccent : YF.accent),
          const SizedBox(width: 8),
          Expanded(child: Text(_message!)),
        ]),
      ],
    ]);
  }
}
