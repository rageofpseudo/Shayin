import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Favoris et historique, gardés uniquement sur le téléphone.
class Library extends ChangeNotifier {
  Library._(this._prefs)
    : favorites = _read(_prefs, 'favorites'),
      history = _read(_prefs, 'history');

  static Future<Library> load() async =>
      Library._(await SharedPreferences.getInstance());

  static const _historyLimit = 100;

  final SharedPreferences _prefs;
  final List<Song> favorites;
  final List<Song> history;

  static List<Song> _read(SharedPreferences prefs, String name) => [
    for (final s in prefs.getStringList(name) ?? <String>[])
      Song.fromJson(jsonDecode(s) as Map<String, dynamic>),
  ];

  /// Langue de la traduction faite sur le téléphone (« fr », « en »), ou
  /// `null` si elle est coupée.
  String? get translationCode => _prefs.getString('translation');

  set translationCode(String? code) => code == null
      ? _prefs.remove('translation')
      : _prefs.setString('translation', code);

  bool isFavorite(Song song) => favorites.any((s) => s.key == song.key);

  void toggleFavorite(Song song) {
    isFavorite(song)
        ? favorites.removeWhere((s) => s.key == song.key)
        : favorites.insert(0, song);
    _save('favorites', favorites);
  }

  void addToHistory(Song song) {
    history
      ..removeWhere((s) => s.key == song.key)
      ..insert(0, song);
    if (history.length > _historyLimit) history.removeLast();
    _save('history', history);
  }

  void clearHistory() {
    history.clear();
    _save('history', history);
  }

  void _save(String name, List<Song> songs) {
    _prefs.setStringList(name, [for (final s in songs) jsonEncode(s.toJson())]);
    notifyListeners();
  }
}
