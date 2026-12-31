import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/library.dart';
import '../core/models.dart';
import '../core/tmdb.dart';
import '../core/updates.dart';
import 'genres_page.dart';
import 'discover_page.dart';
import 'entertainment_page.dart';
import 'history_page.dart';
import 'music_controls.dart';
import 'queue_page.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _scroll = ScrollController();
  final _searchCtl = TextEditingController();
  bool _searching = false;
  String _query = '';
  bool _tmdbBannerHidden = false;
  bool _updateBannerHidden = false;
  double _scrollOffset = 0;
  String? _heroId;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => setState(() => _scrollOffset = _scroll.offset));
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtl.dispose();
    super.dispose();
  }

  LibraryItem? _pickHero(List<LibraryItem> items) {
    final current = items.where((i) => i.id == _heroId).firstOrNull;
    if (current != null && current.meta?.backdropPath != null) return current;
    final candidates = items.where((i) => i.meta?.backdropPath != null).toList()..shuffle();
    // Without artwork a big banner is just an empty black box, so skip it.
    final pick = candidates.firstOrNull;
    _heroId = pick?.id;
    return pick;
  }

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final Widget body;
    if (lib.config.libraries.isEmpty) {
      body = const _EmptyLibrary();
    } else if (lib.items.isEmpty) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (lib.scanning) const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(lib.scanning ? 'Scanning your library…' : 'No videos found in your library folders.',
              style: const TextStyle(color: YF.textDim)),
        ]),
      );
    } else if (_query.isNotEmpty) {
      body = _SearchResults(query: _query);
    } else {
      final hero = _pickHero(lib.items);
      final cont = lib.continueWatching;
      final movies = lib.movies;
      final shows = lib.shows;
      final recent = lib.recentlyAdded.take(20).toList();
      body = CustomScrollView(controller: _scroll, slivers: [
        SliverToBoxAdapter(child: hero != null ? _Hero(item: hero) : const SizedBox(height: 72)),
        if (cont.isNotEmpty)
          SliverToBoxAdapter(
              child: MediaRow(title: 'Continue Watching', height: 200, children: [for (final t in cont) ContinueCard(t)])),
        for (final shelf in Shelf.values)
          if (lib.titlesOn(shelf) case final saved when saved.isNotEmpty)
            SliverToBoxAdapter(child: MediaRow(title: shelf.label, children: [for (final i in saved) PosterCard(i)])),
        if (recent.length > 6)
          SliverToBoxAdapter(child: MediaRow(title: 'Recently Added', children: [for (final i in recent) PosterCard(i)])),
        if (movies.isNotEmpty)
          SliverToBoxAdapter(child: MediaRow(title: 'Movies', children: [for (final i in movies) PosterCard(i)])),
        if (shows.isNotEmpty)
          SliverToBoxAdapter(child: MediaRow(title: 'TV Shows', children: [for (final i in shows) PosterCard(i)])),
        ..._genreRows(lib.items),
        const SliverToBoxAdapter(child: SizedBox(height: 60)),
      ]);
    }

    return Scaffold(
      bottomNavigationBar: MusicControls(lib.music, onExpand: () {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EntertainmentPage(music: true)));
      }),
      body: Stack(children: [
        Positioned.fill(child: body),
        Positioned(left: 0, right: 0, top: 0, child: _topBar(lib.status)),
        Positioned(
          right: 16,
          bottom: 16,
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (lib.availableUpdate != null && !_updateBannerHidden) ...[
              _UpdateBanner(
                version: lib.availableUpdate!,
                onSkip: () => lib.skipUpdate(lib.availableUpdate!),
                onClose: () => setState(() => _updateBannerHidden = true),
              ),
              const SizedBox(height: 12),
            ],
            if (lib.metadataUnavailable && lib.config.libraries.isNotEmpty && !_tmdbBannerHidden)
              _TmdbBanner(
                rejected: lib.keyRejected,
                source: lib.config.effectiveSource.label,
                onClose: () => setState(() => _tmdbBannerHidden = true),
              ),
          ]),
        ),
        if (lib.status.isNotEmpty)
          Positioned(
            left: 16,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: YF.surfaceHigh, borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 10),
                Text(lib.status, style: const TextStyle(fontSize: 13)),
              ]),
            ),
          ),
      ]),
    );
  }

  /// One row per popular genre, once the library is big enough for it to be useful.
  List<Widget> _genreRows(List<LibraryItem> items) {
    if (items.length < 12) return [];
    final genres = groupByGenre(items).entries.where((e) => e.value.length >= 5).toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    return [
      for (final g in genres.take(6))
        SliverToBoxAdapter(child: MediaRow(title: g.key, children: [for (final i in g.value) PosterCard(i)])),
    ];
  }

  Widget _topBar(String status) {
    final opacity = (_query.isNotEmpty ? 1.0 : (_scrollOffset / 200).clamp(0.0, 1.0));
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: YF.gutter),
      decoration: BoxDecoration(
        color: YF.background.withValues(alpha: opacity),
        gradient: opacity < 1
            ? const LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xCC000000), Colors.transparent])
            : null,
      ),
      child: Row(children: [
        const Text('SOLACIUM',
            style: TextStyle(color: YF.accent, fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: _searching ? 280 : 0,
              child: _searching
                  ? TextField(
                      controller: _searchCtl,
                      autofocus: true,
                      onChanged: (v) => setState(() => _query = v.trim()),
                      decoration: InputDecoration(
                        hintText: 'Titles, people, genres',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xCC000000),
                        prefixIcon: const Icon(Icons.search, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
                      ),
                    )
                  : null,
            ),
          ),
        ),
        IconButton(
          tooltip: _searching ? 'Close search' : 'Search',
          icon: Icon(_searching ? Icons.close : Icons.search),
          onPressed: () => setState(() {
            _searching = !_searching;
            if (!_searching) {
              _searchCtl.clear();
              _query = '';
            }
          }),
        ),
        PopupMenuButton<Widget>(
          tooltip: 'Music, Games and Discover',
          icon: const Icon(Icons.apps),
          color: YF.surface,
          onSelected: (page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
          itemBuilder: (_) => const [
            PopupMenuItem(value: EntertainmentPage(music: true),
                child: ListTile(leading: Icon(Icons.music_note), title: Text('Music'))),
            PopupMenuItem(value: EntertainmentPage(music: false),
                child: ListTile(leading: Icon(Icons.sports_esports_outlined), title: Text('Games'))),
            PopupMenuItem(value: DiscoverPage(),
                child: ListTile(leading: Icon(Icons.explore_outlined), title: Text('Discover'))),
          ],
        ),
        if (LibraryScope.of(context).hasQueue)
          IconButton(
            tooltip: 'Playback queue',
            icon: const Icon(Icons.queue_play_next),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QueuePage())),
          ),
        IconButton(
          tooltip: 'Viewing history',
          icon: const Icon(Icons.history),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryPage())),
        ),
        IconButton(
          tooltip: 'Browse genres',
          icon: const Icon(Icons.category_outlined),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GenresPage())),
        ),
        IconButton(
          tooltip: 'Settings',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsPage())),
        ),
      ]),
    );
  }
}

