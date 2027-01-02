import 'package:wmusic/state/cache_controller.dart';
import 'package:wmusic/state/effects_controller.dart';
import 'package:wmusic/state/lyric_provider.dart';
import 'package:wmusic/state/providers.dart';
import 'package:wmusic/state/settings_controller.dart';
import 'package:wmusic/state/update_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Clears every app preference while keeping the login session, local
/// playlists, history, downloads and cached media.
///
/// Providers are invalidated afterwards so the open UI picks up defaults; a
/// restart applies all of them (audio engine, lyric overlay, ...).
Future<void> resetAllSettings(WidgetRef ref) async {
  await ref
      .read(settingsRepositoryProvider)
      .resetToDefaults(
        extraKeys: const [
          LyricOffsetController.prefsKey,
          ShowLyricTranslationController.prefsKey,
          ShowLyricRomanizationController.prefsKey,
          LyricFontScaleController.prefsKey,
        ],
      );
  ref.invalidate(autoOpenPlayerProvider);
  ref.invalidate(themeModeProvider);
  ref.invalidate(dynamicColorProvider);
  ref.invalidate(themeSeedProvider);
  ref.invalidate(volumeLevelingProvider);
  ref.invalidate(downloadDirectoryProvider);
  ref.invalidate(downloadQualityProvider);
  ref.invalidate(neteaseQualityProvider);
  ref.invalidate(recordSearchHistoryProvider);
  ref.invalidate(recordPlayHistoryProvider);
  ref.invalidate(neteaseSearchAccountProvider);
  ref.invalidate(neteasePlaybackAccountProvider);
  ref.invalidate(updateFrequencyProvider);
  ref.invalidate(lyricOffsetProvider);
  ref.invalidate(showLyricTranslationProvider);
  ref.invalidate(showLyricRomanizationProvider);
  ref.invalidate(lyricFontScaleProvider);
  ref.invalidate(effectsControllerProvider);
  ref.invalidate(audioCacheStatusProvider);
}
