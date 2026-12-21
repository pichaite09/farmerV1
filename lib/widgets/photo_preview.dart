// ignore_for_file: deprecated_member_use

import 'dart:typed_data';

import 'package:flutter/material.dart';

Future<void> showPhotoPreview(
  BuildContext context,
  Uint8List bytes, {
  String? title,
}) => showDialog<void>(
  context: context,
  barrierColor: const Color(0xE6000000),
  builder: (dialogContext) => Dialog.fullscreen(
    key: const ValueKey('photo-preview-dialog'),
    backgroundColor: Colors.black,
    child: SafeArea(
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: Image.memory(
                  bytes,
                  key: const ValueKey('photo-preview-image'),
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 64,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 14,
            right: 58,
            child: Text(
              (title ?? '').trim().isEmpty ? 'รูปภาพ' : title!.trim(),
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
              onPressed: () => Navigator.pop(dialogContext),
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
                child: const Text(
                  'ใช้สองนิ้วซูม/เลื่อนดูได้ · แตะปุ่มปิดเพื่อกลับ',
                  style: TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  ),
);
