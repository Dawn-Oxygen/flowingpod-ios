import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_quality.dart';
import 'package:flowingpod/core/models/play_mode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MediaTrack', () {
    test('round trips through JSON', () {
      const track = MediaTrack(
        title: '夜曲',
        artist: '周杰伦',
        cover: 'https://p1.music.126.net/a.jpg',
        songId: 186001,
        artistId: 6452,
        albumId: 32311,
        albumName: '十一月的萧邦',
        duration: Duration(minutes: 3, seconds: 50),
        vip: true,
      );
      final restored = MediaTrack.fromJson(track.toJson());
      expect(restored, track);
      expect(restored.songId, 186001);
      expect(restored.albumName, '十一月的萧邦');
      expect(restored.vip, isTrue);
      expect(restored.id, 'netease:186001');
      expect(restored.isResolved, isTrue);
    });

    test('compares by songId and ignores zero-id placeholders', () {
      const a = MediaTrack(title: 'A', artist: '', cover: '', songId: 5);
      const b = MediaTrack(title: 'B', artist: '', cover: '', songId: 5);
      const c = MediaTrack(title: 'C', artist: '', cover: '', songId: 6);
      expect(a, b);
      expect(a, isNot(c));
      expect(const MediaTrack(title: 'x', artist: '', cover: '').isResolved, isFalse);
    });
  });

  group('PlayMode', () {
    test('restores persisted values', () {
      expect(PlayMode.fromStorage('shuffle'), PlayMode.shuffle);
      expect(PlayMode.fromStorage(null), PlayMode.listLoop);
      expect(PlayMode.fromStorage('unknown'), PlayMode.listLoop);
    });

    test('cycles through every mode', () {
      expect(PlayMode.sequential.next, PlayMode.listLoop);
      expect(PlayMode.listLoop.next, PlayMode.singleLoop);
      expect(PlayMode.singleLoop.next, PlayMode.shuffle);
      expect(PlayMode.shuffle.next, PlayMode.sequential);
    });
  });

  group('NeteaseQuality', () {
    test('restores an unknown or missing preference to 极高', () {
      expect(NeteaseQuality.fromStorage('lossless'), NeteaseQuality.lossless);
      expect(NeteaseQuality.fromStorage('exhigh'), NeteaseQuality.exhigh);
      expect(NeteaseQuality.fromStorage(null), NeteaseQuality.fallback);
      expect(NeteaseQuality.fromStorage('bogus'), NeteaseQuality.fallback);
    });

    test('maps API level strings and ignores unknown ones', () {
      expect(NeteaseQuality.fromApiValue('hires'), NeteaseQuality.hires);
      expect(NeteaseQuality.fromApiValue('dolby'), isNull);
    });

    test('ranks the ladder from 标准 up to 臻音全景声', () {
      expect(NeteaseQuality.standard.index, 0);
      expect(
        NeteaseQuality.values.map((quality) => quality.index),
        orderedEquals(List.generate(NeteaseQuality.values.length, (i) => i)),
      );
      expect(
        NeteaseQuality.vivid.index,
        greaterThan(NeteaseQuality.hires.index),
      );
    });
  });
}
