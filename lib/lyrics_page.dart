import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'lyrics_repository.dart';
import 'models.dart';
import 'romanize.dart';
import 'search_page.dart';

class LyricsPage extends StatefulWidget {
  const LyricsPage({super.key, required this.api, required this.song});

  final ShayinApi api;
  final Song song;

  @override
  State<LyricsPage> createState() => _LyricsPageState();
}

class _LyricsPageState extends State<LyricsPage> {
  Lyrics? _lyrics;
  bool _loading = true;
  bool _failed = false;
  bool? _favorite;
  StreamSubscription<Lyrics>? _subscription;

  // Réglages d'affichage.
  bool _showText = true;
  bool _showReading = true;
  bool _showTranslation = true;
  double _scale = 1;

  // Karaoké : position = point de départ + chronomètre.
  final _watch = Stopwatch();
  Duration _base = Duration.zero;
  Timer? _ticker;
  int _current = -1;
  List<GlobalKey> _keys = [];

  Duration get _position => _base + _watch.elapsed;

  @override
  void initState() {
    super.initState();
    _load();
    _loadFavorite();
  }

  void _load() {
    setState(() {
      _loading = true;
      _failed = false;
    });
    _subscription?.cancel();
    _subscription = LyricsRepository(widget.api)
        .load(widget.song)
        .listen(
          (lyrics) {
            final first = _lyrics == null;
            setState(() {
              _lyrics = lyrics;
              _keys = List.generate(lyrics.lines.length, (_) => GlobalKey());
            });
            // Morceau reconnu avec sa position : le défilement démarre tout seul.
            final offset = widget.song.startOffset;
            final since = widget.song.recognizedAt;
            if (first && lyrics.isSynced && offset != null && since != null) {
              _seek(offset + DateTime.now().difference(since));
              _play();
            }
          },
          onError: (Object e) => setState(() {
            _failed = true;
            _loading = false;
          }),
          onDone: () => setState(() => _loading = false),
        );
  }

  Future<void> _loadFavorite() async {
    final id = widget.song.songmid;
    if (id == null) return;
    try {
      final value = await widget.api.isFavorite(id);
      if (mounted) setState(() => _favorite = value);
    } catch (_) {
      if (mounted) setState(() => _favorite = false);
    }
  }

