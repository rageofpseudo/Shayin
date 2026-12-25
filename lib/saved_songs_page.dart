import 'package:flutter/material.dart';

import 'lyrics_page.dart';
import 'services.dart';
import 'song_tile.dart';

/// Favoris et historique : même liste, seules les actions changent.
class SavedSongsPage extends StatelessWidget {
  const SavedSongsPage({
    super.key,
    required this.services,
    required this.favorites,
  });

  final Services services;
  final bool favorites;

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear history?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok == true) services.library.clearHistory();
  }

  @override
  Widget build(BuildContext context) {
    final library = services.library;
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final songs = favorites ? library.favorites : library.history;
        return Scaffold(
          appBar: AppBar(
            title: Text(favorites ? 'Favorites' : 'History'),
            actions: [
              if (!favorites && songs.isNotEmpty)
                IconButton(
                  tooltip: 'Clear history',
                  icon: const Icon(Icons.delete_sweep),
                  onPressed: () => _confirmClear(context),
                ),
            ],
          ),
          body: songs.isEmpty
              ? Center(
                  child: Text(
                    favorites ? 'No favorites yet' : 'No history yet',
                  ),
                )
              : ListView.builder(
                  itemCount: songs.length,
                  itemBuilder: (context, i) {
                    final song = songs[i];
                    return SongTile(
                      song,
                      onTap: () => openLyrics(context, services, song),
                      trailing: favorites
                          ? IconButton(
                              tooltip: 'Remove',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => library.toggleFavorite(song),
                            )
                          : null,
                    );
                  },
                ),
        );
      },
    );
  }
}
