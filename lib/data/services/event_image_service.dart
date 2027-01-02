import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:file_picker/file_picker.dart';
import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/api/netease_endpoints.dart';
import 'package:flowingpod/core/models/netease_event.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/data/services/cloud_upload_service.dart';

/// 一张待上传的动态配图。
class PickedEventImage {
  const PickedEventImage({required this.name, required this.readBytes});

  final String name;
  final Future<Uint8List> Function() readBytes;
}

/// 打开系统图片选择器挑选动态配图（最多 [limit] 张）。
Future<List<PickedEventImage>> pickEventImagesForUpload({int limit = 9}) async {
  final picked = await FilePicker.pickFiles(type: FileType.image);
  final images = <PickedEventImage>[];
  for (final file in picked) {
    if (images.length >= limit) break;
    images.add(PickedEventImage(name: file.name, readBytes: file.readAsBytes));
  }
  return images;
}

/// 动态配图上传：申请 NOS 凭证 → 上传图片 → 登记为动态图片。
class EventImageUploadService {
  EventImageUploadService(this._repository, {CloudUploadTransport? transport})
    : _transport = transport ?? DioCloudUploadTransport();

  final NeteaseRepository _repository;
  final CloudUploadTransport _transport;

  Future<NeteaseEventPicture> uploadImage({
    required String filename,
    required Uint8List bytes,
    void Function(double progress)? onProgress,
  }) async {
    final dot = filename.lastIndexOf('.');
    final rawExt = dot > 0 ? filename.substring(dot + 1).toLowerCase() : 'jpg';
    final format = rawExt == 'jpeg' || rawExt.isEmpty ? 'jpg' : rawExt;
    final digest = crypto.md5.convert(bytes);
    try {
      onProgress?.call(0);
      final token = await _repository.allocEventImageToken(
        filename: filename,
        ext: format,
        md5: digest.toString(),
        length: bytes.length,
      );
      final bucket = token.bucket.isEmpty ? 'yyimgs' : token.bucket;
      final url =
          '${NeteaseEndpoints.eventImageUploadHost}/$bucket/'
          '${token.objectKey}?offset=0&complete=true&version=1.0';
      await _transport.upload(
        url: url,
        headers: {
          'x-nos-token': token.token,
          'Content-MD5': base64Encode(digest.bytes),
          'Content-Type': _mimeFor(format),
        },
        bytes: bytes,
        onSendProgress: (sent, total) {
          if (total > 0) {
            onProgress?.call((sent / total).clamp(0.0, 1.0));
          }
        },
      );
      onProgress?.call(1);
      return await _repository.registerEventImage(
        imgId: token.docId,
        format: format,
      );
    } on ApiException catch (error) {
      throw CloudUploadException(error.message);
    } on CloudUploadException {
      rethrow;
    } catch (_) {
      throw const CloudUploadException('图片上传失败，请稍后重试');
    }
  }

  String _mimeFor(String format) => switch (format) {
    'png' => 'image/png',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };
}
