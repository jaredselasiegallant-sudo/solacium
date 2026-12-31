import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/metadata_source.dart';
import '../core/models.dart';
import '../core/tmdb.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'widgets.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final search = TextEditingController();
  MediaKind kind = MediaKind.movie;
  Tmdb? api;
  Future<List<SearchResult>>? results;
  String query = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final config = LibraryScope.of(context).config;
    if (api?.key != config.effectiveTmdbKey || api?.language != config.language) {
      api?.close();
      api = LibraryScope.read(context).tmdb;
      _load();
    }
  }

  void _load() {
    query = search.text.trim();
    results = query.isEmpty ? api?.popular(kind) : api?.search(query, kind);
  }

  @override
  void dispose() {
    api?.close();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final local = {
      for (final item in LibraryScope.of(context).items)
        if (item.kind == kind && item.meta?.tmdbId != null) '${item.meta!.tmdbId}': item,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Discover'), backgroundColor: YF.background),
      body: api == null
          ? Center(
              child: FilledButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage())),
                child: const Text('Set up TMDB in Settings'),
              ),
            )
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: YF.gutter, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: search,
                    onSubmitted: (_) => setState(_load),
                    decoration: InputDecoration(
                      hintText: 'Search TMDB',
                      prefixIcon: IconButton(
                        tooltip: 'Search',
                        icon: const Icon(Icons.search),
                        onPressed: () => setState(_load),
                      ),
                      suffixIcon: IconButton(
                        tooltip: 'Show popular titles',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          search.clear();
                          setState(_load);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final k in MediaKind.values)
                        ChoiceChip(
                          label: Text(k == MediaKind.movie ? 'Movies' : 'TV Shows'),
                          selected: kind == k,
                          showCheckmark: false,
                          selectedColor: YF.accent,
                          onSelected: (_) => setState(() {
                            kind = k;
                            _load();
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    query.isEmpty ? 'Popular on TMDB' : 'Results for “$query”',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: FutureBuilder<List<SearchResult>>(
                      future: results,
                      builder: (_, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        if (snapshot.hasError) {
                          return Center(
                            child: OutlinedButton(
                              onPressed: () => setState(_load),
                              child: const Text('Could not load TMDB titles. Retry'),
                            ),
                          );
                        }
                        final hits = snapshot.data!;
                        if (hits.isEmpty) return const Center(child: Text('No matching titles.'));
                        return ListView.builder(
                          itemCount: hits.length,
                          itemBuilder: (_, i) {
                            final hit = hits[i];
                            final item = local[hit.id];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 18),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 90,
                                    height: 135,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: TmdbImage(hit.posterPath, placeholder: TitlePlaceholder(hit.title)),
                                    ),
                                  ),
                                  const SizedBox(width: 18),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          [hit.title, if (hit.year.isNotEmpty) hit.year].join(' · '),
                                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                                        ),
                                        Text(
                                          hit.overview,
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: YF.textDim),
                                        ),
                                        if (item != null)
                                          TextButton(
                                            onPressed: () => openDetails(context, item),
                                            child: const Text('In your library'),
                                          )
                                        else
                                          TextButton(
                                            onPressed: () async {
                                              final type = hit.kind == MediaKind.movie ? 'movie' : 'tv';
                                              try {
                                                if (await launchUrl(
                                                  Uri.https('www.themoviedb.org', '/$type/${hit.id}'),
                                                )) {
                                                  return;
                                                }
                                              } catch (_) {
                                                // A desktop browser may be unavailable.
                                              }
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(content: Text('Could not open TMDB.')),
                                                );
                                              }
                                            },
                                            child: const Text('View on TMDB'),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
