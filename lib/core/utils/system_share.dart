import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// 系统分享面板（`share_plus`）；抽象成接口方便在测试中替换。
abstract interface class SystemShare {
  /// 分享一段文本（可附带主题）。
  Future<void> shareText(String text, {String? subject, Rect? origin});

  /// 分享一个本地文件（例如已下载的音频或歌词海报 PNG）。
  Future<void> shareFile(
    String path, {
    String? text,
    String? subject,
    Rect? origin,
  });
}

/// 默认实现：调用 `share_plus` 打开系统分享面板。
class SharePlusSystemShare implements SystemShare {
  const SharePlusSystemShare();

  @override
  Future<void> shareText(String text, {String? subject, Rect? origin}) async {
    await SharePlus.instance.share(
      ShareParams(text: text, subject: subject, sharePositionOrigin: origin),
    );
  }

  @override
  Future<void> shareFile(
    String path, {
    String? text,
    String? subject,
    Rect? origin,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path)],
        text: text,
        subject: subject,
        sharePositionOrigin: origin,
      ),
    );
  }
}

/// 取 [context] 对应渲染区域在屏幕上的矩形，作为 iPad / macOS 分享弹窗的锚点。
Rect? shareOriginOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}
