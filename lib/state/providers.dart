import 'package:flowingpod/core/api/netease_account_store.dart';
import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/utils/system_share.dart';
import 'package:flowingpod/data/repositories/local_downloads_repository.dart';
import 'package:flowingpod/data/repositories/local_history_repository.dart';
import 'package:flowingpod/data/repositories/local_recent_playlists_repository.dart';
import 'package:flowingpod/data/repositories/local_search_history_repository.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/data/repositories/settings_repository.dart';
import 'package:flowingpod/data/repositories/update_repository.dart';
import 'package:flowingpod/data/services/audio_cache.dart';
import 'package:flowingpod/data/services/audio_effects.dart';
import 'package:flowingpod/data/services/cloud_upload_service.dart';
import 'package:flowingpod/data/services/download_service.dart';
import 'package:flowingpod/data/services/event_image_service.dart';
import 'package:flowingpod/data/services/player_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The providers below are overridden in `main()` once the asynchronous
/// bootstrap (cookie jar, audio service) has finished.

/// NetEase API client; created in `main()` after the encrypted cookie jar has
/// been loaded, so the audio service and the UI share the same session.
final Provider<NeteaseClient> neteaseClientProvider = Provider<NeteaseClient>(
  (ref) => throw StateError('neteaseClientProvider must be overridden in main()'),
);

final Provider<SharedPreferences> sharedPreferencesProvider =
    Provider<SharedPreferences>(
      (ref) => throw StateError(
        'sharedPreferencesProvider must be overridden in main()',
      ),
    );

final Provider<FlowingAudioService> audioServiceProvider =
    Provider<FlowingAudioService>(
      (ref) => throw StateError('audioServiceProvider must be overridden'),
    );

/// Installed package metadata; loaded in `main()` so the version is available
/// synchronously to the UI and the update check.
final Provider<PackageInfo> packageInfoProvider = Provider<PackageInfo>(
  (ref) => throw StateError('packageInfoProvider must be overridden in main()'),
);

/// Sound-effect surface of the audio service, split out so tests can fake the
/// engine without constructing a real [FlowingAudioService].
final Provider<AudioEffects> audioEffectsProvider = Provider<AudioEffects>(
  (ref) => ref.watch(audioServiceProvider),
);

/// System share sheet; tests override it with a recording fake.
final Provider<SystemShare> systemShareProvider = Provider<SystemShare>(
  (ref) => const SharePlusSystemShare(),
);

// --- Repositories ---------------------------------------------------------

final Provider<NeteaseRepository> neteaseRepositoryProvider =
    Provider<NeteaseRepository>(
      (ref) => NeteaseRepository(ref.watch(neteaseClientProvider)),
    );

/// Resolves and saves downloadable audio files.
final Provider<DownloadService> downloadServiceProvider =
    Provider<DownloadService>((ref) {
      final service = DownloadService(
        ref.watch(neteaseRepositoryProvider),
        downloads: ref.watch(localDownloadsRepositoryProvider),
      );
      ref.onDispose(service.dispose);
      return service;
    });

/// 网易云盘上传服务（检查、令牌、NOS 上传、提交与发布）。
final Provider<CloudUploadService> cloudUploadServiceProvider =
    Provider<CloudUploadService>(
      (ref) => CloudUploadService(ref.watch(neteaseRepositoryProvider)),
    );

/// 云盘上传时的本地音频选择器；测试中可替换。
final Provider<Future<PickedCloudFile?> Function()> cloudFilePickerProvider =
    Provider<Future<PickedCloudFile?> Function()>(
      (ref) => pickAudioFileForCloudUpload,
    );

/// 动态配图上传服务（NOS `yyimgs` 凭证、上传与图片登记）。
final Provider<EventImageUploadService> eventImageUploadServiceProvider =
    Provider<EventImageUploadService>(
      (ref) => EventImageUploadService(ref.watch(neteaseRepositoryProvider)),
    );

/// 发布动态时的图片选择器；测试中可替换。
final Provider<Future<List<PickedEventImage>> Function({int limit})>
eventImagePickerProvider =
    Provider<Future<List<PickedEventImage>> Function({int limit})>(
      (ref) => pickEventImagesForUpload,
    );

/// Playback cache shared by the audio service and the settings page.
final Provider<AudioCache> audioCacheProvider = Provider<AudioCache>(
  (ref) => AudioCache(ref.watch(sharedPreferencesProvider)),
);

/// On-device play history.
final Provider<LocalHistoryRepository> localHistoryRepositoryProvider =
    Provider<LocalHistoryRepository>(
      (ref) => LocalHistoryRepository(ref.watch(sharedPreferencesProvider)),
    );

/// On-device record of the playlists played from.
final Provider<LocalRecentPlaylistsRepository>
localRecentPlaylistsRepositoryProvider =
    Provider<LocalRecentPlaylistsRepository>(
      (ref) => LocalRecentPlaylistsRepository(
        ref.watch(sharedPreferencesProvider),
      ),
    );

/// On-device search keywords submitted from the search page.
final Provider<LocalSearchHistoryRepository>
localSearchHistoryRepositoryProvider =
    Provider<LocalSearchHistoryRepository>(
      (ref) => LocalSearchHistoryRepository(
        ref.watch(sharedPreferencesProvider),
      ),
    );

/// On-device metadata of downloaded NetEase tracks.
final Provider<LocalDownloadsRepository> localDownloadsRepositoryProvider =
    Provider<LocalDownloadsRepository>(
      (ref) => LocalDownloadsRepository(ref.watch(sharedPreferencesProvider)),
    );

/// On-device app preferences.
final Provider<SettingsRepository> settingsRepositoryProvider =
    Provider<SettingsRepository>(
      (ref) => SettingsRepository(ref.watch(sharedPreferencesProvider)),
    );

/// Saved NetEase account snapshots used for switching accounts.
final Provider<NeteaseAccountStore> neteaseAccountStoreProvider =
    Provider<NeteaseAccountStore>(
      (ref) => NeteaseAccountStore(ref.watch(sharedPreferencesProvider)),
    );

/// Reads the project's GitCode release feed for update checks.
final Provider<UpdateRepository> updateRepositoryProvider =
    Provider<UpdateRepository>((ref) => UpdateRepository());
