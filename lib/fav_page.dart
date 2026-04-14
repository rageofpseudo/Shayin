import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'search_page.dart';


class FavoritesPage extends StatefulWidget {
  final String serverUrl;
  const FavoritesPage({required this.serverUrl, Key? key}) : super(key: key);

  @override
  _FavoritesPageState createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  List<dynamic> _favorites = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  Future<void> _loadFavorites() async {
    final res = await http.get(Uri.parse("${widget.serverUrl}/favorites"));
    if (res.statusCode == 200) {
      setState(() {
        _favorites = json.decode(res.body);
        _isLoading = false;
      });
    }
  }

  Future<void> _removeFavorite(String songmid) async {
    await http.delete(Uri.parse("${widget.serverUrl}/favorites/$songmid"));
    _loadFavorites();
  }

  void _openLyrics(String songmid, String title, String artist, String albumPic) async {
    //final res = await http.get(Uri.parse("${widget.serverUrl}/lyricsQQ?songmid=$songmid"));
    final res = await http.get(Uri.parse(
      //"${widget.serverUrl}/lyricsQQ?songmid=$songmid&title=${Uri.encodeComponent(title)}&artist=${Uri.encodeComponent(artist)}"
      "${widget.serverUrl}/lyricsQQ?songmid=$songmid&title=${Uri.encodeComponent(title)}&artist=${Uri.encodeComponent(artist)}&album_pic=${Uri.encodeComponent(albumPic)}"  

    ));

  


    if (res.statusCode == 200) {
      final song = json.decode(res.body);
      song['songmid'] = songmid;
      song['title'] = title;
      song['artist'] = artist;
      song['album_pic'] = albumPic;
      
      // Ajoute à l'historique
      await http.post(
        Uri.parse("${widget.serverUrl}/history"),
        headers: {"Content-Type": "application/json"},
        body: json.encode({
          "songmid": songmid,
          "title": title,
          "artist": artist,
          "album_pic": albumPic,
          "viewed_at": DateTime.now().toIso8601String(),
        }),
      );
      
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => LyricsPage(song: song, serverUrl: widget.serverUrl)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Favorites'),
        backgroundColor: Colors.red,
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator())
          : _favorites.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.favorite_border, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text("No favorites yet", style: TextStyle(fontSize: 18)),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: _favorites.length,
                  itemBuilder: (context, index) {
                    final song = _favorites[index];
                    final albumPic = song['album_pic'] ?? '';
                    return Card(
                      margin: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                      child: ListTile(
                        leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: albumPic.isNotEmpty
                                ? Image.network(
                                    albumPic,
                                    width: 56,
                                    height: 56,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) {
                                      return Container(
                                        width: 56,
                                        height: 56,
                                        color: Colors.grey[300],
                                        child: Icon(Icons.music_note, color: Colors.grey),
                                      );
                                    },
                                  )
                                : Container(
                                    width: 56,
                                    height: 56,
                                    color: Colors.grey[300],
                                    child: Icon(Icons.music_note, color: Colors.grey),
                                  ),
                        ),
                        title: Text(song['title'] ?? 'Unknown'),
                        subtitle: Text(song['artist'] ?? 'Unknown'),
                        trailing: IconButton(
                          icon: Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _removeFavorite(song['songmid']),
                        ),
                        onTap: () => _openLyrics(
                          song['songmid'],
                          song['title'],
                          song['artist'],
                          albumPic,
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}