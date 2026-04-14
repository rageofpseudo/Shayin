import 'package:flutter/material.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'dart:io';
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

import 'search_page.dart'; // Pour accéder à LyricsPage

class RecorderPage extends StatefulWidget {
  final String serverUrl;
  const RecorderPage({required this.serverUrl, Key? key}) : super(key: key);

  @override
  _RecorderPageState createState() => _RecorderPageState();
}

class _RecorderPageState extends State<RecorderPage> {
  final FlutterSoundRecorder _recorder = FlutterSoundRecorder();
  bool _isRecording = false;

  // État de la reconnaissance
  // null = pas encore de résultat, true = trouvé, false = pas trouvé
  bool? _recognitionSuccess;
  bool _isRecognizing = false; // true pendant que le serveur tourne
  Map<String, dynamic>? _recognizedSong; // données de la chanson trouvée

  @override
  void initState() {
    super.initState();
    _initRecorder();
  }

  Future<void> _initRecorder() async {
    var micStatus = await Permission.microphone.request();
    if (micStatus != PermissionStatus.granted) {
      print('❌ Microphone permission not granted');
      return;
    }
    await _recorder.openRecorder();
  }

  /// Gère le tap sur le bouton : démarre ou arrête l'enregistrement.
  /// Quand on arrête, on envoie directement au serveur.
  Future<void> _toggleRecording() async {
    if (_isRecording) {
      // ── Arrêt de l'enregistrement ─────────────────────────────────────
      final path = await _recorder.stopRecorder();
      setState(() {
        _isRecording = false;
        _isRecognizing = true; // on affiche un loader pendant l'envoi
        _recognitionSuccess = null;
        _recognizedSong = null;
      });

      if (path != null) {
        await _sendToServer(File(path));
      }
    } else {
      // ── Démarrage de l'enregistrement ─────────────────────────────────
      // On réinitialise le résultat précédent
      setState(() {
        _recognitionSuccess = null;
        _recognizedSong = null;
        _isRecognizing = false;
      });

      Directory tempDir = await getTemporaryDirectory();
      String path = '${tempDir.path}/snippet.aac';

      await _recorder.startRecorder(
        toFile: path,
        codec: Codec.aacADTS,
        sampleRate: 16000,
        numChannels: 1,
      );

      setState(() => _isRecording = true);
      print("🎙️ Recording started...");
    }
  }

  /// Envoie le fichier AAC au serveur Flask et parse la réponse JSON.
  Future<void> _sendToServer(File file) async {
    print("📤 Envoi de ${file.path} au serveur...");

    // On utilise widget.serverUrl (défini dans main.dart) — plus de hardcoding !
    // widget.serverUrl contient déjà l'URL complète avec /recognize
    // (passée depuis main.dart comme "${serverBaseUrl}/recognize")
    var request = http.MultipartRequest(
      "POST",
      Uri.parse(widget.serverUrl),
    );
    request.files.add(await http.MultipartFile.fromPath("file", file.path));

    try {
      var response = await request.send();
      var respStr = await response.stream.bytesToString();
      print("📥 Réponse serveur : $respStr");

      if (response.statusCode == 200) {
        final data = json.decode(respStr);

        // Le serveur renvoie { "found": true/false, "songmid": ..., "title": ..., ... }
        if (data["found"] == true) {
          // ACRCloud a reconnu → on cherche le songmid via /searchQQ
          final title  = data["title"]  ?? "";
          final artist = data["artist"] ?? "";
          final qqSong = await _searchOnQQ(title, artist);

          setState(() {
            _isRecognizing    = false;
            _recognitionSuccess = true;
            // On fusionne les infos ACRCloud + QQ Music dans un seul map
            _recognizedSong = {
              "title":     qqSong?["title"]     ?? title,
              "artist":    qqSong?["artist"]    ?? artist,
              "songmid":   qqSong?["id"],        // null si QQ Music n'a rien trouvé
              "album_pic": qqSong?["album_pic"] ?? "",
            };
          });
        } else {
          setState(() {
            _isRecognizing      = false;
            _recognitionSuccess = false;
          });
        }
      } else {
        print("❌ Erreur serveur : ${response.statusCode}");
        setState(() {
          _isRecognizing = false;
          _recognitionSuccess = false;
        });
      }
    } catch (e) {
      print("⚠️ Erreur réseau : $e");
      setState(() {
        _isRecognizing = false;
        _recognitionSuccess = false;
      });
    }
  }

