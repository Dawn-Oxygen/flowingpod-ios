/// Renders NetEase Cloud Music's bracket emoji (`[大笑]`, `[爱心]`, ...) and
/// Unicode emoji inside comment / private message / event text.
///
/// NetEase exposes two emoji families:
/// - **Built-in stickers**: `[keyword]` placeholders the web player maps to
///   images on `s3.music.126.net`. For each known keyword we use the Unicode
///   emoji that visually matches, so no image download is needed and text
///   stays selectable. Unknown brackets are left as-is.
/// - **Unicode emoji**: already native glyphs on every platform; this utility
///   sizes them up when a whole line is emoji-only, mirroring the big-emoji
///   look of the official clients.
library;

import 'package:flutter/widgets.dart';

/// Keywords the NetEase web player maps to images; each paired with the
/// Unicode emoji that stands in for the sticker here.
const Map<String, String> kEmojiTable = {
  '微笑': '🙂', '咧嘴': '😁', '吐': '😛', '大笑': '😄', '得意': '😎',
  '眼泪': '😭', '酷': '😎', '抓狂': '😫', '害羞': '☺️', '闭嘴': '🤐',
  '睡': '😴', '哭': '😢', '羞答答': '☺️', '感冒': '🤧', '兴奋': '🤩',
  '晕': '😵', '尴尬': '😅', '发怒': '😠', '调皮': '😜', '呲牙笑': '😬',
  '皱眉': '😕', '鄙视': '😒', 'OK': '👌', '疑问': '❓', '没眼看': '🙈',
  '流鼻血': '🤤', '啊': '😲', '喷': '🤮', '红心': '❤️', '爱心': '💗',
  '心碎': '💔', '玫瑰': '🌹', '礼物': '🎁', '啤酒': '🍺', '咖啡': '☕',
  '蛋糕': '🎂', '瓢虫': '🐞', 'doge': '🐶', '汪汪': '🐶', '喵喵': '🐱',
  '懒': '😪', '右哼哼': '😏', '左哼哼': '😏', 'bye': '👋', '嘘': '🤫',
  '馋': '😋', '快哭了': '😰', '可怜': '🥺', '菜刀': '🔪', '飘虫': '🐞',
  '奥特曼': '🦸', '青蛙': '🐸', '男孩': '👦', '女孩': '👧', '加油': '💪',
  '汗': '😅', '泪': '😢', '哈欠': '🥱', '怒': '😡', '阴': '🌥️',
  '菊花': '🌼', '火苗': '🔥', '爆竹': '🧨', '篮球': '🏀', '乒乓': '🏓',
  '象棋': '♟️', '足球': '⚽', '话筒': '🎤', '闪电': '⚡', '音符': '🎵',
  '音乐': '🎶', '西瓜': '🍉', '冰淇淋': '🍦', '汉堡': '🍔', '鸡腿': '🍗',
  '米饭': '🍚', '面': '🍜', '薯条': '🍟', '苹果': '🍎', '橘子': '🍊',
  '葡萄': '🍇', '香蕉': '🍌', '桃子': '🍑', '樱桃': '🍒', '菠萝': '🍍',
  '玉米': '🌽', '红薯': '🍠', '花生': '🥜', '饼干': '🍪', '巧克力': '🍫',
  '甜甜圈': '🍩', '棒棒糖': '🍭',
};

final RegExp _bracketEmoji = RegExp(r'\[([^\[\]]{1,8})\]');

/// Replaces known `[keyword]` stickers in [text] with their Unicode emoji.
String expandEmojiText(String text) => text.replaceAllMapped(
      _bracketEmoji,
      (match) {
        final replacement = kEmojiTable[match.group(1)!];
        return replacement ?? match.group(0)!;
      },
    );

/// Splits [text] into runs of plain text vs. Unicode emoji.
@visibleForTesting
List<EmojiRun> splitEmojiRuns(String text) {
  final runs = <EmojiRun>[];
  final buffer = StringBuffer();
  var currentIsEmoji = false;
  var first = true;
  for (final rune in text.runes) {
    final isEmoji = _isEmojiChar(rune);
    if (first) {
      currentIsEmoji = isEmoji;
      first = false;
    }
    if (isEmoji != currentIsEmoji) {
      if (buffer.isNotEmpty) {
        runs.add(EmojiRun(buffer.toString(), isEmoji: currentIsEmoji));
        buffer.clear();
      }
      currentIsEmoji = isEmoji;
    }
    buffer.writeCharCode(rune);
  }
  if (buffer.isNotEmpty) {
    runs.add(EmojiRun(buffer.toString(), isEmoji: currentIsEmoji));
  }
  return runs;
}

bool _isEmojiChar(int rune) {
  if (rune < 0x1F000 && rune < 0x2600) return false;
  const ranges = [
    [0x1F300, 0x1F9FF], // symbols & pictographs, supplemental
    [0x2600, 0x27BF], // misc symbols, dingbats
    [0x1F1E6, 0x1F1FF], // regional indicators
    [0x2B00, 0x2BFF], // misc symbols and arrows (⭐)
  ];
  for (final range in ranges) {
    if (rune >= range[0] && rune <= range[1]) return true;
  }
  return false;
}

class EmojiRun {
  const EmojiRun(this.text, {required this.isEmoji});
  final String text;
  final bool isEmoji;
}

/// Builds a [TextSpan] for [text], rendering emoji-only runs at a larger size.
List<InlineSpan> buildEmojiSpans(String text, TextStyle? style) {
  final runs = splitEmojiRuns(text);
  if (runs.length <= 1) return [TextSpan(text: text, style: style)];
  return [
    for (final run in runs)
      TextSpan(
        text: run.text,
        style: run.isEmoji
            ? style?.copyWith(fontSize: (style.fontSize ?? 14) * 1.4)
            : style,
      ),
  ];
}

/// A [Text] widget that renders NetEase bracket emoji as Unicode glyphs and
/// blows up emoji-only messages, like the official clients do.
class EmojiText extends StatelessWidget {
  const EmojiText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final expanded = expandEmojiText(text);
    final isEmojiOnly = expanded.runes.isNotEmpty &&
        expanded.runes.every((rune) =>
            rune == 0xFE0F || rune == 0x200D || _isEmojiChar(rune));
    final effectiveStyle = isEmojiOnly && (style?.fontSize ?? 14) < 20
        ? (style ?? const TextStyle()).copyWith(fontSize: 22)
        : style;
    return Text.rich(
      TextSpan(children: buildEmojiSpans(expanded, effectiveStyle)),
      style: effectiveStyle,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}
