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
    final res = await http.get(Uri.parse("http://10.192.51.198:5000/searchQQ?q=$query"));
    if (res.statusCode == 200) {
      final data = json.decode(res.body);
      setState(() => _results = data);
    } else {
      print("❌ Search failed: ${res.statusCode}");
    }
  }

  void _openLyrics(String songmid) async {
    final res = await http.get(Uri.parse("http://10.192.51.198:5000/lyricsQQ?songmid=$songmid"));
    if (res.statusCode == 200) {
      final song = json.decode(res.body);
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => LyricsPage(song: song)),
      );
    } else {
      print("❌ Lyrics fetch failed: ${res.statusCode}");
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
                    title: Text(song['title'] ?? 'Unknown title'),
                    subtitle: Text(song['artist'] ?? 'Unknown artist'),
                    onTap: () => _openLyrics(song['id'].toString()),
                  );
                }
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
      appBar: AppBar(
        title: Text(song["song_name"] ?? "Lyrics"),
        backgroundColor: Colors.deepPurple,
      ),
      body: lyricsLines.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.music_off, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text("No lyrics found.", style: TextStyle(fontSize: 18)),
                ],
              ),
            )
          : ListView.builder(
              padding: EdgeInsets.all(16),
              itemCount: lyricsLines.length,
              itemBuilder: (context, index) {
                final line = lyricsLines[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Hanzi (gros et gras)
                      Text(
                        line["hanzi"] ?? "",
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                          height: 1.3,
                        ),
                      ),
                      SizedBox(height: 4),
                      // Pinyin (plus petit, italique)
                      Text(
                        line["pinyin"] ?? "",
                        style: TextStyle(
                          fontSize: 16,
                          fontStyle: FontStyle.italic,
                          color: Colors.black54,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}


