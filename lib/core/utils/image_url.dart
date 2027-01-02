import 'secure_url.dart';

/// Helpers for NetEase cover URLs.
abstract final class ImageUrl {
  /// Ensures the URL uses HTTPS and optionally asks the CDN for a thumbnail at
  /// the displayed size via the `param` query.
  ///
  /// [height] defaults to [width]; pass it for artwork that is rendered in a
  /// non-square box so the download matches the displayed ratio.
  static String? resolve(String? url, {int? width, int? height}) {
    final result = SecureUrl.ensureHttps(url);
    if (result == null || result.isEmpty) return null;
    if (width == null) return result;

    final host = Uri.tryParse(result)?.host ?? '';
    if (_isNeteaseHost(host) && !result.contains('param=')) {
      final separator = result.contains('?') ? '&' : '?';
      return '$result${separator}param=${width}y${height ?? width}';
    }
    return result;
  }

  /// Requested pixel size for list thumbnails.
  static const int thumbnailWidth = 360;

  /// Browser User-Agent: NetEase CDN rejects requests carrying Dart's default
  /// `Dart/...` agent with 403.
  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  /// Headers required by the NetEase image CDN.
  static const Map<String, String> headers = {
    'User-Agent': userAgent,
    'Referer': 'https://music.163.com',
  };

  static bool _isNeteaseHost(String host) =>
      host == '126.net' || host.endsWith('.126.net');
}
