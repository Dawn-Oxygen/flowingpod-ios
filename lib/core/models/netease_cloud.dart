import 'package:flowingpod/core/models/json_utils.dart';

/// 云盘上传检查结果（`/api/cloud/upload/check`）。
class CloudUploadCheck {
  const CloudUploadCheck({required this.needUpload, this.songId = 0});

  /// 文件是否还需要上传到 NOS（云盘里已存在相同 MD5 时为 `false`）。
  final bool needUpload;

  /// 云盘资源占位 id，提交信息与发布时使用。
  final int songId;

  factory CloudUploadCheck.fromJson(Map<String, dynamic> json) =>
      CloudUploadCheck(
        needUpload: JsonUtils.boolean(json['needUpload'], fallback: true),
        songId: JsonUtils.integer(json['songId']),
      );
}

/// 动态配图的 NOS 上传凭证（`/nos/token/alloc`，`bucket=yyimgs`）。
class NeteaseEventImageToken {
  const NeteaseEventImageToken({
    required this.bucket,
    required this.docId,
    required this.objectKey,
    required this.token,
  });

  final String bucket;
  final String docId;
  final String objectKey;
  final String token;
}

/// 云盘上传的 NOS 令牌（`/nos/token/alloc`）。
class CloudUploadToken {
  const CloudUploadToken({
    required this.bucket,
    required this.objectKey,
    required this.token,
    required this.resourceId,
  });

  final String bucket;
  final String objectKey;
  final String token;
  final String resourceId;

  factory CloudUploadToken.fromJson(Map<String, dynamic> json) {
    final result = JsonUtils.map(json['result']);
    final body = result.isNotEmpty ? result : json;
    return CloudUploadToken(
      bucket: JsonUtils.string(body['bucket']),
      objectKey: JsonUtils.string(body['objectKey']),
      token: JsonUtils.string(body['token'] ?? body['tokenEnc']),
      resourceId: JsonUtils.string(body['resourceId']),
    );
  }
}
