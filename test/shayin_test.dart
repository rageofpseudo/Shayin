import 'dart:convert';

import 'package:flutter/material.dart';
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
          'lrc': {'lyric': '[00:01.00]沈むように\n[00:05.00]二人だけの'},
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
}
