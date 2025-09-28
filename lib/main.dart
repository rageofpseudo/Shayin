import 'package:flutter/material.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'dart:developer' as dev;
import 'package:permission_handler/permission_handler.dart';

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
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Audio Recognizer',
      debugShowCheckedModeBanner: false,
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
  final FlutterSoundRecorder _recorder = FlutterSoundRecorder();
  final FlutterSoundPlayer _player = FlutterSoundPlayer();
  bool _isRecording = false;
  String? _recordingPath;
   // Flask server IP:PORT
  final String _serverUrl = "http://10.192.51.198:5000/recognize"; 
  // On Android emulator, use 10.0.2.2:5000/recognize to talk to localhost on your PC

  @override
  void initState() {
    super.initState();
     _initRecorder();
    _player.openPlayer();
  }

   Future<void> _initRecorder() async {
    var micStatus = await Permission.microphone.request();
    if (micStatus != PermissionStatus.granted) {
      throw '❌ Microphone permission not granted';
    }
    await Permission.storage.request();

    await _recorder.openRecorder();
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      // Stop recording
      final path = await _recorder.stopRecorder();
      final f = File(path!);

      setState(() {
        _isRecording = false;
        _recordingPath = path;
      });
      print("✅ Recording stopped. File saved at: $path");
      print("🎤 Recording to: ${f.path}, size: ${await f.length()} bytes"); // if 0 = bug

      if (path != null) {
        await _uploadRecording(File(path));
      }
    } else {
      // Start recording
      Directory tempDir = await getTemporaryDirectory();
      String path = '${tempDir.path}/snippet.aac';

      await _recorder.startRecorder(
        toFile: path,
        codec: Codec.aacMP4,   // 👈 WAV PCM16
        sampleRate: 16000,        // 👈 16 kHz
        numChannels: 1,           // 👈 mono
        //bitRate: 128000,          // optional, just in case
      );

      setState(() {
        _isRecording = true;
        _recordingPath = path;
      });
      print("🎙️ Recording started...");
    }
  }

  Future<void> _playRecording() async {
    if (_recordingPath != null) {
      await _player.startPlayer(fromURI: _recordingPath);
    }
  }

  Future<void> _uploadRecording(File file) async {
    print("📤 Uploading ${file.path} to server...");

    var request = http.MultipartRequest("POST", Uri.parse(_serverUrl));
    request.files.add(await http.MultipartFile.fromPath("file", file.path));

    try {
      var response = await request.send();
      var respStr = await response.stream.bytesToString();

      if (response.statusCode == 200) {
        print("✅ Server response: $respStr");
      } else {
        print("❌ Upload failed: ${response.statusCode}, $respStr");
      }
    } catch (e) {
      print("⚠️ Error uploading file: $e");
    }
  }

  @override
  void dispose() {
    _recorder.closeRecorder();
    _player.closePlayer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blueAccent,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: _toggleRecording,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isRecording ? Colors.red : Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 10,
                      offset: Offset(0, 5),
                    )
                  ],
                ),
                padding: EdgeInsets.all(40),
                child: Icon(
                  Icons.music_note,
                  size: 60,
                  color: _isRecording ? Colors.white : Colors.blueAccent,
                ),
              ),
            ),
            if (_recordingPath != null) ...[
              SizedBox(height: 30),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.blueAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
                onPressed: _playRecording,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.play_arrow),
                    SizedBox(width: 8),
                    Text("Play Recording"),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}