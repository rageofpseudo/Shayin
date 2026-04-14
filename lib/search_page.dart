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
    final res = await http.get(
      Uri.parse("${widget.serverUrl}/searchQQ?q=${Uri.encodeComponent(query)}"),
    );
    if (res.statusCode == 200) {
      final data = json.decode(res.body);
      setState(() => _results = data);
    } else {
      print("❌ Search failed: ${res.statusCode}");
    }
  }

  void _openLyrics(String songmid) async {
    //final res = await http.get(Uri.parse("http://10.192.51.198:5000/lyricsQQ?songmid=$songmid"));
    final song = _results.firstWhere((s) => s['id'].toString() == songmid);
    final title = song['title'] ?? 'Unknown';
    final artist = song['artist'] ?? 'Unknown';
    final albumPic = song['album_pic'] ?? '';

    final res = await http.get(Uri.parse(
      "${widget.serverUrl}/lyricsQQ?songmid=$songmid&title=${Uri.encodeComponent(title)}&artist=${Uri.encodeComponent(artist)}&album_pic=${Uri.encodeComponent(albumPic)}"  
    ));

    if (res.statusCode == 200) {
      final song = json.decode(res.body);
      song['songmid'] = songmid; // songmid needed for fav
      song['title'] = title;
      song['artist'] = artist;
      song['album_pic'] = albumPic; 

      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => LyricsPage(song: song, serverUrl: widget.serverUrl)),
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
                    leading: song['album_pic'] != null
                        ? Image.network(song['album_pic'], width: 50, height: 50, fit: BoxFit.cover)
                        : Icon(Icons.music_note),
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


class LyricsPage extends StatefulWidget {
  final Map<String, dynamic> song;
  final String serverUrl;
  
  const LyricsPage({super.key, required this.song, required this.serverUrl});

  @override
  _LyricsPageState createState() => _LyricsPageState();
}


class _LyricsPageState extends State<LyricsPage> {
  bool _isFavorite = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _checkIfFavorite();
  }


  Future<void> _checkIfFavorite() async {
    try {
      final songmid = widget.song['songmid'];
      final res = await http.get(
        Uri.parse("${widget.serverUrl}/favorites/check/$songmid")
      );
      
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        setState(() {
          _isFavorite = data['is_favorite'] ?? false;
          _isLoading = false;
        });
      }
    } catch (e) {
      print("❌ Error checking favorite: $e");
      setState(() => _isLoading = false);
    }
  }

   Future<void> _toggleFavorite() async {
    final songmid = widget.song['songmid'];
    final title = widget.song['title'] ?? widget.song['song_name'] ?? 'Unknown';
    final artist = widget.song['artist'] ?? 'Unknown';
    final albumPic = widget.song['album_pic'] ?? ''; 

    try {
      if (_isFavorite) {
        // Retire des favoris
        await http.delete(
          Uri.parse("${widget.serverUrl}/favorites/$songmid")
        );
        setState(() => _isFavorite = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Removed from favorites')),
        );
      } else {
        // Ajoute aux favoris
        await http.post(
          Uri.parse("${widget.serverUrl}/favorites"),
          headers: {"Content-Type": "application/json"},
          body: json.encode({
            "songmid": songmid,
            "title": title,
            "artist": artist,
            "album_pic": albumPic,
          }),
        );
        setState(() => _isFavorite = true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added to favorites ❤️')),
        );
      }
    } catch (e) {
      print("❌ Error toggling favorite: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<dynamic> lyricsLines = widget.song["lyrics_lines"] ?? [];

    return Scaffold(
      appBar: AppBar(
        // ignore: prefer_interpolation_to_compose_strings
        title: Text( widget.song["title"]+ ' - ' + widget.song["artist"] ?? "Lyrics"),
        backgroundColor: Colors.deepPurple,
        actions: [
          // ⭐ BOUTON FAVORI
          _isLoading
              ? Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                )
              : IconButton(
                  icon: Icon(
                    _isFavorite ? Icons.favorite : Icons.favorite_border,
                  ),
                  color: _isFavorite ? Colors.red : Colors.white,
                  iconSize: 28,
                  onPressed: _toggleFavorite,
                ),
        ],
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
                  padding: const EdgeInsets.only(bottom: 18.0),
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
                      SizedBox(height: 4),
                      // English (normal)
                      Text(
                        line["translation"] ?? "",
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey[700],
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


