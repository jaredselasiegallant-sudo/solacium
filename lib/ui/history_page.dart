import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final history = LibraryScope.of(context).history;
    final dates = MaterialLocalizations.of(context);
    final completed = history.where((t) => t.progress!.finished).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Viewing history'), backgroundColor: YF.background),
      body: history.isEmpty
          ? const Center(child: Text('Movies and episodes you play or mark watched will appear here.',
              style: TextStyle(color: YF.textDim)))
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: YF.gutter, vertical: 16),
              itemCount: history.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text('$completed watched · ${history.length - completed} in progress',
                        style: const TextStyle(color: YF.textDim)),
                  );
                }
                final target = history[index - 1];
                final record = target.progress!;
                final date = dates.formatMediumDate(record.updated.toLocal());
                final status = record.finished ? 'Watched' : '${(record.fraction * 100).round()}%';
                final episode = target.episode;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.play_circle_outline),
                  title: Text([target.item.title, ?episode?.code].join(' · ')),
                  subtitle: Text('$date · $status'),
                  onTap: () => openPlayer(context, target, fromStart: record.finished),
                  trailing: IconButton(
                    tooltip: 'Details',
                    icon: const Icon(Icons.info_outline),
                    onPressed: () => openDetails(context, target.item),
                  ),
                );
              },
            ),
    );
  }
}
