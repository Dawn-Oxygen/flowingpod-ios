import 'dart:convert';

import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/api/netease_cookie_store.dart';
import 'package:flowingpod/core/api/netease_crypto.dart';
import 'package:flowingpod/core/api/netease_endpoints.dart';
import 'package:flowingpod/core/models/json_utils.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Low level HTTP client for the NetEase web API.
///
/// Requests are encrypted locally with the same `weapi` scheme the web player
/// uses, so no proxy or self-hosted API service is required.
class NeteaseClient {
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  NeteaseClient(this.cookies)
    : _dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 20),
          sendTimeout: const Duration(seconds: 20),
          responseType: ResponseType.json,
          validateStatus: (_) => true,
        ),
      );

  /// Loads the encrypted cookie jar before the client is constructed.
  static Future<NeteaseClient> create(SharedPreferences prefs) async =>
      NeteaseClient(await NeteaseCookieStore.load(prefs));

  final Dio _dio;
  final NeteaseCookieStore cookies;

  bool get isLoggedIn => cookies.hasSession;

  /// Sends an encrypted request and returns the decoded JSON body.
  ///
  /// The business `code` is not validated here, because login polling routes
  /// use it as a status value. Call [expectOk] for ordinary operations.
  Future<Map<String, dynamic>> request(
    String path, {
    Map<String, Object?> data = const {},
    bool requireLogin = false,
    bool includeAccount = true,
  }) async {
    if (requireLogin && !isLoggedIn) {
      throw ApiException(code: -101, message: '网易云账号未登录', path: path);
    }

    final encrypted = NeteaseCrypto.weapi({
      ...data,
      // The web player always sends the CSRF token (empty before login) and
      // opts out of encrypted responses.
      'csrf_token': includeAccount ? cookies['__csrf'] ?? '' : '',
      'e_r': false,
    });
    final uri = Uri.parse('${NeteaseEndpoints.host}/weapi$path');
    final cookie = cookies.headerFor(uri, includeAccount: includeAccount);
    try {
      final response = await _dio.postUri<dynamic>(
        uri,
        data: encrypted,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: {
            'User-Agent': _userAgent,
            'Referer': 'https://music.163.com',
            'Origin': 'https://music.163.com',
            'Accept': 'application/json, text/plain, */*',
            if (cookie.isNotEmpty) 'Cookie': cookie,
          },
        ),
      );
      final setCookie = response.headers['set-cookie'];
      if (setCookie != null && setCookie.isNotEmpty) {
        await cookies.applySetCookie(setCookie);
      }
      return _decodeBody(response, path);
    } on DioException catch (error) {
      throw _transportError(error, path);
    }
  }

  /// Sends an eapi-encrypted request to `interface.music.163.com`.
  ///
  /// [path] must be the `/api/...` route; it is used verbatim in the signature
  /// while the HTTP request is sent to `/eapi/...`. `e_r: false` asks for plain
  /// JSON responses, with hex-body decryption as a fallback.
  Future<Map<String, dynamic>> requestEapi(
    String path, {
    Map<String, Object?> data = const {},
    bool requireLogin = false,
    bool includeAccount = true,
  }) async {
    if (!path.startsWith('/api/')) {
      throw ArgumentError.value(path, 'path', 'eapi path must start with /api/');
    }
    if (requireLogin && !isLoggedIn) {
      throw ApiException(code: -101, message: '网易云账号未登录', path: path);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final headerMap = <String, String>{
      'osver': '16.2',
      'deviceId': cookies['deviceId'] ?? '',
      'os': 'ios',
      'appver': '9.0.90',
      'versioncode': '5038',
      'mobilename': 'iPhone13,2',
      'buildver': '${now ~/ 1000}',
      'resolution': '1179x2556',
      '__csrf': cookies['__csrf'] ?? '',
      'channel': 'netease',
      'requestId': '${now}_${(now % 1000).toString().padLeft(3, '0')}',
      if ((cookies['MUSIC_U'] ?? '').isNotEmpty)
        'MUSIC_U': cookies['MUSIC_U']!,
      if ((cookies['MUSIC_A'] ?? '').isNotEmpty)
        'MUSIC_A': cookies['MUSIC_A']!,
    };
    final encrypted = NeteaseCrypto.eapi(path, {
      ...data,
      'header': headerMap,
      'e_r': false,
    });
    final eapiPath = '/eapi${path.substring(4)}';
    final uri = Uri.parse('${NeteaseEndpoints.eapiHost}$eapiPath');
    final cookie = cookies.headerFor(uri, includeAccount: includeAccount);
    try {
      final response = await _dio.postUri<dynamic>(
        uri,
        data: encrypted,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: {
            'User-Agent': 'NeteaseMusic 9.0.90/5038 (iPhone; iOS 16.2; zh_CN)',
            'Accept': '*/*',
            if (cookie.isNotEmpty) 'Cookie': cookie,
          },
        ),
      );
      final setCookie = response.headers['set-cookie'];
      if (setCookie != null && setCookie.isNotEmpty) {
        await cookies.applySetCookie(setCookie);
      }
      return _decodeEapiBody(response, path);
    } on DioException catch (error) {
      throw _transportError(error, path);
    }
  }

  Map<String, dynamic> _decodeEapiBody(
    Response<dynamic> response,
    String path,
  ) {
    Object? body = response.data;
    if (body is String) {
      final trimmed = body.trim();
      if (trimmed.isEmpty) {
        body = null;
      } else if (trimmed.startsWith('{')) {
        body = jsonDecode(trimmed);
      } else {
        try {
          return NeteaseCrypto.decryptEapiHex(trimmed);
        } on FormatException {
          try {
            body = jsonDecode(trimmed);
          } on FormatException {
            throw ApiException(
              code: response.statusCode ?? -1,
              message: '网易云接口响应解析失败',
              path: path,
            );
          }
        }
      }
    }
    if (body is! Map) {
      throw ApiException(
        code: response.statusCode ?? -1,
        message: '网易云接口响应格式异常',
        path: path,
      );
    }
    return body.map((key, value) => MapEntry('$key', value));
  }

  /// Throws unless the response carries a successful code.
  Map<String, dynamic> expectOk(Map<String, dynamic> response, String path) {
    final rawCode = response['code'];
    // Some routes omit the code and rely on the HTTP status (already 2xx).
    final code = rawCode == null
        ? 200
        : JsonUtils.integer(rawCode, fallback: 200);
    if (code != 200) {
      throw ApiException(
        code: code,
        message: _errorMessage(code, response),
        path: path,
      );
    }
    return response;
  }

  Map<String, dynamic> _decodeBody(Response<dynamic> response, String path) {
    Object? body = response.data;
    if (body is String) {
      try {
        body = body.isEmpty ? null : jsonDecode(body);
      } on FormatException {
        body = null;
      }
    }
    if (body is! Map) {
      throw ApiException(
        code: response.statusCode ?? -1,
        message: '网易云接口响应格式异常',
        path: path,
      );
    }
    return body.map((key, value) => MapEntry('$key', value));
  }

  String _errorMessage(int code, Map<String, dynamic> response) {
    final upstream = JsonUtils.string(
      response['message'] ?? response['msg'] ?? response['error'],
    );
    const mapped = {
      301: '需要登录网易云账号',
      -460: '操作过于频繁，请稍后重试',
      400: '请求参数有误',
      404: '资源不存在或已被删除',
      502: '网易云接口暂时不可用，请稍后重试',
    };
    // Permission/privacy rejections (e.g. private messages, comments) carry a
    // specific upstream message alongside code 400; prefer it over generic text.
    if (upstream.isNotEmpty && upstream != '0') return upstream;
    if (mapped.containsKey(code)) return mapped[code]!;
    return '网易云请求失败（$code）';
  }

  ApiException _transportError(DioException error, String path) {
    final message = switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => '网络连接超时，请稍后重试',
      DioExceptionType.connectionError => '网络连接失败，请检查网络设置',
      DioExceptionType.badCertificate => '证书校验失败',
      DioExceptionType.cancel => '请求已取消',
      _ => '网络请求失败：${error.message ?? error.type.name}',
    };
    return ApiException(code: -1, message: message, path: path);
  }
}
