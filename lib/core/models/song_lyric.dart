
/// A single timed word/segment of a word-by-word (YRC) lyric line.
class LyricWord {
  const LyricWord({
    required this.text,
    required this.start,
    required this.duration,
  });

  final String text;
  final Duration start;
  final Duration duration;

  Duration get end => start + duration;

  /// 0 before the word starts, 1 once it finishes, fractional in between.
  double progressAt(Duration position) {
    if (position <= start) return 0;
    if (duration <= Duration.zero) return 1;
    final value = (position - start).inMilliseconds / duration.inMilliseconds;
    return value.clamp(0.0, 1.0);
  }
}

/// One timed lyric line, optionally with its romanization, translation and
/// word timings.
class LyricLine {
  const LyricLine({
    required this.time,
    required this.text,
    this.romanization,
    this.translation,
    this.words = const [],
  });

  final Duration time;
  final String text;

  /// 罗马音 / 音译（`romalrc`），可能为空。
  final String? romanization;
  final String? translation;
  final List<LyricWord> words;

  bool get hasWords => words.isNotEmpty;

  /// Plain text of this line including its romanization and translation, for
  /// clipboard export.
  String toPlainText() {
    final buffer = StringBuffer(text);
    final r = romanization;
    if (r != null && r.isNotEmpty) buffer.write('\n$r');
    final t = translation;
    if (t != null && t.isNotEmpty) buffer.write('\n$t');
    return buffer.toString();
  }
}

/// Parsed lyrics of a song: timed lines in playback order.
class SongLyric {
  const SongLyric({this.lines = const []});

  final List<LyricLine> lines;

  bool get isEmpty => lines.isEmpty;

  /// Full lyric text (with translations on following lines) for sharing/copying.
  String toPlainText() => lines.map((line) => line.toPlainText()).join('\n');