  /// Nettoie le titre retourné par ACRCloud en retirant les parties entre parenthèses.
  /// Ex: "不舍（《斗罗大陆》动画片尾曲）(inst.)" → "不舍"
  String _cleanTitle(String title) {
    return title.replaceAll(RegExp(r'[\(（][^)）]*[\)）]'), '').trim();
  }

  /// Cherche la chanson sur QQ Music via le backend (/searchQQ).
  /// Essaie d'abord "titre artiste", puis juste le titre nettoyé en fallback.
  Future<Map<String, dynamic>?> _searchOnQQ(String title, String artist) async {
    final cleanedTitle = _cleanTitle(title);
    final baseUrl = widget.serverUrl.replaceAll("/recognize", "");

    for (final query in ["$cleanedTitle $artist", cleanedTitle]) {
      try {
        final res = await http.get(
          Uri.parse("$baseUrl/searchQQ?q=${Uri.encodeComponent(query)}"),
        );
        if (res.statusCode == 200) {
          final List results = json.decode(res.body);
          if (results.isNotEmpty) {
            print("✅ QQ Music trouvé pour '$query' : ${results[0]['title']}");
            return results[0] as Map<String, dynamic>;
          }
        }
        print("⚠️ QQ Music : aucun résultat pour '$query'");
      } catch (e) {
        print("❌ Erreur searchQQ : $e");
      }
    }
    return null;
  }

