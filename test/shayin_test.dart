import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shayin/api.dart';
import 'package:shayin/lrc.dart';
import 'package:shayin/lyrics_page.dart';
import 'package:shayin/lyrics_repository.dart';
import 'package:shayin/main.dart';
import 'package:shayin/matching.dart';
import 'package:shayin/models.dart';
import 'package:shayin/romanize.dart';

http.Response json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json'},
);

/// Faux NetEase + faux serveur Shayin.
ShayinApi fakeApi({bool neteaseDown = false}) => ShayinApi(
  retryDelay: Duration.zero,
  client: MockClient((request) async {
    final path = request.url.path;
    if (request.url.host == 'music.163.com') {
      if (neteaseDown) return http.Response('', 500);
      if (path.endsWith('search/get')) {
        return json({
          'result': {
            'songs': [
              {
                'id': 1,
                'name': '夜に駆ける',
                'artists': [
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
      });
    }
    if (path == '/lyricsQQ') {
      return json({
        'lyrics_lines': [
          {'hanzi': '沈むように', 'pinyin': 'chén', 'translation': 'As if sinking'},
        ],
      });
    }
    if (path.startsWith('/favorites/check')) {
      return json({'is_favorite': false});
    }
    if (request.url.host == 'lrclib.net') return json([]);
    return json([]);
  }),
);

const song = Song(title: '夜に駆ける', artist: 'YOASOBI', songmid: 'abc');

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

  test('synced romaji first, then translations from the server', () async {
    final results = await LyricsRepository(fakeApi()).load(song).toList();
    expect(results, hasLength(2));
    expect(results.last.language, LyricsLanguage.japanese);
    expect(results.last.lines.first.reading, 'shizumu you ni');
    expect(results.last.lines.first.translation, 'As if sinking');
    // Pas de romalrc pour la 2e ligne : repli sur les kana seuls.
    expect(results.last.lines.last.reading, '二人 dakeno');
  });

  test('falls back to the server without Chinese pinyin on Japanese', () async {
    final lyrics = await LyricsRepository(
      fakeApi(neteaseDown: true),
    ).load(song).single;
    expect(lyrics.source, 'QQ Music');
    expect(lyrics.isSynced, isFalse);
    expect(lyrics.lines.single.reading, isNot(contains('chén')));
  });

  testWidgets('app starts', (tester) async {
    await tester.pumpWidget(MyApp(api: fakeApi()));
    expect(find.text('Tap to recognize a song'), findsOneWidget);
  });

  testWidgets('lyrics page shows romaji and syncs on tap', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LyricsPage(api: fakeApi(), song: song),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('shizumu you ni'), findsOneWidget);
    await tester.tap(find.text('二人だけの'));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
  });
}
