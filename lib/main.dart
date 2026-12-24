import 'package:flutter/material.dart';

import 'api.dart';
import 'recorder.dart';
import 'saved_songs_page.dart';
import 'search_page.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.api});

  final ShayinApi? api;

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness brightness) => ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.deepPurple,
        brightness: brightness,
      ),
    );
    return MaterialApp(
      title: 'Shayin',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: MainScreen(api: api ?? ShayinApi()),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key, required this.api});

  final ShayinApi api;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Reconnaissance et recherche restent en mémoire quand on change
      // d'onglet ; favoris et historique sont rechargés à chaque visite.
      body: IndexedStack(
        index: _index,
        children: [
          RecorderPage(api: widget.api),
          SearchPage(api: widget.api),
          if (_index == 2)
            SavedSongsPage(
              key: const ValueKey('favorites'),
              api: widget.api,
              favorites: true,
            )
          else
            const SizedBox.shrink(),
          if (_index == 3)
            SavedSongsPage(
              key: const ValueKey('history'),
              api: widget.api,
              favorites: false,
            )
          else
            const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.mic), label: 'Recognize'),
          NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
          NavigationDestination(icon: Icon(Icons.favorite), label: 'Favorites'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
        ],
      ),
    );
  }
}
