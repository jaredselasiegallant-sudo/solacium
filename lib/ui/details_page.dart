import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/library.dart';
import '../core/models.dart';
import '../core/metadata_source.dart';
import '../core/tmdb.dart';
import 'home_page.dart';
import 'theme.dart';
import 'widgets.dart';

class DetailsPage extends StatefulWidget {
  final LibraryItem item;
  const DetailsPage({super.key, required this.item});

  @override
  State<DetailsPage> createState() => _DetailsPageState();
}

class _DetailsPageState extends State<DetailsPage> {
  int? _season;

  LibraryItem get item => widget.item;

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final meta = item.meta;
    final size = MediaQuery.sizeOf(context);
    final target = lib.playTarget(item);
    _season ??= target?.episode?.season ?? item.seasons.firstOrNull;

    return Scaffold(
      body: Stack(children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: size.height * 0.75,
          child: Stack(fit: StackFit.expand, children: [
            TmdbImage(meta?.backdropPath, size: Tmdb.backdropSize, alignment: Alignment.topCenter),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0xF2101014), Color(0x99101014), Colors.transparent],
                  stops: [0, 0.5, 0.85],
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, YF.background],
                  stops: [0.5, 1],
                ),
              ),
            ),
          ]),
        ),
        Positioned.fill(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(YF.gutter, size.height * 0.2, YF.gutter, 60),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                SizedBox(
                  width: 220,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: AspectRatio(
                      aspectRatio: 2 / 3,
                      child: TmdbImage(meta?.posterPath, size: Tmdb.posterLargeSize, placeholder: TitlePlaceholder(item.title)),
                    ),
                  ),
                ),
                const SizedBox(width: 36),
                Expanded(child: _header(lib, target)),
              ]),
              const SizedBox(height: 36),
              _about(),
              // IMDb data has no cast photos; its names are listed under Starring instead.
              if (meta != null && meta.cast.any((c) => c.profilePath != null)) ...[
                const SizedBox(height: 36),
                const Text('Cast', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                _castRow(meta.cast),
              ],
              if (item.isShow) ...[
                const SizedBox(height: 36),
                _episodes(lib),
              ],
            ]),
          ),
        ),
        Positioned(
          left: 12,
          top: 12,
          child: IconButton.filledTonal(
            tooltip: 'Back',
            style: IconButton.styleFrom(backgroundColor: const Color(0x99000000)),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back),
          ),
        ),
      ]),
    );
  }

  Widget _header(Library lib, PlayTarget? target) {
    final meta = item.meta;
    final ep = target?.episode;
    final playLabel = target == null
        ? 'Play'
        : target.isResume
            ? (ep != null ? 'Resume ${ep.code}' : 'Resume')
            : (ep != null ? 'Play ${ep.code}' : 'Play');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(item.title, style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w900, height: 1.05)),
      if (meta != null && meta.tagline.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(meta.tagline, style: const TextStyle(fontSize: 17, fontStyle: FontStyle.italic, color: YF.textDim)),
      ],
      const SizedBox(height: 14),
      MetaLine(item),
      if (target?.progress != null && target!.isResume) ...[
        const SizedBox(height: 14),
        SizedBox(width: 320, child: ThinProgress(target.progress!.fraction)),
        const SizedBox(height: 6),
        Text('${_remaining(target.progress!)} left', style: const TextStyle(color: YF.textDim, fontSize: 13)),
      ],
      const SizedBox(height: 22),
      Wrap(spacing: 12, runSpacing: 12, children: [
        if (target != null) PlayButton(label: playLabel, onPressed: () => openPlayer(context, target)),
        if (target != null && target.isResume)
          _SecondaryButton(Icons.replay, 'Start Over', () => openPlayer(context, target, fromStart: true)),
        if (meta?.trailerKey != null)
          _SecondaryButton(Icons.ondemand_video, 'Trailer',
              () => launchUrl(Uri.parse('https://www.youtube.com/watch?v=${meta!.trailerKey}'))),
        if (!item.isShow && item.moviePath != null)
          _SecondaryButton(
            (lib.progress[item.moviePath]?.finished ?? false) ? Icons.check_circle : Icons.check_circle_outline,
            (lib.progress[item.moviePath]?.finished ?? false) ? 'Watched' : 'Mark Watched',
            () => lib.setWatched(item.moviePath!, !(lib.progress[item.moviePath]?.finished ?? false)),
          ),
        if (target != null)
          _SecondaryButton(
            lib.isQueued(target.path) ? Icons.playlist_remove : Icons.playlist_add,
            lib.isQueued(target.path) ? 'Remove from queue' : 'Add to queue',
            () => lib.toggleQueued(target),
          ),
        for (final shelf in Shelf.values) _shelfButton(lib, shelf),
        if (lib.source != null) _SecondaryButton(Icons.manage_search, 'Fix Match', () => _fixMatch(lib)),
      ]),
    ]);
  }

  String _remaining(WatchProgress p) {
    final mins = ((p.durationMs - p.positionMs) / 60000).round();
    return mins >= 60 ? '${mins ~/ 60}h ${mins % 60}m' : '${mins}m';
  }

  Widget _shelfButton(Library lib, Shelf shelf) {
    final saved = lib.containsTitle(shelf, item);
    final icon = shelf == Shelf.favorites
        ? (saved ? Icons.favorite : Icons.favorite_border)
        : (saved ? Icons.bookmark : Icons.bookmark_border);
    return _SecondaryButton(icon, saved ? 'In ${shelf.label}' : 'Add to ${shelf.label}', () async {
      try {
        await lib.toggleTitle(shelf, item);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save ${shelf.label}.')));
        }
      }
    });
  }

  Widget _about() {
    final meta = item.meta;
    if (meta == null) {
      final source = LibraryScope.read(context).config.effectiveSource.label;
      return Text(
        item.matchAttempted
            ? 'No details found on $source for "${item.parsedTitle}". Use Fix Match to pick the right title.'
            : 'Details will appear once TMDB is set up in Settings.',
        style: const TextStyle(color: YF.textDim),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1100),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          flex: 3,
          child: Text(meta.overview.isEmpty ? 'No summary available.' : meta.overview,
              style: const TextStyle(fontSize: 17, height: 1.55)),
        ),
        const SizedBox(width: 48),
        Expanded(
          flex: 2,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (meta.genres.isNotEmpty) _fact('Genres', meta.genres.join(', ')),
            if (meta.director != null && meta.director!.isNotEmpty)
              _fact(item.isShow ? 'Created by' : 'Director', meta.director!),
            if (meta.cast.isNotEmpty) _fact('Starring', meta.cast.take(4).map((c) => c.name).join(', ')),
            if (meta.voteCount > 0)
              _fact('${meta.source.label} rating', '${meta.rating.toStringAsFixed(1)}/10 from ${meta.voteCount} votes'),
            Wrap(spacing: 8, children: [
              if (meta.imdbId != null && meta.imdbId!.isNotEmpty)
                TextButton.icon(
                  onPressed: () => launchUrl(Uri.parse('https://www.imdb.com/title/${meta.imdbId}/')),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('IMDb'),
                ),
              if (meta.tmdbId != null)
                TextButton.icon(
                  onPressed: () => launchUrl(
                      Uri.parse('https://www.themoviedb.org/${item.isShow ? 'tv' : 'movie'}/${meta.tmdbId}')),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('TMDB'),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _fact(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: '$label: ', style: const TextStyle(color: YF.textDim)),
          TextSpan(text: value),
        ]), style: const TextStyle(fontSize: 15, height: 1.4)),
      );

  Widget _castRow(List<CastMember> cast) {
    return SizedBox(
      height: 190,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cast.length,
        separatorBuilder: (_, _) => const SizedBox(width: 18),
        itemBuilder: (_, i) {
          final c = cast[i];
          return SizedBox(
            width: 110,
            child: Column(children: [
              ClipOval(
                child: SizedBox(
                  width: 100,
                  height: 100,
                  child: TmdbImage(c.profilePath,
                      size: 'w185',
                      alignment: Alignment.topCenter,
                      placeholder: const ColoredBox(color: YF.surfaceHigh, child: Icon(Icons.person, size: 44))),
                ),
              ),
              const SizedBox(height: 10),
              Text(c.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              Text(c.character,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: YF.textDim, fontSize: 12)),
            ]),
          );
        },
      ),
    );
  }

  Widget _episodes(Library lib) {
    final seasons = item.seasons;
    final eps = item.episodes.where((e) => e.season == _season).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Text('Episodes', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(width: 24),
        if (seasons.length > 1)
          DropdownButton<int>(
            value: _season,
            underline: const SizedBox.shrink(),
            items: [for (final s in seasons) DropdownMenuItem(value: s, child: Text(s == 0 ? 'Specials' : 'Season $s'))],
            onChanged: (s) => setState(() => _season = s),
          )
        else if (seasons.isNotEmpty)
          Text(seasons.first == 0 ? 'Specials' : 'Season ${seasons.first}', style: const TextStyle(color: YF.textDim)),
      ]),
      const SizedBox(height: 12),
      for (final e in eps) _EpisodeTile(item: item, episode: e),
    ]);
  }

  Future<void> _fixMatch(Library lib) async {
    final picked = await showDialog<SearchResult>(
      context: context,
      builder: (_) =>
          _FixMatchDialog(api: lib.source!, kind: item.kind, initialQuery: item.parsedTitle, year: item.parsedYear),
    );
    if (picked == null || !mounted) return;
    try {
      await lib.rematch(item, picked);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not fetch details: $e')));
    }
  }
}

