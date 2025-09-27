import 'package:flutter/material.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Audio Recognizer',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: RecorderPage(),
    );
  }
}

class RecorderPage extends StatefulWidget {
  @override
  _RecorderPageState createState() => _RecorderPageState();
}

class _RecorderPageState extends State<RecorderPage> {
  final recorder = FlutterSoundRecorder();
  bool isRecording = false;
  String? snippetPath;

  @override
  void initState() {
    super.initState();
    recorder.openRecorder();
  }

  @override
  void dispose() {
    recorder.closeRecorder();
    super.dispose();
  }

  Future<void> startRecording() async {
    final dir = await getTemporaryDirectory();
    snippetPath = '${dir.path}/snippet.mp3';
    await recorder.startRecorder(toFile: snippetPath, codec: Codec.mp3);
    setState(() => isRecording = true);
  }

  Future<void> stopRecording() async {
    await recorder.stopRecorder();
    setState(() => isRecording = false);
    if (snippetPath != null) {
      await sendSnippet(snippetPath!);
    }
  }

  Future<void> sendSnippet(String filePath) async {
    var request = http.MultipartRequest(
      'POST',
      Uri.parse('http://192.168.1.25:5000/recognize'),  //  from another device on the same network
    );
    request.files.add(await http.MultipartFile.fromPath('file', filePath));
    var response = await request.send();

    if (response.statusCode == 200) {
      final respStr = await response.stream.bytesToString();
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text("Recognition Result"),
          content: Text(respStr),
        ),
      );
    } else {
      print("Error sending snippet");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blue[800],
      appBar: AppBar(title: Text('Shayin')),
      body: Center(
        child: GestureDetector(
          onTap: () {
            isRecording ? stopRecording() : startRecording();
          },
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            padding: EdgeInsets.all(24),
            child: Icon(
              Icons.music_note_rounded,
              size: 64,
              color: Colors.blue[800],
            ),
          ),
        ),
      ),
    );
  }
}


