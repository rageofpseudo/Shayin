import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'acrcloud.dart';
import 'lyrics_page.dart';
import 'matching.dart';
import 'models.dart';
import 'services.dart';
import 'settings_page.dart';
import 'song_tile.dart';

class RecorderPage extends StatefulWidget {
  const RecorderPage({super.key, required this.services});

  final Services services;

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
  AcrCredentials? _credentials;
  String _errorText = '';

  Future<void> _openSettings() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => SettingsPage(store: widget.services.credentials),
    ),
  );

  Future<void> _start() async {
    try {
      _credentials = await widget.services.credentials.read();
      if (!mounted) return;
      if (_credentials == null) return _openSettings();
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
      _fail('Could not use the microphone.');
    }
  }

  Future<void> _stop() async {
    if (_status != _Status.listening) return;
    _autoStop?.cancel();
    setState(() => _status = _Status.searching);
    try {
      final stoppedAt = DateTime.now();
      final path = await _recorder.stopRecorder();
      final found = await widget.services.acr.identify(
        await File(path!).readAsBytes(),
        _credentials!,
      );
      if (!mounted) return;
      if (found == null) {
        setState(() => _status = _Status.notFound);
        return;
      }
      final song = await _withArtwork(found, stoppedAt);
      if (!mounted) return;
      setState(() {
        _status = _Status.idle;
        _song = song;
      });
      openLyrics(context, widget.services, song);
    } on AcrError catch (e) {
      _fail(e.message);
    } catch (e) {
      debugPrint('Recognition failed: $e');
      _fail('Something went wrong. Check your connection.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _status = _Status.error;
      _errorText = message;
    });
  }

  /// ACRCloud ne donne pas de pochette : on la prend sur NetEase, seulement si
  /// le titre et l'artiste correspondent.
  Future<Song> _withArtwork(Recognized r, DateTime stoppedAt) async {
    var picture = '';
    try {
      final songs = await widget.services.sources.searchNetease(
        '${r.title} ${r.artist}',
      );
      picture =
          bestMatch<Song>(
            songs,
            title: r.title,
            artist: r.artist,
            titleOf: (s) => s.title,
            artistOf: (s) => s.artist,
          )?.item.albumPic ??
          '';
    } catch (e) {
      debugPrint('No artwork: $e');
    }
    return Song(
      title: r.title,
      artist: r.artist,
      albumPic: picture,
      startOffset: r.atStart ?? r.atEnd,
      recognizedAt: r.atStart != null ? _startedAt : stoppedAt,
    );
  }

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
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings),
            onPressed: _openSettings,
          ),
        ],
      ),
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
                Text(_errorText, textAlign: TextAlign.center),
              if (_status == _Status.noMicrophone) ...[
                const Text('Microphone access is required.'),
                TextButton(
                  onPressed: openAppSettings,
                  child: const Text('Open settings'),
                ),
              ],
              if (_song != null && !listening && !busy)
                Card(
                  child: SongTile(
                    _song!,
                    onTap: () => openLyrics(context, widget.services, _song!),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
