import 'package:flutter/material.dart';

import '../core/library.dart';
import '../core/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Browse the library by genre: pick one at the top, see its movies and TV shows below.
class GenresPage extends StatefulWidget {
  const GenresPage({super.key});

  @override
  State<GenresPage> createState() => _GenresPageState();
}

class _GenresPageState extends State<GenresPage> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final byGenre = groupByGenre(LibraryScope.of(context).items);
    final genres = byGenre.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    // A rescan or refresh can remove the genre that was picked.
    final selected = byGenre.containsKey(_selected) ? _selected : genres.firstOrNull;
    final items = [...?byGenre[selected]]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    return Scaffold(
      appBar: AppBar(title: const Text('Genres'), backgroundColor: YF.background),
      body: genres.isEmpty
          ? const Center(
              child: Text('Genres appear here once Solacium has details for your titles.',
                  style: TextStyle(color: YF.textDim)))
          : CustomScrollView(
              // Start at the top again when another genre is picked.
              key: ValueKey(selected),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(YF.gutter, 16, YF.gutter, 0),
                  sliver: SliverToBoxAdapter(
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final g in genres)
                        ChoiceChip(
                          label: Text('$g (${byGenre[g]!.length})'),
                          selected: g == selected,
                          showCheckmark: false,
                          selectedColor: YF.accent,
                          backgroundColor: YF.surface,
                          onSelected: (_) => setState(() => _selected = g),
                        ),
                    ]),
                  ),
                ),
                ..._section('Movies', items.where((i) => !i.isShow).toList()),
                ..._section('TV Shows', items.where((i) => i.isShow).toList()),
                const SliverToBoxAdapter(child: SizedBox(height: 40)),
              ],
            ),
    );
  }

  List<Widget> _section(String title, List<LibraryItem> items) => [
        if (items.isNotEmpty) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(YF.gutter, 28, YF.gutter, 14),
            sliver: SliverToBoxAdapter(
              child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: YF.gutter),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 184, childAspectRatio: 2 / 3, crossAxisSpacing: 14, mainAxisSpacing: 18),
              itemCount: items.length,
              itemBuilder: (_, i) => PosterCard(items[i], key: ValueKey(items[i].id)),
            ),
          ),
        ],
      ];
}
