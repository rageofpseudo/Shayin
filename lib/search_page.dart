import 'package:flutter/material.dart';

import 'lyrics_page.dart';
import 'models.dart';
import 'services.dart';
import 'song_tile.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.services, this.initialQuery});

  final Services services;
  final String? initialQuery;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final _controller = TextEditingController(text: widget.initialQuery);
  Future<List<Song>>? _results;

  @override
  void initState() {
    super.initState();
    _search();
  }

  void _search() {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _results = widget.services.sources.search(query);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search songs')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Song title, artist…',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: _search,
                ),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Song>>(
              future: _results,
              builder: (context, snapshot) {
                if (_results == null) return const SizedBox.shrink();
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return const Center(child: Text('Search failed. Try again.'));
                }
                final songs = snapshot.data!;
                if (songs.isEmpty) {
                  return const Center(child: Text('No results'));
                }
                return ListView.builder(
                  itemCount: songs.length,
                  itemBuilder: (context, i) => SongTile(
                    songs[i],
                    onTap: () => openLyrics(context, widget.services, songs[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