class _SecondaryButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  const _SecondaryButton(this.icon, this.label, this.onPressed);

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0x99505058),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
    );
  }
}

class _EpisodeTile extends StatelessWidget {
  final LibraryItem item;
  final EpisodeFile episode;
  const _EpisodeTile({required this.item, required this.episode});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final meta = item.meta?.episodes[episode.key];
    final prog = lib.progress[episode.path];
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => openPlayer(context, PlayTarget(item, episode.path, episode: episode, progress: prog)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              SizedBox(
                width: 36,
                child: Text('${episode.episode}',
                    style: const TextStyle(fontSize: 22, color: YF.textDim, fontWeight: FontWeight.w600)),
              ),
              SizedBox(
                width: 200,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(fit: StackFit.expand, children: [
                      TmdbImage(meta?.stillPath ?? item.meta?.backdropPath, size: Tmdb.stillSize),
                      const Center(child: Icon(Icons.play_circle_outline, size: 36, color: Color(0xCCFFFFFF))),
                      if (prog != null) Positioned(left: 0, right: 0, bottom: 0, child: ThinProgress(prog.fraction)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                        meta?.name.isNotEmpty == true ? meta!.name : 'Episode ${episode.episode}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      tooltip: lib.isQueued(episode.path) ? 'Remove from queue' : 'Add to queue',
                      icon: Icon(lib.isQueued(episode.path) ? Icons.playlist_remove : Icons.playlist_add),
                      onPressed: () => lib.toggleQueued(PlayTarget(item, episode.path, episode: episode, progress: prog)),
                    ),
                    if (prog?.finished ?? false) const Icon(Icons.check_circle, size: 18, color: YF.textDim),
                    if (meta?.runtime != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Text('${meta!.runtime}m', style: const TextStyle(color: YF.textDim)),
                      ),
                  ]),
                  if (meta != null && meta.overview.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(meta.overview,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xFFC8C8D0), height: 1.4)),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _FixMatchDialog extends StatefulWidget {
  final MetadataSource api;
  final MediaKind kind;
  final String initialQuery;
  final int? year;
  const _FixMatchDialog({required this.api, required this.kind, required this.initialQuery, this.year});

  @override
  State<_FixMatchDialog> createState() => _FixMatchDialogState();
}

class _FixMatchDialogState extends State<_FixMatchDialog> {
  late final _query = TextEditingController(text: widget.initialQuery);
  List<SearchResult>? _results;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await widget.api.search(_query.text.trim(), widget.kind);
      if (mounted) setState(() => _results = r);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Fix match'),
      content: SizedBox(
        width: 560,
        height: 520,
        child: Column(children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: _query,
                autofocus: true,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                    labelText: 'Search ${widget.api.source.label}', border: const OutlineInputBorder()),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(onPressed: _search, child: const Text('Search')),
          ]),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              widget.kind == MediaKind.movie ? 'Searching movies' : 'Searching TV shows',
              style: const TextStyle(color: YF.textDim, fontSize: 12),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : (_results?.isEmpty ?? true)
                        ? const Center(child: Text('No results.'))
                        : ListView.builder(
                            itemCount: _results!.length,
                            itemBuilder: (_, i) {
                              final r = _results![i];
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(vertical: 4),
                                leading: SizedBox(
                                  width: 46,
                                  height: 69,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(3),
                                    child: TmdbImage(r.posterPath, size: 'w92'),
                                  ),
                                ),
                                title: Text(r.year.isEmpty ? r.title : '${r.title} (${r.year})'),
                                subtitle: Text(r.overview, maxLines: 2, overflow: TextOverflow.ellipsis),
                                onTap: () => Navigator.of(context).pop(r),
                              );
                            },
                          ),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel'))],
    );
  }
}
