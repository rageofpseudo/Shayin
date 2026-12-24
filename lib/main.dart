import 'package:flutter/material.dart';

import 'library.dart';
import 'recorder.dart';
import 'saved_songs_page.dart';
import 'search_page.dart';
import 'services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MyApp(services: Services(library: await Library.load())));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.services});

  final Services services;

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
      home: MainScreen(services: services),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key, required this.services});

  final Services services;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Les onglets restent en mémoire ; favoris et historique se mettent à
      // jour tout seuls quand la bibliothèque change.
      body: IndexedStack(
        index: _index,
        children: [
          RecorderPage(services: widget.services),
          SearchPage(services: widget.services),
          SavedSongsPage(services: widget.services, favorites: true),
          SavedSongsPage(services: widget.services, favorites: false),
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
