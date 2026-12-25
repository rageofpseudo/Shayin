import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shayin/acrcloud.dart';
import 'package:shayin/library.dart';
import 'package:shayin/lrc.dart';
import 'package:shayin/lyrics_page.dart';
import 'package:shayin/main.dart';
import 'package:shayin/matching.dart';
import 'package:shayin/models.dart';
import 'package:shayin/romanize.dart';
import 'package:shayin/services.dart';
import 'package:shayin/sources.dart';
import 'package:shayin/translator.dart';

http.Response json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

MusicSources fakeSources({bool neteaseDown = false}) => MusicSources(
  MockClient((request) async {
    final path = request.url.path;
    switch (request.url.host) {
      case 'music.163.com':
        if (neteaseDown) return http.Response('', 500);
        if (path.endsWith('cloudsearch/pc')) {
          return json({
            'result': {
              'songs': [
                {
                  'id': 1,
                  'name': '夜に駆ける',
                  'ar': [
                    {'name': 'YOASOBI'},
                  ],
                },
              ],
            },
          });
        }
        return json({
          'lrc': {
            'lyric': '[00:01.00]沈むように\n[00:03.00]Oh yeah\n[00:05.00]二人だけの',
          },
          'romalrc': {'lyric': '[00:01.00]shizumu you ni'},
          'tlyric': {'lyric': '[00:01.00]像沉溺一般'},
        });
      case 'c.y.qq.com':
        if (path.contains('smartbox')) {
          return json({
            'data': {
              'song': {
                'itemlist': [
                  {'name': '夜に駆ける', 'singer': 'YOASOBI', 'mid': 'q'},
                ],
              },
            },
          });
        }
        return json({'lyric': '[00:01.00]沈むように', 'trans': '[00:01.00]//'});
      default:
        return json([]);
    }
  }),
);

Future<Services> fakeServices() async {
  SharedPreferences.setMockInitialValues({});
  return Services(library: await Library.load(), sources: fakeSources());
}

const song = Song(title: '夜に駆ける', artist: 'YOASOBI');

/// Faux ML Kit derrière le vrai canal du paquet : aucun modèle au départ, la
/// traduction rend « fr: texte ».
class FakeMlKit {
  FakeMlKit() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('google_mlkit_on_device_translator');
    messenger.setMockMethodCallHandler(channel, _handle);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  final calls = <MethodCall>[];
  final downloaded = <String>{};
  bool offline = false;
  Future<void> Function(String target)? beforeTranslate;

  Map<dynamic, dynamic> _args(MethodCall c) => c.arguments as Map;

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call);
    final args = _args(call);
    switch (call.method) {
      case 'nlp#manageLanguageModelModels':
        if (args['task'] == 'check') return downloaded.contains(args['model']);
        if (offline) throw PlatformException(code: 'offline');
        downloaded.add(args['model'] as String);
        return 'success';
      case 'nlp#startLanguageTranslator':
        await beforeTranslate?.call(args['target'] as String);
        return '${args['target']}: ${args['text']}';
      default:
        return null;
    }
  }

  /// Lignes réellement envoyées au traducteur.
  List<String> get translated => [
    for (final c in calls)
      if (c.method == 'nlp#startLanguageTranslator') _args(c)['text'] as String,
  ];

  List<(String, bool)> get downloads => [
    for (final c in calls)
      if (_args(c)['task'] == 'download')
        (_args(c)['model'] as String, _args(c)['wifi'] as bool),
  ];
}

