import 'package:flowingpod/core/api/netease_cookie_store.dart';
import 'package:flowingpod/data/repositories/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('privacy settings default to on and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repository = SettingsRepository(prefs);

    expect(repository.loadRecordSearchHistory(), isTrue);
    expect(repository.loadRecordPlayHistory(), isTrue);
    expect(repository.loadNeteaseSearchAccount(), isTrue);
    expect(repository.loadNeteasePlaybackAccount(), isTrue);

    await repository.setRecordSearchHistory(false);
    await repository.setRecordPlayHistory(false);
    await repository.setNeteaseSearchAccount(false);
    await repository.setNeteasePlaybackAccount(false);

    final reloaded = SettingsRepository(prefs);
    expect(reloaded.loadRecordSearchHistory(), isFalse);
    expect(reloaded.loadRecordPlayHistory(), isFalse);
    expect(reloaded.loadNeteaseSearchAccount(), isFalse);
    expect(reloaded.loadNeteasePlaybackAccount(), isFalse);
  });

  test('netease header drops login cookies but keeps device cookies', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = await NeteaseCookieStore.load(prefs);
    await store.mergeHeader('MUSIC_U=session; __csrf=csrf; MUSIC_A=token');

    final uri = Uri.parse('https://music.163.com/weapi/cloudsearch/pc');
    expect(store.headerFor(uri), contains('MUSIC_U=session'));

    final anonymous = store.headerFor(uri, includeAccount: false);
    expect(anonymous, contains('_ntes_nuid='));
    expect(anonymous, isNot(contains('MUSIC_U')));
    expect(anonymous, isNot(contains('__csrf')));
    expect(anonymous, isNot(contains('MUSIC_A')));
  });
}