  /// Index of the line playing at [position], or `-1` before the first line.
  int activeIndexAt(Duration position) {
    var low = 0;
    var high = lines.length - 1;
    var result = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (lines[mid].time <= position) {
        result = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return result;
  }

  /// Parses an LRC document, merging optional [translation] lines, optional
  /// [romanization] (音译 / 罗马音) lines and optional NetEase word-by-word
  /// [yrc] lines.
  ///
  /// Translation and romanization timestamps usually match the original ones
  /// exactly, but the API occasionally offsets them by a few milliseconds, so
  /// lines within [_translationTolerance] are treated as belonging together.
  /// YRC lines match LRC timestamps within [_yrcTolerance]; songs without YRC
  /// keep plain LRC.
  factory SongLyric.parse({
    required String lrc,
    String translation = '',
    String yrc = '',
    String romanization = '',
  }) {
    final originals = _parseLrc(lrc);
    final yrcEntries = _parseYrc(yrc);

    String? Function(Duration) alignedMatcher(String source) {
      final entries = _parseLrc(source);
      var cursor = 0;
      return (Duration time) {
        if (entries.isEmpty) return null;
        while (cursor + 1 < entries.length &&
            (entries[cursor + 1].time - time).abs() <
                (entries[cursor].time - time).abs()) {
          cursor++;
        }
        if ((entries[cursor].time - time).abs() > _translationTolerance) {
          return null;
        }
        return entries[cursor].text;
      };
    }

    final nextTranslation = alignedMatcher(translation);
    final nextRomanization = alignedMatcher(romanization);

    if (originals.isEmpty) {
      // Rare fallback: YRC exists while plain LRC is missing.
      return SongLyric(
        lines: [
          for (final entry in yrcEntries)
            LyricLine(
              time: entry.start,
              text: entry.text,
              romanization: nextRomanization(entry.start),
              translation: nextTranslation(entry.start),
              words: entry.words,
            ),
        ],
      );
    }

    var yrcCursor = 0;
    final lines = <LyricLine>[];
    for (final entry in originals) {
      final text = nextTranslation(entry.time);
      final romanized = nextRomanization(entry.time);
      var words = const <LyricWord>[];
      if (yrcEntries.isNotEmpty) {
        while (yrcCursor + 1 < yrcEntries.length &&
            (yrcEntries[yrcCursor + 1].start - entry.time).abs() <
                (yrcEntries[yrcCursor].start - entry.time).abs()) {
          yrcCursor++;
        }
        final candidate = yrcEntries[yrcCursor];
        if ((candidate.start - entry.time).abs() <= _yrcTolerance &&
            candidate.words.isNotEmpty) {
          words = candidate.words;
        }
      }

      lines.add(
        LyricLine(
          time: entry.time,
          text: entry.text,
          romanization: romanized,
          translation: text,
          words: words,
        ),
      );
    }
    return SongLyric(lines: lines);
  }

  static const Duration _translationTolerance = Duration(milliseconds: 500);
  static const Duration _yrcTolerance = Duration(milliseconds: 650);

  static final RegExp _leadingTimeTag = RegExp(
    r'^\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]',
  );

  static final RegExp _yrcHeader = RegExp(r'^\[(\d+),(\d+)\]');
  static final RegExp _yrcWordTag = RegExp(r'\((\d+),(\d+),(\d+)\)');

  static List<_TimedText> _parseLrc(String source) {
    if (source.trim().isEmpty) return const [];
    final entries = <_TimedText>[];
    for (final raw in source.split('\n')) {
      var rest = raw.trimLeft();
      final times = <Duration>[];
      while (true) {
        final match = _leadingTimeTag.firstMatch(rest);
        if (match == null) break;
        times.add(_durationOf(match));
        rest = rest.substring(match.end);
      }
      if (times.isEmpty) continue;
      final text = rest.trim();
      if (text.isEmpty) continue;
      for (final time in times) {
        entries.add(_TimedText(time, text));
      }
    }
    entries.sort((a, b) => a.time.compareTo(b.time));
    return entries;
  }

  /// Parses YRC lines shaped like `[16210,3460](16210,670,0)还(16880,410,0)没`.
  /// JSON metadata header lines (`{"t":...}`) and malformed segments are skipped.
  static List<_YrcEntry> _parseYrc(String source) {
    if (source.trim().isEmpty) return const [];
    final entries = <_YrcEntry>[];
    for (final raw in source.split('\n')) {
      final line = raw.trimLeft();
      final header = _yrcHeader.firstMatch(line);
      if (header == null) continue;
      final lineStart = int.tryParse(header.group(1)!);
      if (lineStart == null) continue;
      final body = line.substring(header.end);

      final matches = _yrcWordTag.allMatches(body).toList();
      final words = <LyricWord>[];
      for (var i = 0; i < matches.length; i++) {
        final m = matches[i];
        final startMs = int.tryParse(m.group(1)!);
        final durMs = int.tryParse(m.group(2)!);
        if (startMs == null || durMs == null || durMs < 0) continue;
        final textEnd = i + 1 < matches.length
            ? matches[i + 1].start
            : body.length;
        var text = body.substring(m.end, textEnd);
        if (i == matches.length - 1) text = text.trimRight();
        if (text.isEmpty) continue;
        words.add(
          LyricWord(
            text: text,
            start: Duration(milliseconds: startMs),
            duration: Duration(milliseconds: durMs),
          ),
        );
      }
      if (words.isEmpty) continue;
      entries.add(
        _YrcEntry(
          start: Duration(milliseconds: lineStart),
          words: words,
          text: words.map((w) => w.text).join().trim(),
        ),
      );
    }
    entries.sort((a, b) => a.start.compareTo(b.start));
    return entries;
  }

  static Duration _durationOf(RegExpMatch match) {
    final minutes = int.parse(match.group(1)!);
    final seconds = int.parse(match.group(2)!);
    final fraction = match.group(3);
    final millis = switch (fraction?.length) {
      null => 0,
      1 => int.parse(fraction!) * 100,
      2 => int.parse(fraction!) * 10,
      _ => int.parse(fraction!.substring(0, 3)),
    };
    return Duration(minutes: minutes, seconds: seconds, milliseconds: millis);
  }
}

class _TimedText {
  const _TimedText(this.time, this.text);

  final Duration time;
  final String text;
}

class _YrcEntry {
  const _YrcEntry({
    required this.start,
    required this.words,
    required this.text,
  });

  final Duration start;
  final List<LyricWord> words;
  final String text;
}
