import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class SongSearchPage extends StatefulWidget {
  final String serverUrl;

  const SongSearchPage({required this.serverUrl, Key? key}) : super(key: key);
  @override
  _SongSearchPageState createState() => _SongSearchPageState();
}

class _SongSearchPageState extends State<SongSearchPage> {
  final TextEditingController _controller = TextEditingController();
  List<dynamic> _results = [];

  Future<void> _searchSongs(String query) async {
    final res = await http.get(Uri.parse("http://10.192.51.198:5000/search?q=$query"));
    if (res.statusCode == 200) {
      setState(() => _results = json.decode(res.body));
    }
  }

  void _openLyrics(int songId) async {
    final res = await http.get(Uri.parse("http://10.192.51.198:5000/lyrics/$songId"));
    if (res.statusCode == 200) {
      final song = json.decode(res.body);
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => LyricsPage(song: song)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Search Songs")),
      body: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _controller,
              decoration: InputDecoration(
                hintText: "Enter song title...",
                suffixIcon: IconButton(
                  icon: Icon(Icons.search),
                  onPressed: () => _searchSongs(_controller.text),
                ),
              ),
            ),
            SizedBox(height: 20),
            Expanded(
              child: ListView.builder(
                itemCount: _results.length,
                itemBuilder: (context, index) {
                  final song = _results[index];
                  return ListTile(
                    title: Text(song["song_name"]),
                    onTap: () => _openLyrics(song["song_id"]),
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

class LyricsPage extends StatelessWidget {
  final Map<String, dynamic> song;
  const LyricsPage({super.key, required this.song});

  @override
  Widget build(BuildContext context) {
    final List<dynamic> lyricsLines = song["lyrics_lines"] ?? [];

    return Scaffold(
      appBar: AppBar(title: Text(song["song_name"] ?? "Lyrics")),
      body: lyricsLines.isEmpty
          ? Center(child: Text("No lyrics found."))
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: LyricsView(lyrics: lyricsLines),
            ),
    );
  }
}



class LyricsView extends StatelessWidget {
  final List<dynamic> lyrics;

  const LyricsView({super.key, required this.lyrics});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: lyrics.length,
      itemBuilder: (context, index) {
        final line = lyrics[index];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 16.0),
          //padding: const EdgeInsets.symmetric(vertical: 4.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                line["hanzi"]!,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.only(left: 6.0),
                child: Text(
                  line["pinyin"] ?? "",
                  style: const TextStyle(fontSize: 16, fontStyle: FontStyle.italic, color: Colors.black87, height: 1.4),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