  Future<void> _toggleFavorite() async {
    final wasFavorite = _favorite!;
    setState(() => _favorite = !wasFavorite);
    try {
      wasFavorite
          ? await widget.api.removeFavorite(widget.song.songmid!)
          : await widget.api.addFavorite(widget.song);
    } catch (_) {
      if (!mounted) return;
      setState(() => _favorite = wasFavorite);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update favorites')),
      );
    }
  }

  void _play() {
    setState(_watch.start);
    _ticker ??= Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => _followLine(),
    );
  }

  void _pause() {
    _ticker?.cancel();
    _ticker = null;
    setState(_watch.stop);
  }

  void _seek(Duration to) {
    _base = to;
    _watch.reset();
    _followLine();
  }

  void _followLine() {
    final index = _lyrics!.lines.lastIndexWhere(
      (l) => l.time != null && l.time! <= _position,
    );
    if (index == _current) return;
    setState(() => _current = index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || index < 0 || index >= _keys.length) return;
      final target = _keys[index].currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: 0.35,
          duration: const Duration(milliseconds: 300),
        );
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  String get _readingName => switch (_lyrics?.language) {
    LyricsLanguage.chinese => 'Pinyin',
    LyricsLanguage.japanese => 'Romaji',
    _ => 'Reading',
  };

  String get _textName => switch (_lyrics?.language) {
    LyricsLanguage.chinese => '汉字',
    LyricsLanguage.japanese => '日本語',
    _ => 'Original',
  };

  void _copy() {
    final text = _lyrics!.lines
        .map(
          (l) => [
            if (_showText) l.text,
            if (_showReading && l.reading.isNotEmpty) l.reading,
            if (_showTranslation && l.translation.isNotEmpty) l.translation,
          ].join('\n'),
        )
        .join('\n\n');
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Lyrics copied')));
  }

  @override
  Widget build(BuildContext context) {
    final lyrics = _lyrics;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.song.title, style: const TextStyle(fontSize: 18)),
            Text(widget.song.artist, style: const TextStyle(fontSize: 13)),
          ],
        ),
        actions: [
          if (_favorite != null)
            IconButton(
              tooltip: 'Favorite',
              icon: Icon(_favorite! ? Icons.favorite : Icons.favorite_border),
              color: _favorite! ? Colors.red : null,
              onPressed: _toggleFavorite,
            ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'bigger':
                  setState(() => _scale = (_scale + 0.15).clamp(0.7, 1.9));
                case 'smaller':
                  setState(() => _scale = (_scale - 0.15).clamp(0.7, 1.9));
                case 'copy':
                  _copy();
                case 'search':
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SearchPage(
                        api: widget.api,
                        initialQuery: widget.song.title,
                      ),
                    ),
                  );
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'bigger', child: Text('Bigger text')),
              const PopupMenuItem(
                value: 'smaller',
                child: Text('Smaller text'),
              ),
              if (lyrics != null)
                const PopupMenuItem(value: 'copy', child: Text('Copy lyrics')),
              const PopupMenuItem(
                value: 'search',
                child: Text('Wrong song? Search title'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: lyrics != null && lyrics.isSynced
          ? FloatingActionButton.extended(
              onPressed: _watch.isRunning ? _pause : _play,
              icon: Icon(_watch.isRunning ? Icons.pause : Icons.play_arrow),
              label: Text(_watch.isRunning ? 'Pause' : 'Sing along'),
            )
          : null,
      body: lyrics == null ? _buildPlaceholder() : _buildLyrics(lyrics),
    );
  }

  Widget _buildPlaceholder() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.music_off, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          Text(_failed ? 'Could not load lyrics.' : 'No lyrics found.'),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _load, child: const Text('Retry')),
        ],
      ),
    );
  }

  Widget _buildLyrics(Lyrics lyrics) {
    final colors = Theme.of(context).colorScheme;
    Widget chip(String label, bool value, ValueChanged<bool> onChanged) =>
        FilterChip(label: Text(label), selected: value, onSelected: onChanged);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 8,
            children: [
              chip(_textName, _showText, (v) => setState(() => _showText = v)),
              chip(
                _readingName,
                _showReading,
                (v) => setState(() => _showReading = v),
              ),
              chip(
                'English',
                _showTranslation,
                (v) => setState(() => _showTranslation = v),
              ),
            ],
          ),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  [
                    'Lyrics: ${lyrics.source}',
                    if (lyrics.uncertain) 'check that this is the right song',
                    if (lyrics.isSynced) 'tap a line to sync',
                    if (lyrics.language == LyricsLanguage.japanese &&
                        lyrics.lines.any((l) => hasUnreadKanji(l.reading)))
                      'some kanji have no romaji',
                  ].join(' · '),
                  style: TextStyle(fontSize: 12, color: colors.outline),
                ),
                for (var i = 0; i < lyrics.lines.length; i++)
                  _buildLine(i, lyrics.lines[i], colors),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLine(int i, LyricLine line, ColorScheme colors) {
    // Si le texte original est masqué et qu'il n'y a pas de lecture (ligne en
    // anglais), on le montre quand même pour ne pas laisser un trou.
    final showText = _showText || !_showReading || line.reading.isEmpty;
    return InkWell(
      key: _keys[i],
      onTap: line.time == null
          ? null
          : () {
              _seek(line.time!);
              _play();
            },
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: i == _current ? colors.primaryContainer : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showText)
              Text(
                line.text,
                style: TextStyle(
                  fontSize: 24 * _scale,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (_showReading && line.reading.isNotEmpty)
              Text(
                line.reading,
                style: TextStyle(fontSize: 17 * _scale, color: colors.primary),
              ),
            if (_showTranslation && line.translation.isNotEmpty)
              Text(
                line.translation,
                style: TextStyle(
                  fontSize: 14 * _scale,
                  color: colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