class _Hero extends StatelessWidget {
  final LibraryItem item;
  const _Hero({required this.item});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final size = MediaQuery.sizeOf(context);
    final meta = item.meta;
    final target = lib.playTarget(item);
    return SizedBox(
      height: (size.height * 0.72).clamp(420.0, 820.0),
      child: Stack(fit: StackFit.expand, children: [
        TmdbImage(meta?.backdropPath, size: Tmdb.backdropSize, alignment: Alignment.topCenter),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xEE000000), Color(0x66000000), Colors.transparent],
              stops: [0, 0.45, 0.8],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, YF.background],
              stops: [0.6, 1],
            ),
          ),
        ),
        Positioned(
          left: YF.gutter,
          bottom: 60,
          width: (size.width * 0.42).clamp(360.0, 640.0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w900, height: 1.05)),
            const SizedBox(height: 12),
            MetaLine(item),
            const SizedBox(height: 14),
            if (meta != null && meta.overview.isNotEmpty)
              Text(meta.overview,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, height: 1.4, color: Color(0xFFE0E0E6))),
            const SizedBox(height: 22),
            Row(children: [
              if (target != null)
                PlayButton(label: target.isResume ? 'Resume' : 'Play', onPressed: () => openPlayer(context, target)),
              const SizedBox(width: 12),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0x99606068),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                onPressed: () => openDetails(context, item),
                icon: const Icon(Icons.info_outline),
                label: const Text('More Info'),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class PlayButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  const PlayButton({super.key, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      onPressed: onPressed,
      icon: const Icon(Icons.play_arrow_rounded, size: 28),
      label: Text(label),
    );
  }
}

/// "2019 · ★ 7.8 · PG-13 · 2h 12m · 3 Seasons"
class MetaLine extends StatelessWidget {
  final LibraryItem item;
  const MetaLine(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final m = item.meta;
    final parts = <Widget>[];
    void add(Widget w) {
      if (parts.isNotEmpty) parts.add(const Text('  ·  ', style: TextStyle(color: YF.textDim)));
      parts.add(w);
    }

    if (m != null && m.rating > 0) {
      add(Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.star_rounded, color: Color(0xFFF5C518), size: 18),
        const SizedBox(width: 3),
        Text(m.rating.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w700)),
      ]));
    }
    if (item.year != null) add(Text('${item.year}'));
    if (m?.certification != null) {
      add(Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(border: Border.all(color: YF.textDim), borderRadius: BorderRadius.circular(3)),
        child: Text(m!.certification!, style: const TextStyle(fontSize: 12)),
      ));
    }
    if (item.isShow) {
      final n = item.seasons.length;
      add(Text('$n Season${n == 1 ? '' : 's'}'));
    } else if (m?.runtime != null && m!.runtime! > 0) {
      final h = m.runtime! ~/ 60, min = m.runtime! % 60;
      add(Text(h > 0 ? '${h}h ${min}m' : '${min}m'));
    }
    return DefaultTextStyle.merge(
      style: const TextStyle(fontSize: 15, color: Color(0xFFDDDDE3)),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: parts),
    );
  }
}