  /// Navigue vers la page de paroles pour la chanson reconnue.
  /// On refait un appel à /lyricsQQ (même logique que dans search_page.dart).
  ///
  /// Important : widget.serverUrl = "https://.../recognize" (avec le segment
  /// /recognize car c'est ce que main.dart passe à RecorderPage).
  /// Pour les autres endpoints (/lyricsQQ, /favorites, etc.) il faut retirer
  /// ce segment — d'où le replaceAll ci-dessous.
  Future<void> _openLyrics() async {
    if (_recognizedSong == null) return;

    final baseUrl = widget.serverUrl.replaceAll("/recognize", "");
    final songmid = _recognizedSong!["songmid"];
    final title   = _recognizedSong!["title"]     ?? "Unknown";
    final artist  = _recognizedSong!["artist"]    ?? "Unknown";
    final albumPic = _recognizedSong!["album_pic"] ?? "";

    final url = "$baseUrl/lyricsQQ"
        "?songmid=$songmid"
        "&title=${Uri.encodeComponent(title)}"
        "&artist=${Uri.encodeComponent(artist)}"
        "&album_pic=${Uri.encodeComponent(albumPic)}";

    // Retry jusqu'à 3 fois en cas de 5xx (cold start Render).
    // On attend 2 s entre chaque tentative pour laisser le serveur démarrer.
    http.Response? res;
    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        res = await http.get(Uri.parse(url));
        if (res.statusCode < 500) break; // succès ou erreur client → on sort
        print("⚠️ /lyricsQQ tentative $attempt : ${res.statusCode}");
        if (attempt < 3) await Future.delayed(const Duration(seconds: 2));
      } catch (e) {
        print("❌ Erreur réseau /lyricsQQ tentative $attempt : $e");
        if (attempt < 3) await Future.delayed(const Duration(seconds: 2));
      }
    }

    if (res == null || res.statusCode != 200) {
      print("❌ Erreur /lyricsQQ après 3 tentatives : ${res?.statusCode}");
      return;
    }

    final song = json.decode(res.body);
    song["songmid"]   = songmid;
    song["title"]     = title;
    song["artist"]    = artist;
    song["album_pic"] = albumPic;

    Navigator.push(
      context,
      MaterialPageRoute(
        // On passe baseUrl (sans /recognize) à LyricsPage pour que
        // ses appels /favorites/... fonctionnent correctement.
        builder: (_) => LyricsPage(song: song, serverUrl: baseUrl),
      ),
    );
  }

  @override
  void dispose() {
    _recorder.closeRecorder();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // UI
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blueAccent,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // ── Texte d'instruction ──────────────────────────────────────
            Text(
              _isRecording
                  ? "Listening... tap to stop"
                  : "Tap to recognize a song",
              style: TextStyle(
                color: Colors.white.withOpacity(0.85),
                fontSize: 16,
                letterSpacing: 0.5,
              ),
            ),
            SizedBox(height: 32),

            // ── Bouton principal (micro) ─────────────────────────────────
            GestureDetector(
              onTap: _isRecognizing ? null : _toggleRecording,
              child: AnimatedContainer(
                duration: Duration(milliseconds: 300),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isRecording ? Colors.red : Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: _isRecording
                          ? Colors.red.withOpacity(0.5)
                          : Colors.black26,
                      blurRadius: _isRecording ? 24 : 10,
                      offset: Offset(0, 5),
                    )
                  ],
                ),
                padding: EdgeInsets.all(40),
                child: Icon(
                  _isRecording ? Icons.stop : Icons.mic,
                  size: 60,
                  color: _isRecording ? Colors.white : Colors.blueAccent,
                ),
              ),
            ),

            SizedBox(height: 40),

            // ── Zone de résultat ─────────────────────────────────────────
            _buildResultSection(),
          ],
        ),
      ),
    );
  }

  /// Construit la partie basse de l'écran selon l'état actuel.
  Widget _buildResultSection() {
    // Pendant l'envoi au serveur
    if (_isRecognizing) {
      return Column(
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 16),
          Text(
            "Recognizing...",
            style: TextStyle(color: Colors.white, fontSize: 15),
          ),
        ],
      );
    }

    // Chanson reconnue ✅
    if (_recognitionSuccess == true && _recognizedSong != null) {
      final albumPic = _recognizedSong!["album_pic"] ?? "";
      final title = _recognizedSong!["title"] ?? "Unknown";
      final artist = _recognizedSong!["artist"] ?? "Unknown";

      return Container(
        margin: EdgeInsets.symmetric(horizontal: 32),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(color: Colors.black26, blurRadius: 12, offset: Offset(0, 4))
          ],
        ),
        child: Column(
          children: [
            // Pochette d'album
            if (albumPic.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                child: Image.network(
                  albumPic,
                  height: 160,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    height: 80,
                    color: Colors.grey[200],
                    child: Icon(Icons.music_note, size: 48, color: Colors.grey),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 4),
                  Text(
                    artist,
                    style: TextStyle(fontSize: 15, color: Colors.grey[600]),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 16),
                  // Si on a un songmid → on peut afficher les paroles directement
                  // Sinon → on propose d'aller chercher manuellement dans l'onglet Search
                  if (_recognizedSong!["songmid"] != null)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blueAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      ),
                      icon: Icon(Icons.lyrics_outlined),
                      label: Text("View Lyrics"),
                      onPressed: _openLyrics,
                    )
                  else
                    Column(
                      children: [
                        Text(
                          "Lyrics not found on QQ Music",
                          style: TextStyle(color: Colors.grey[600], fontSize: 13),
                        ),
                        SizedBox(height: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Colors.blueAccent),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: Icon(Icons.search, color: Colors.blueAccent),
                          label: Text("Search manually",
                              style: TextStyle(color: Colors.blueAccent)),
                          // Redirige vers l'onglet Search — l'utilisateur peut taper le titre
                          onPressed: () {
                            DefaultTabController.of(context)?.animateTo(1);
                          },
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Pas trouvé ❌
    if (_recognitionSuccess == false) {
      return Column(
        children: [
          Icon(Icons.music_off, size: 48, color: Colors.white54),
          SizedBox(height: 12),
          Text(
            "Song not recognized.\nTry again in a quieter place.",
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 15),
          ),
        ],
      );
    }

    // État initial — rien à afficher
    return SizedBox.shrink();
  }
}
