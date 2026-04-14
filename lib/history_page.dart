
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'search_page.dart';


class HistoryPage extends StatefulWidget {
  final String serverUrl;
  const HistoryPage({required this.serverUrl, Key? key}) : super(key: key);

  @override
  _HistoryPageState createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<dynamic> _history = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final res = await http.get(Uri.parse("${widget.serverUrl}/history"));
    if (res.statusCode == 200) {
      setState(() {
        _history = json.decode(res.body);

        print("📜 History loaded: ${_history.length} items"); // DEBUG
        _history.forEach((h) => print("  - ${h['title']} by ${h['artist']}")); // DEBUG

        _isLoading = false;
      });
    }
  }

  @override
  void didUpdateWidget(HistoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadHistory();
  }

   // ALTERNATIVE: Utilise cette méthode si didUpdateWidget ne marche pas
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Recharge uniquement si c'est visible
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      _loadHistory();
    }
  }


  Future<void> _clearHistory() async {
    await http.delete(Uri.parse("${widget.serverUrl}/history"));
    _loadHistory();
  }

  // ✅ BON - Envoie title et artist dans l'URL
void _openLyrics(String songmid, String title, String artist, String albumPic) async {
  print("📖 Opening from history: $title - $artist (songmid: $songmid)"); // Debug
  
  final res = await http.get(Uri.parse(
      "${widget.serverUrl}/lyricsQQ?songmid=$songmid&title=${Uri.encodeComponent(title)}&artist=${Uri.encodeComponent(artist)}&album_pic=${Uri.encodeComponent(albumPic)}"  // ✅ Passe l'image
  ));
  
  if (res.statusCode == 200) {
    final song = json.decode(res.body);
    song['songmid'] = songmid;
    song['title'] = title;
    song['artist'] = artist;
    song['album_pic'] = albumPic;  
    
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LyricsPage(
        song: song,
        serverUrl: widget.serverUrl,
      )),
    );
    
    // Recharge l'historique après retour
    _loadHistory();
  } else {
    print("❌ Lyrics fetch failed: ${res.statusCode}");
  }
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('History'),
        backgroundColor: Colors.blue,
        actions: [
          if (_history.isNotEmpty)
            IconButton(
              icon: Icon(Icons.delete_sweep),
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Clear History'),
                    content: Text('Delete all history?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () {
                          _clearHistory();
                          Navigator.pop(ctx);
                        },
                        child: Text('Clear', style: TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator())
          : _history.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.history, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text("No history yet", style: TextStyle(fontSize: 18)),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: _history.length,
                  itemBuilder: (context, index) {
                    final song = _history[index];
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
                        title: Text(
                          song['title'] ?? 'Unknown',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(song['artist'] ?? 'Unknown'),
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