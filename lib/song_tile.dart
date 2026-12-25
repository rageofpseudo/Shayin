import 'package:flutter/material.dart';

import 'models.dart';

class AlbumArt extends StatelessWidget {
  const AlbumArt(this.url, {super.key, this.size = 56});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Icon(Icons.music_note, size: size / 2),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: url.isEmpty
          ? fallback
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}

class SongTile extends StatelessWidget {
  const SongTile(this.song, {super.key, required this.onTap, this.trailing});

  final Song song;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: AlbumArt(song.albumPic),
    title: Text(song.title),
    subtitle: Text(song.artist),
    trailing: trailing,
    onTap: onTap,
  );
}
