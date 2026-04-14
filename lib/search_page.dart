import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class SongSearchPage extends StatefulWidget {
  final String serverUrl;
  // Requête pré-remplie (optionnelle) — utilisée depuis LyricsPage pour
  // lancer une recherche directement avec le titre exact de la chanson.
  final String? initialQuery;

  const SongSearchPage({required this.serverUrl, this.initialQuery, Key? key}) : super(key: key);
  @override
  _SongSearchPageState createState() => _SongSearchPageState();
}

class _SongSearchPageState extends State<SongSearchPage> {
  final TextEditingController _controller = TextEditingController();
  List<dynamic> _results = [];

  @override
  void initState() {
    super.initState();
    // Si on arrive depuis LyricsPage avec un titre pré-rempli,
    // on le met dans le champ et on lance la recherche immédiatement.
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _controller.text = widget.initialQuery!;
      // WidgetsBinding.addPostFrameCallback assure que le build initial
      // est terminé avant de déclencher le setState interne à _searchSongs.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _searchSongs(widget.initialQuery!);
      });
    }
  }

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
    final songData = _results.firstWhere((s) => s['id'].toString() == songmid);
    final title    = songData['title']     ?? 'Unknown';
    final artist   = songData['artist']    ?? 'Unknown';
    final albumPic = songData['album_pic'] ?? '';

    final url = "${widget.serverUrl}/lyricsQQ"
        "?songmid=$songmid"
        "&title=${Uri.encodeComponent(title)}"
        "&artist=${Uri.encodeComponent(artist)}"
        "&album_pic=${Uri.encodeComponent(albumPic)}";

    // Retry jusqu'à 3 fois en cas de 5xx (cold start Render).
    http.Response? res;
    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        res = await http.get(Uri.parse(url));
        if (res.statusCode < 500) break;
        print("⚠️ /lyricsQQ tentative $attempt : ${res.statusCode}");
        if (attempt < 3) await Future.delayed(const Duration(seconds: 2));
      } catch (e) {
        print("❌ Erreur réseau /lyricsQQ tentative $attempt : $e");
        if (attempt < 3) await Future.delayed(const Duration(seconds: 2));
      }
    }

    if (res == null || res.statusCode != 200) {
      print("❌ Lyrics fetch failed après 3 tentatives : ${res?.statusCode}");
      return;
    }

    final song = json.decode(res.body);
    song['songmid']   = songmid;
    song['title']     = title;
    song['artist']    = artist;
    song['album_pic'] = albumPic;

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LyricsPage(song: song, serverUrl: widget.serverUrl)),
    );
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
                    leading: song['album_pic'] != null && song['album_pic'].toString().isNotEmpty
                        ? Image.network(
                            song['album_pic'],
                            width: 50,
                            height: 50,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(Icons.music_note),
                          )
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

  /// Ouvre SongSearchPage avec le titre exact de la chanson pré-rempli.
  /// L'utilisateur peut ainsi retrouver d'autres versions si les paroles
  /// affichées ne correspondent pas à la bonne chanson.
  void _searchWithExactTitle() {
    final title = widget.song["title"] ?? "";
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SongSearchPage(
          serverUrl: widget.serverUrl,
          initialQuery: title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<dynamic> lyricsLines = widget.song["lyrics_lines"] ?? [];

    return Scaffold(
      // Bouton flottant en bas à droite : recherche avec le titre exact
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _searchWithExactTitle,
        backgroundColor: Colors.deepPurple,
        icon: Icon(Icons.search, color: Colors.white),
        label: Text(
          "Search this title",
          style: TextStyle(color: Colors.white),
        ),
      ),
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
              // padding bottom élargi pour ne pas cacher la dernière ligne
              // derrière le FloatingActionButton
              padding: EdgeInsets.fromLTRB(16, 16, 16, 88),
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


