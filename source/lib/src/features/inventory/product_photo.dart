import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/session.dart';

Future<String?> captureAndUploadPhoto(
  BuildContext context,
  WidgetRef ref,
  String kind,
) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (context) => SafeArea(
      child: Wrap(
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('التقاط صورة بالكاميرا'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('اختيار صورة من الجهاز'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  final image = await ImagePicker().pickImage(
    source: source,
    imageQuality: 82,
    maxWidth: 1600,
    maxHeight: 1600,
  );
  if (image == null) return null;
  final bytes = await image.readAsBytes();
  if (bytes.isEmpty || bytes.length > 4 * 1024 * 1024) {
    throw const FormatException(
      'الصورة فارغة أو أكبر من الحد المسموح (4 ميجابايت)',
    );
  }
  final isJpeg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
  final isPng = bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50;
  if (!isJpeg && !isPng) {
    throw const FormatException('صيغة الصورة غير مدعومة؛ استخدم JPG أو PNG');
  }
  final response = await ref.read(sessionProvider).value!.api!.post(
    '/api/files',
    {'data': base64Encode(bytes), 'kind': kind},
  );
  return response['id'] as String?;
}
