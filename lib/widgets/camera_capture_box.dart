import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class CameraCaptureBox extends StatefulWidget {
  final ValueChanged<XFile?> onImagePicked;

  const CameraCaptureBox({super.key, required this.onImagePicked});

  @override
  State<CameraCaptureBox> createState() => _CameraCaptureBoxState();
}

class _CameraCaptureBoxState extends State<CameraCaptureBox> {
  final ImagePicker _picker = ImagePicker();
  XFile? _capturedImage;
  bool _isLoading = false;

  Future<void> _takePhoto() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80, // ضغط خفيف لتسريع الرفع وتوفير المساحة
        preferredCameraDevice: CameraDevice.rear,
      );

      if (!mounted) return;

      if (photo != null) {
        setState(() => _capturedImage = photo);
        widget.onImagePicked(photo);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذّر فتح الكاميرا، تحققي من صلاحية الكاميرا على الجهاز',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _removePhoto() {
    setState(() => _capturedImage = null);
    widget.onImagePicked(null);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_capturedImage != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: kIsWeb
                ? Image.network(
              _capturedImage!.path,
              height: 200,
              width: double.infinity,
              fit: BoxFit.cover,
            )
                : Image.file(
              File(_capturedImage!.path),
              height: 200,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _takePhoto,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('إعادة التصوير'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _removePhoto,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('حذف'),
                ),
              ),
            ],
          ),
        ] else ...[
          ElevatedButton.icon(
            onPressed: _isLoading ? null : _takePhoto,
            icon: _isLoading
                ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
                : const Icon(Icons.camera_alt),
            label: Text(
              _isLoading ? 'جاري فتح الكاميرا...' : 'التقاط صورة بالكاميرا',
            ),
          ),
        ],
      ],
    );
  }
}