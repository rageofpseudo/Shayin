import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'api.dart';
import 'lyrics_page.dart';
import 'matching.dart';
import 'models.dart';
import 'song_tile.dart';

class RecorderPage extends StatefulWidget {
  const RecorderPage({super.key, required this.api});

  final ShayinApi api;

  @override
  State<RecorderPage> createState() => _RecorderPageState();
}

enum _Status { idle, listening, searching, notFound, error, noMicrophone }

class _RecorderPageState extends State<RecorderPage> {
  /// Assez long pour ACRCloud, et plus besoin de viser le bouton « stop ».
  static const _listenFor = Duration(seconds: 10);

  final _recorder = FlutterSoundRecorder();
  _Status _status = _Status.idle;
  Song? _song;
  Timer? _autoStop;
  DateTime? _startedAt;

  Future<void> _start() async {
    try {
      // Demandé au premier appui : un refus peut ainsi être corrigé ensuite.
      if (!(await Permission.microphone.request()).isGranted) {
        setState(() => _status = _Status.noMicrophone);
        return;
      }
      if (_recorder.isStopped) await _recorder.openRecorder();
      final dir = await getTemporaryDirectory();
      await _recorder.startRecorder(
        toFile: '${dir.path}/snippet.aac',
        codec: Codec.aacADTS,
        sampleRate: 44100,
        bitRate: 128000,
        numChannels: 1,
      );
      if (!mounted) return;
      _startedAt = DateTime.now();
      _autoStop = Timer(_listenFor, _stop);
      setState(() {
        _status = _Status.listening;
        _song = null;
      });
    } catch (e) {
      debugPrint('Recording failed: $e');
      if (mounted) setState(() => _status = _Status.error);
    }
  }

  Future<void> _stop() async {
    if (_status != _Status.listening) return;
    _autoStop?.cancel();
    setState(() => _status = _Status.searching);
    try {
      final path = await _recorder.stopRecorder();
      final data = await widget.api.recognize(path!);
      if (!mounted) return;
      if (data == null) {
        setState(() => _status = _Status.notFound);
        return;
      }
      final song = await _resolve(data);
      if (!mounted) return;
      setState(() {
        _status = _Status.idle;
        _song = song;
      });
      _openLyrics(song);
    } catch (e) {
      debugPrint('Recognition failed: $e');
      if (mounted) setState(() => _status = _Status.error);
    }
  }

  /// Cherche le morceau reconnu sur QQ Music pour obtenir `songmid` et pochette.
  /// Un résultat qui ne correspond pas est ignoré, pour ne pas afficher les
  /// paroles d'une autre chanson.
  Future<Song> _resolve(Map<String, dynamic> data) async {
    final title = '${data['title'] ?? ''}';
    final artist = '${data['artist'] ?? ''}';
    final offset = data['play_offset_ms'];
    Song? found;
    try {
      final cleaned = title.replaceAll(RegExp(r'[\(（][^)）]*[\)）]'), '').trim();
      for (final query in ['$cleaned $artist', cleaned]) {
        found = bestMatch<Song>(
          await widget.api.search(query),
          title: title,
          artist: artist,
          titleOf: (s) => s.title,
          artistOf: (s) => s.artist,
        )?.item;
        if (found != null) break;
      }
    } catch (e) {
      debugPrint('QQ search failed: $e');
    }
    return Song(
      title: found?.title ?? title,
      artist: found?.artist ?? artist,
      songmid: found?.songmid,
      albumPic: found?.albumPic ?? '',
      startOffset: offset is num
          ? Duration(milliseconds: offset.toInt())
          : null,
      recognizedAt: _startedAt,
    );
  }

  void _openLyrics(Song song) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => LyricsPage(api: widget.api, song: song),
    ),
  );

  @override
  void dispose() {
    _autoStop?.cancel();
    _recorder.closeRecorder();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final listening = _status == _Status.listening;
    final busy = _status == _Status.searching;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '声音 Shayin',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(switch (_status) {
                _Status.listening => 'Listening… tap to stop early',
                _Status.searching => 'Recognizing…',
                _ => 'Tap to recognize a song',
              }),
              const SizedBox(height: 40),
              SizedBox(
                width: 180,
                height: 180,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (listening)
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: _listenFor,
                        builder: (_, value, _) => CircularProgressIndicator(
                          value: value,
                          strokeWidth: 6,
                        ),
                      ),
                    if (busy) const CircularProgressIndicator(strokeWidth: 6),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: IconButton.filled(
                        tooltip: listening ? 'Stop' : 'Recognize',
                        style: IconButton.styleFrom(
                          backgroundColor: listening
                              ? colors.error
                              : colors.primary,
                        ),
                        iconSize: 64,
                        icon: Icon(listening ? Icons.stop : Icons.mic),
                        onPressed: busy ? null : (listening ? _stop : _start),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              if (_status == _Status.notFound)
                const Text(
                  'Song not recognized.\nMove closer to the speaker and try again.',
                  textAlign: TextAlign.center,
                ),
              if (_status == _Status.error)
                const Text('Something went wrong. Check your connection.'),
              if (_status == _Status.noMicrophone) ...[
                const Text('Microphone access is required.'),
                TextButton(
                  onPressed: openAppSettings,
                  child: const Text('Open settings'),
                ),
              ],
              if (_song != null && !listening && !busy)
                Card(child: SongTile(_song!, onTap: () => _openLyrics(_song!))),
            ],
          ),
        ),
      ),
    );
  }
}
