import 'dart:typed_data';

import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/netease_event.dart';
import 'package:flowingpod/data/services/cloud_upload_service.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 发布动态：文本 + 最多 9 张配图，图片先上传到 NOS 再登记为动态图片。
class EventComposerPage extends ConsumerStatefulWidget {
  const EventComposerPage({super.key});

  @override
  ConsumerState<EventComposerPage> createState() => _EventComposerPageState();
}

class _EventComposerPageState extends ConsumerState<EventComposerPage> {
  static const int _maxImages = 9;
  static const int _maxLength = 140;

  final TextEditingController _textController = TextEditingController();
  final List<_ComposerImage> _images = [];
  bool _publishing = false;
  String _progressLabel = '';
  String? _error;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_publishing) return;
    final remaining = _maxImages - _images.length;
    if (remaining <= 0) {
      setState(() => _error = '最多只能添加 $_maxImages 张图片');
      return;
    }
    try {
      final picked = await ref.read(eventImagePickerProvider)(limit: remaining);
      if (!mounted || picked.isEmpty) return;
      setState(() {
        _error = null;
        _images.addAll([
          for (final image in picked.take(remaining))
            _ComposerImage(name: image.name, readBytes: image.readBytes),
        ]);
      });
      for (final image in _images.where((image) => image.bytes == null)) {
        try {
          final bytes = await image.readBytes();
          if (!mounted) return;
          setState(() => image.bytes = bytes);
        } catch (_) {
          // 预览失败不影响发布，发布时会重新读取。
        }
      }
    } catch (_) {
      if (mounted) setState(() => _error = '选择图片失败');
    }
  }

  Future<void> _publish() async {
    if (_publishing) return;
    final text = _textController.text.trim();
    if (text.isEmpty && _images.isEmpty) {
      setState(() => _error = '写点什么或选择图片再发布吧');
      return;
    }
    setState(() {
      _publishing = true;
      _error = null;
      _progressLabel = _images.isEmpty ? '正在发布…' : '正在上传图片…';
    });
    try {
      final uploader = ref.read(eventImageUploadServiceProvider);
      final pictures = <NeteaseEventPicture>[];
      for (var index = 0; index < _images.length; index++) {
        if (!mounted) return;
        setState(
          () => _progressLabel = '正在上传图片 ${index + 1}/${_images.length}…',
        );
        final image = _images[index];
        final bytes = image.bytes ?? await image.readBytes();
        pictures.add(
          await uploader.uploadImage(filename: image.name, bytes: bytes),
        );
      }
      if (!mounted) return;
      setState(() => _progressLabel = '正在发布…');
      await ref
          .read(neteaseRepositoryProvider)
          .publishEvent(text: text, pictures: pictures);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _publishing = false;
          _error = error.message;
        });
      }
    } on CloudUploadException catch (error) {
      if (mounted) {
        setState(() {
          _publishing = false;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _publishing = false;
          _error = '发布失败，请稍后重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PlayerScaffold(
      title: const Text('发布动态'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _textController,
            enabled: !_publishing,
            maxLines: 5,
            maxLength: _maxLength,
            decoration: const InputDecoration(
              hintText: '分享此刻的想法…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          if (_images.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var index = 0; index < _images.length; index++)
                  _ImagePreview(
                    image: _images[index],
                    onRemove: _publishing
                        ? null
                        : () => setState(() => _images.removeAt(index)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _publishing || _images.length >= _maxImages
                  ? null
                  : _pickImages,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text('添加图片（${_images.length}/$_maxImages）'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _publishing ? null : _publish,
            icon: _publishing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send_rounded),
            label: Text(_publishing ? _progressLabel : '发布'),
          ),
        ],
      ),
    );
  }
}

class _ComposerImage {
  _ComposerImage({required this.name, required this.readBytes});

  final String name;
  final Future<Uint8List> Function() readBytes;
  Uint8List? bytes;
}

class _ImagePreview extends StatelessWidget {
  const _ImagePreview({required this.image, required this.onRemove});

  final _ComposerImage image;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = image.bytes;
    return SizedBox(
      width: 88,
      height: 88,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: bytes != null
                ? Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => ColoredBox(
                      color: scheme.surfaceContainerHighest,
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
          ),
          if (onRemove != null)
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                tooltip: '移除图片',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 28,
                  height: 28,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: scheme.surface.withValues(alpha: 0.8),
                ),
                icon: const Icon(Icons.close_rounded, size: 16),
                onPressed: onRemove,
              ),
            ),
        ],
      ),
    );
  }
}
