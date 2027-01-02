import 'package:flowingpod/core/utils/emoji_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Emoji text expansion', () {
    test('known bracket stickers map to Unicode emoji', () {
      expect(expandEmojiText('好[大笑]啊'), '好😄啊');
      expect(expandEmojiText('[爱心]'), '💗');
      expect(expandEmojiText('[doge]'), '🐶');
    });

    test('unknown brackets are left untouched', () {
      expect(expandEmojiText('[未知表情]'), '[未知表情]');
      expect(expandEmojiText('纯文本'), '纯文本');
    });

    test('splitEmojiRuns separates text from emoji runs', () {
      final runs = splitEmojiRuns('hi🙂x');
      expect(runs.map((r) => r.text).toList(), ['hi', '🙂', 'x']);
      expect(runs.where((r) => r.isEmoji).single.text, '🙂');
    });

    test('buildEmojiSpans leaves plain text in one span', () {
      final spans = buildEmojiSpans('纯文本', null);
      expect(spans.length, 1);
    });
  });
}