/// Ouvre la page des paroles, comme une nouvelle visite.
Future<void> openPage(WidgetTester tester, Services services) async {
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: LyricsPage(services: services, song: song),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('language, pinyin and romaji', () {
    expect(detectLanguage(['月亮代表我的心']), LyricsLanguage.chinese);
    expect(detectLanguage(['沈むように', '二人']), LyricsLanguage.japanese);
    expect(toPinyin('月亮'), 'yuè liàng');
    expect(toPinyin('hello'), '');
    expect(kanaToRomaji('ラーメンを'), 'raamenwo');
    expect(kanaToRomaji('がっこう'), 'gakkou');
    expect(kanaToRomaji('夜に'), '夜 ni');
  });

  test('LRC parsing skips credits and sorts repeated tags', () {
    final lines = parseLrc(
      '[00:00.00] 作词 : x\n[00:01.00]合声编写：y\n[00:12.5][00:02.05]啦\n[ar:y]',
    );
    expect(lines.keys.toList(), [
      const Duration(seconds: 2, milliseconds: 50),
      const Duration(seconds: 12, milliseconds: 500),
    ]);
  });

  test('matching rejects another artist with the same title', () {
    Match m(String a) => matchSong(
      wantedTitle: 'Lemon',
      wantedArtist: 'Kenshi Yonezu',
      title: 'lemon (Official)',
      artist: a,
    );
    expect(m('Kenshi Yonezu'), Match.full);
    expect(m('米津玄師'), Match.titleOnly);
    expect(m('Someone Else'), Match.none);
    expect(normalize('愛'), normalize('爱'));
  });

  test('NetEase romaji and translation, kana fallback', () async {
    final lyrics = (await fakeSources().lyrics(song))!;
    expect(lyrics.source, 'NetEase');
    expect(lyrics.lines.first.reading, 'shizumu you ni');
    expect(lyrics.lines.first.translation, '像沉溺一般');
    expect(lyrics.lines.last.reading, '二人 dakeno');
  });

  test('QQ takes over when NetEase is down, search too', () async {
    final sources = fakeSources(neteaseDown: true);
    final lyrics = (await sources.lyrics(song))!;
    expect(lyrics.source, 'QQ Music');
    expect(lyrics.lines.single.translation, '');
    expect((await sources.search('夜')).single.qqMid, 'q');
  });

  test('ACRCloud signature and answers', () {
    const c = AcrCredentials(host: 'h', accessKey: 'key', secret: 'secret');
    // Valeur de référence calculée avec le module hmac de Python.
    expect(AcrCloud.sign(c, '1'), '/TSTvdJEjUZvXC0I8bICT016n2E=');
    expect(AcrCloud.parse('{"status":{"code":1001}}'), isNull);
    expect(
      () => AcrCloud.parse('{"status":{"code":3001}}'),
      throwsA(isA<AcrError>()),
    );
    final found = AcrCloud.parse(
      jsonEncode({
        'status': {'code': 0},
        'metadata': {
          'music': [
            {
              'title': 'Lemon',
              'artists': [
                {'name': '米津玄師'},
              ],
              'db_begin_time_offset_ms': 30000,
              'sample_begin_time_offset_ms': 500,
            },
          ],
        },
      }),
    )!;
    expect(found.artist, '米津玄師');
    expect(found.atStart, const Duration(milliseconds: 29500));
  });

  test('favorites and history survive a restart', () async {
    final library = (await fakeServices()).library;
    library.toggleFavorite(song);
    library.addToHistory(song);
    library.addToHistory(song);
    final again = await Library.load();
    expect(again.favorites.single.title, '夜に駆ける');
    expect(again.history, hasLength(1));
  });

  testWidgets('app starts', (tester) async {
    await tester.pumpWidget(MyApp(services: await fakeServices()));
    expect(find.text('Tap to recognize a song'), findsOneWidget);
  });

  testWidgets('lyrics page shows romaji, syncs on tap, saves history', (
    tester,
  ) async {
    final services = await fakeServices();
    await tester.pumpWidget(
      MaterialApp(
        home: LyricsPage(services: services, song: song),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('shizumu you ni'), findsOneWidget);
    await tester.tap(find.text('二人だけの'));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(services.library.history, hasLength(1));
  });

  test('translation skips other languages and reuses repeated lines', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final mlkit = FakeMlKit();
    final out = await Translator()
        .translate(
          ['月亮', 'Oh yeah', '', '月亮'],
          LyricsLanguage.chinese,
          TranslationTarget.english,
        )
        .toList();
    expect(out, [(0, 'en: 月亮'), (3, 'en: 月亮')]);
    expect(mlkit.translated, ['月亮']);
    expect((mlkit.calls.first.arguments as Map)['source'], 'zh');
  });

  testWidgets('translation on the phone is off, then remembered', (
    tester,
  ) async {
    final mlkit = FakeMlKit();
    final services = await fakeServices();
    await openPage(tester, services);
    expect(mlkit.calls, isEmpty, reason: 'nothing downloaded unasked');

    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    expect(find.text('fr: 沈むように'), findsOneWidget);
    expect(find.text('fr: 二人だけの'), findsOneWidget);
    expect(find.textContaining('translated by Google'), findsOneWidget);
    expect(mlkit.translated, ['沈むように', '二人だけの']);
    expect(mlkit.downloads, [('ja', false), ('fr', false)]);

    await openPage(tester, services);
    expect(find.text('fr: 沈むように'), findsOneWidget);
    expect(mlkit.translated, hasLength(2), reason: 'kept in memory');

    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    expect(find.text('fr: 沈むように'), findsNothing);
    expect(services.library.translationCode, isNull);
  });

  testWidgets('a failed translation keeps the lyrics and can be retried', (
    tester,
  ) async {
    final mlkit = FakeMlKit()..offline = true;
    final services = await fakeServices();
    services.library.translationCode = 'en';
    await openPage(tester, services);
    expect(find.textContaining('Translation failed'), findsOneWidget);
    expect(find.text('shizumu you ni'), findsOneWidget);

    mlkit.offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Translation failed'), findsNothing);
    expect(find.text('en: 沈むように'), findsOneWidget);
  });

  testWidgets('switching language or leaving drops the old translation', (
    tester,
  ) async {
    final slow = Completer<void>();
    final mlkit = FakeMlKit()
      ..beforeTranslate = (target) async {
        if (target == 'fr') await slow.future;
      };
    final services = await fakeServices();
    await openPage(tester, services);
    await tester.tap(find.text('Français'));
    await tester.pump();
    expect(find.textContaining('translating'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    slow.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('fr: '), findsNothing);
    expect(find.text('en: 二人だけの'), findsOneWidget);

    final never = Completer<void>();
    mlkit.beforeTranslate = (_) => never.future;
    await tester.tap(find.text('Français'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    never.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