class _SearchResults extends StatelessWidget {
  final String query;
  const _SearchResults({required this.query});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final q = query.toLowerCase();
    final results = lib.items.where((i) {
      final m = i.meta;
      return i.title.toLowerCase().contains(q) ||
          i.parsedTitle.toLowerCase().contains(q) ||
          (m?.genres.any((g) => g.toLowerCase().contains(q)) ?? false) ||
          (m?.cast.any((c) => c.name.toLowerCase().contains(q)) ?? false) ||
          (m?.director?.toLowerCase().contains(q) ?? false);
    }).toList();
    if (results.isEmpty) {
      return Center(child: Text('Nothing matches "$query".', style: const TextStyle(color: YF.textDim)));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(YF.gutter, 96, YF.gutter, 40),
      child: Wrap(spacing: 14, runSpacing: 18, children: [for (final i in results) PosterCard(i)]),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.video_library_outlined, size: 72, color: YF.textDim),
          const SizedBox(height: 20),
          const Text('Add your first library', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          const Text(
            'Pick a folder with your movies or TV shows. Solacium scans it, fetches posters and details, and keeps everything on this computer.',
            textAlign: TextAlign.center,
            style: TextStyle(color: YF.textDim, height: 1.5),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => pickLibraryFolder(context),
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const Text('Add folder'),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16)),
          ),
        ]),
      ),
    );
  }
}

Future<void> pickLibraryFolder(BuildContext context) async {
  final lib = LibraryScope.read(context);
  final dir = await getDirectoryPath(confirmButtonText: 'Add library');
  if (dir != null) await lib.addLibrary(dir);
}

/// Reminder that posters and details are off until a working TMDB key is added.
class _TmdbBanner extends StatelessWidget {
  final bool rejected;
  final String source;
  final VoidCallback onClose;
  const _TmdbBanner({required this.rejected, required this.source, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: YF.surfaceHigh,
      elevation: 6,
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.image_not_supported_outlined, size: 20, color: YF.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rejected ? '$source key not working' : 'Posters and details are off',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rejected
                          ? '$source rejected the key in use. Add a working key to get posters and details back.'
                          : 'Add a free TMDB API key to see posters, summaries, cast and ratings.',
                      style: const TextStyle(color: YF.textDim, height: 1.4),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: () =>
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsPage())),
                      child: const Text('Add a key'),
                    ),
                  ],
                ),
              ),
              IconButton(tooltip: 'Hide', icon: const Icon(Icons.close, size: 18), onPressed: onClose),
            ],
          ),
        ),
      ),
    );
  }
}

/// "A new version is out", with how to get it for the way Solacium was installed.
class _UpdateBanner extends StatelessWidget {
  final String version;
  final VoidCallback onSkip;
  final VoidCallback onClose;
  const _UpdateBanner({required this.version, required this.onSkip, required this.onClose});

  static String howTo(InstallKind kind) => switch (kind) {
        InstallKind.apt => 'Install it from Software Updater, or run sudo apt upgrade.',
        InstallKind.deb => 'Download the new .deb file from the release page and install it.',
        InstallKind.home => 'Download the new .tar.xz file from the release page and run install.sh again.',
        InstallKind.appImage => 'Download the new AppImage from the release page and use it instead of this one.',
        InstallKind.windowsSetup => 'Download the new installer from the release page and run it.',
        InstallKind.other => 'Get it from the release page.',
      };

  @override
  Widget build(BuildContext context) {
    final kind = Updates.installKind;
    return Material(
      color: YF.surfaceHigh,
      elevation: 6,
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.system_update_alt, size: 20, color: Colors.greenAccent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Solacium $version is available', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('You have ${Updates.currentVersion}. ${howTo(kind)}',
                    style: const TextStyle(color: YF.textDim, height: 1.4)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton(
                    onPressed: () => launchUrl(Uri.parse(Updates.releasePage(version))),
                    child: Text(kind == InstallKind.apt ? "What's new" : 'Get the update'),
                  ),
                  TextButton(onPressed: onSkip, child: const Text('Skip this version')),
                ]),
              ]),
            ),
            IconButton(tooltip: 'Remind me later', icon: const Icon(Icons.close, size: 18), onPressed: onClose),
          ]),
        ),
      ),
    );
  }
}
