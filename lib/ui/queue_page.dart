import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

class QueuePage extends StatelessWidget {
  const QueuePage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final queue = lib.queue;
    return Scaffold(
      appBar: AppBar(title: const Text('Playback queue'), backgroundColor: YF.background),
      body: queue.isEmpty
          ? const Center(child: Text('Your queue is empty.', style: TextStyle(color: YF.textDim)))
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: YF.gutter, vertical: 16),
              itemCount: queue.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      FilledButton.icon(
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Play queue'),
                        onPressed: () => openPlayer(context, queue.first),
                      ),
                      const Text('The queue clears when you close Solacium.', style: TextStyle(color: YF.textDim)),
                    ]),
                  );
                }
                final i = index - 1;
                final target = queue[i];
                return ListTile(
                  key: ValueKey(target.path),
                  contentPadding: EdgeInsets.zero,
                  leading: Text('$index'),
                  title: Text([target.item.title, ?target.episode?.code].join(' · ')),
                  onTap: () => openPlayer(context, target),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: 'Move up',
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: i == 0 ? null : () => lib.moveQueued(i, i - 1),
                    ),
                    IconButton(
                      tooltip: 'Move down',
                      icon: const Icon(Icons.arrow_downward),
                      onPressed: i == queue.length - 1 ? null : () => lib.moveQueued(i, i + 1),
                    ),
                    IconButton(
                      tooltip: 'Remove from queue',
                      icon: const Icon(Icons.close),
                      onPressed: () => lib.removeQueued(target.path),
                    ),
                  ]),
                );
              },
            ),
    );
  }
}
