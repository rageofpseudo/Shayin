import 'package:flutter/material.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'dart:developer' as dev;
import 'package:permission_handler/permission_handler.dart';
import 'search_page.dart';
import 'recorder.dart';

final log = Logger('ExampleLogger');

void main() {
  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen((record) {
    dev.log(record.message, 
    name: record.loggerName,
    level: record.level.value,
    time: record.time,
    error: record.error,
    sequenceNumber: record.sequenceNumber,
    stackTrace: record.stackTrace,
    zone: record.zone,
    );
  });
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  final String serverBaseUrl = "http://10.192.51.198:5000"; 

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Audio Recognizer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.blue),
      home: MainScreen(serverBaseUrl: serverBaseUrl),
    );
  }
}

class MainScreen extends StatefulWidget {
  final String serverBaseUrl;

  const MainScreen({required this.serverBaseUrl});

  @override
  _MainScreenState createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      RecorderPage(serverUrl: "${widget.serverBaseUrl}/recognize"),
      SongSearchPage(serverUrl: widget.serverBaseUrl),
    ];

    return Scaffold(
      body: pages[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.mic),
            label: "Recognize",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.search),
            label: "Search",
          ),
        ],
      ),
    );
  }
}
