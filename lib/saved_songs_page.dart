import 'package:flutter/material.dart';

import 'api.dart';
import 'lyrics_page.dart';
import 'models.dart';
import 'song_tile.dart';

/// Favoris et historique : même liste, seules les actions changent.
class SavedSongsPage extends StatefulWidget {
  const SavedSongsPage({super.key, required this.api, required this.favorites});

  final ShayinApi api;
  final bool favorites;

  @override
  State<SavedSongsPage> createState() => _SavedSongsPageState();
}

class _SavedSongsPageState extends State<SavedSongsPage> {
  late Future<List<Song>> _songs = _fetch();

  Future<List<Song>> _fetch() =>
      widget.favorites ? widget.api.favorites() : widget.api.history();

  Future<void> _reload() async {
    if (!mounted) return;
    setState(() {
      _songs = _fetch();
    });
    await _songs.catchError((_) => <Song>[]);
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Server error, try again')));
    }
    await _reload();
  }

  Future<void> _open(Song song) async {
    // Comme avant : seul l'onglet Favoris ajoute lui-même à l'historique.
    if (widget.favorites) {
      widget.api.addHistory(song).ignore();
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LyricsPage(api: widget.api, song: song),
      ),
    );
    await _reload();
  }

  Future<void> _confirmClear() async {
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
    if (ok == true) await _run(widget.api.clearHistory);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.favorites ? 'Favorites' : 'History'),
        actions: [
          if (!widget.favorites)
            IconButton(
              tooltip: 'Clear history',
              icon: const Icon(Icons.delete_sweep),
              onPressed: _confirmClear,
            ),
        ],
      ),
      body: FutureBuilder<List<Song>>(
        future: _songs,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final songs = snapshot.data ?? [];
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              children: [
                if (snapshot.hasError || songs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(48),
                    child: Text(
                      snapshot.hasError
                          ? 'Could not reach the server. Pull to retry.'
                          : widget.favorites
                          ? 'No favorites yet'
                          : 'No history yet',
                      textAlign: TextAlign.center,
                    ),
                  ),
                for (final song in songs)
                  SongTile(
                    song,
                    onTap: () => _open(song),
                    trailing: widget.favorites && song.songmid != null
                        ? IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _run(
                              () => widget.api.removeFavorite(song.songmid!),
                            ),
                          )
                        : null,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
