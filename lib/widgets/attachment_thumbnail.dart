import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/api_models.dart';
import '../services/api_session.dart';
import '../services/farmer_api.dart';
import 'photo_preview.dart';

class AttachmentThumbnail extends StatefulWidget {
  final String parentType;
  final String parentId;
  final double size;
  final String? fallbackParentType;
  final String? fallbackParentId;
  final Widget? placeholder;
  final String? previewTitle;

  const AttachmentThumbnail({
    super.key,
    required this.parentType,
    required this.parentId,
    this.size = 52,
    this.fallbackParentType,
    this.fallbackParentId,
    this.placeholder,
    this.previewTitle,
  });

  @override
  State<AttachmentThumbnail> createState() => _AttachmentThumbnailState();
}

class _ThumbData {
  const _ThumbData(this.files, this.bytes);
  final List<Attachment> files;
  final Uint8List bytes;
}

class _AttachmentThumbnailState extends State<AttachmentThumbnail> {
  late Future<_ThumbData?> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
    attachmentRevision.addListener(_onAttachmentsChanged);
  }

  @override
  void dispose() {
    attachmentRevision.removeListener(_onAttachmentsChanged);
    super.dispose();
  }

  void _onAttachmentsChanged() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  Future<_ThumbData?> _load() async {
    final api = context.read<ApiSession>().api;
    var files = await api.attachments(widget.parentType, widget.parentId);
    if (files.isEmpty &&
        widget.fallbackParentType != null &&
        (widget.fallbackParentId ?? '').isNotEmpty) {
      files = await api.attachments(
        widget.fallbackParentType!,
        widget.fallbackParentId!,
      );
    }
    if (files.isEmpty) return null;
    final bytes = await api.attachmentContent(files.first.id);
    return _ThumbData(files, bytes);
  }

  void _openPhoto(BuildContext context, _ThumbData data) {
    if (data.files.length <= 1) {
      showPhotoPreview(context, data.bytes, title: widget.previewTitle);
      return;
    }
    final api = context.read<ApiSession>().api;
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xE6000000),
      builder: (_) => _AttachmentGalleryDialog(
        api: api,
        files: data.files,
        title: widget.previewTitle,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_ThumbData?>(
    future: _future,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (data != null) {
        return Tooltip(
          message: data.files.length > 1
              ? 'แตะเพื่อดูรูปทั้งหมด ${data.files.length} รูป'
              : 'แตะเพื่อดูรูปใหญ่',
          child: GestureDetector(
            key: ValueKey(
              'attachment-photo-${widget.parentType}-${widget.parentId}',
            ),
            behavior: HitTestBehavior.opaque,
            onTap: () => _openPhoto(context, data),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    data.bytes,
                    width: widget.size,
                    height: widget.size,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _placeholder(),
                  ),
                ),
                if (data.files.length > 1)
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xE6000000),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '+${data.files.length - 1}',
                        style: const TextStyle(
                          fontSize: 7.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      }
      return _placeholder();
    },
  );

  Widget _placeholder() =>
      widget.placeholder ??
      SizedBox(
        width: widget.size,
        height: widget.size,
        child: const CircleAvatar(child: Icon(Icons.eco)),
      );
}

class _AttachmentGalleryDialog extends StatefulWidget {
  const _AttachmentGalleryDialog({
    required this.api,
    required this.files,
    this.title,
  });
  final FarmerApi api;
  final List<Attachment> files;
  final String? title;

  @override
  State<_AttachmentGalleryDialog> createState() =>
      _AttachmentGalleryDialogState();
}

class _AttachmentGalleryDialogState extends State<_AttachmentGalleryDialog> {
  final _pageController = PageController();
  late Future<List<Uint8List>> _bytesFuture;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _bytesFuture = Future.wait(
      widget.files.map((f) => widget.api.attachmentContent(f.id)),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
    key: const ValueKey('photo-gallery-dialog'),
    backgroundColor: Colors.black,
    child: SafeArea(
      child: Stack(
        children: [
          Positioned.fill(
            child: FutureBuilder<List<Uint8List>>(
              future: _bytesFuture,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: Colors.white70),
                  );
                }
                final images = snapshot.data!;
                return PageView.builder(
                  controller: _pageController,
                  itemCount: images.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (_, i) => InteractiveViewer(
                    key: ValueKey('photo-gallery-page-$i'),
                    minScale: 1,
                    maxScale: 5,
                    child: Center(
                      child: Image.memory(
                        images[i],
                        key: ValueKey('photo-gallery-image-$i'),
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned(
            top: 8,
            left: 14,
            right: 58,
            child: Text(
              (widget.title ?? '').trim().isEmpty
                  ? 'รูปภาพ'
                  : widget.title!.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              tooltip: 'ปิด',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(
                Icons.close_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 14,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0x99000000),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'รูปที่ ${_index + 1} / ${widget.files.length} · ปัดเพื่อดูรูปถัดไป',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
