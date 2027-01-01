import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/song_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('YRC word-by-word lyrics', () {
    test('parses word timings and merges onto matching LRC lines', () {
      final lyric = SongLyric.parse(
        lrc: '[00:16.21]还没\n[00:20.00]后来的我们\n',
        translation: '[00:16.21]Not yet\n',
        yrc:
            '{"t":0,"c":[{"tx":"作词: 某人"}]}\n'
            '[16210,3460](16210,670,0)还(16880,410,0)没\n'
            '[20000,3000](20000,1000,0)后来(21000,2000,0)的我们\n',
      );

      expect(lyric.lines, hasLength(2));
      final first = lyric.lines.first;
      expect(first.text, '还没');
      expect(first.translation, 'Not yet');
      expect(first.hasWords, isTrue);
      expect(first.words.map((w) => w.text).toList(), ['还', '没']);
      expect(first.words.first.start.inMilliseconds, 16210);
      expect(first.words.first.duration.inMilliseconds, 670);
      expect(first.words.last.start.inMilliseconds, 16880);
      expect(lyric.lines.last.words, hasLength(2));
    });

    test('word progress interpolates between start and end', () {
      const word = LyricWord(
        text: '字',
        start: Duration(seconds: 10),
        duration: Duration(seconds: 2),
      );
      expect(word.progressAt(const Duration(seconds: 9)), 0);
      expect(word.progressAt(const Duration(seconds: 11)), 0.5);
      expect(word.progressAt(const Duration(seconds: 12)), 1);
      expect(word.progressAt(const Duration(seconds: 20)), 1);
    });

    test('falls back to LRC lines when YRC is empty', () {
      final lyric = SongLyric.parse(lrc: '[00:01.00]纯 LRC\n');
      expect(lyric.lines.single.text, '纯 LRC');
      expect(lyric.lines.single.hasWords, isFalse);
    });

    test('uses YRC entries when LRC is absent and exports plain text', () {
      final lyric = SongLyric.parse(
        lrc: '',
        yrc: '[1000,2000](1000,1000,0)你(2000,1000,0)好\n',
        translation: '[00:01.00]Hello\n',
      );
      expect(lyric.lines.single.hasWords, isTrue);
      expect(lyric.toPlainText(), '你好\nHello');
    });

    test('keeps inner spaces between word tags', () {
      final lyric = SongLyric.parse(
        lrc: '[00:01.00]hello world\n',
        yrc: '[1000,2000](1000,800,0)hello (1800,1200,0)world\n',
      );
      expect(lyric.lines.single.words.map((w) => w.text).toList(), [
        'hello ',
        'world',
      ]);
    });
  });

  group('comment & hot search models', () {
    test('comment resource types use correct thread prefixes', () {
      expect(CommentResourceType.song.threadPrefix, 'R_SO_4_');
      expect(CommentResourceType.playlist.threadPrefix, 'A_PL_0_');
    });

    test('comment copyWith updates like state only', () {
      const c = NeteaseComment(commentId: 7, content: '赞', likedCount: 10);
      final liked = c.copyWith(liked: true, likedCount: 11);
      expect(liked.commentId, 7);
      expect(liked.content, '赞');
      expect(liked.liked, isTrue);
      expect(liked.likedCount, 11);
    });

    test('hot search item parses searchWord and falls back to word', () {
      final a = NeteaseHotSearchItem.fromJson({
        'searchWord': '周杰伦',
        'score': 123456,
      });
      expect(a.keyword, '周杰伦');
      expect(a.score, 123456);

      final b = NeteaseHotSearchItem.fromJson({'word': '晴天'});
      expect(b.keyword, '晴天');
    });
  });
}
