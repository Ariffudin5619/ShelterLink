import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:drc/utils/app_snackbar.dart';

// Full-screen image picker + uploader for reports.
class ReportImagesScreen extends StatefulWidget {
  const ReportImagesScreen({super.key});

  @override
  State<ReportImagesScreen> createState() => _ReportImagesScreenState();
}

class _ReportImagesScreenState extends State<ReportImagesScreen> {
  final List<XFile> _files = [];
  final List<Uint8List> _bytes = [];
  bool _uploading = false;

  Future<void> _pickMulti() async {
    try {
      final imgs = await ImagePicker().pickMultiImage(imageQuality: 75);
      if (imgs == null || imgs.isEmpty) return;
      final newBytes = <Uint8List>[];
      for (final f in imgs) {
        try {
          final b = await f.readAsBytes();
          newBytes.add(Uint8List.fromList(b));
        } catch (_) {}
      }
      setState(() {
        _files.addAll(imgs);
        _bytes.addAll(newBytes);
      });
    } catch (e) {
      AppSnackbar.showError(context, 'Pick failed: $e');
    }
  }

  Future<void> _takePhoto() async {
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 75,
      );
      if (f == null) return;
      try {
        final b = await f.readAsBytes();
        setState(() {
          _files.add(f);
          _bytes.add(Uint8List.fromList(b));
        });
      } catch (_) {
        setState(() => _files.add(f));
      }
    } catch (e) {
      AppSnackbar.showError(context, 'Camera failed: $e');
    }
  }

  Future<void> _uploadAndReturn() async {
    if (_bytes.isEmpty) {
      Navigator.pop(context, <String>[]);
      return;
    }
    setState(() => _uploading = true);
    final storage = FirebaseStorage.instance;
    final List<String> urls = [];
    final base = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < _bytes.length; i++) {
      try {
        final ref = storage.ref().child('reports_temp/$base/image_$i.jpg');
        debugPrint('Uploading ${i} -> reports_temp/$base/image_$i.jpg');
        final uploadTask = ref.putData(
          _bytes[i],
          SettableMetadata(contentType: 'image/jpeg'),
        );
        final snap = await uploadTask;
        final url = await snap.ref.getDownloadURL();
        debugPrint('Download URL: $url');
        urls.add(url);
      } catch (e) {
        // ignore individual failures
      }
    }
    if (mounted) Navigator.pop(context, urls);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Images'),
        actions: [
          TextButton(
            onPressed: _uploading
                ? null
                : () => Navigator.pop(context, <String>[]),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            Row(
              children: [
                ElevatedButton.icon(
                  onPressed: _pickMulti,
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Gallery'),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _takePhoto,
                  icon: const Icon(Icons.camera_alt),
                  label: const Text('Camera'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => setState(() {
                    _files.clear();
                    _bytes.clear();
                  }),
                  child: const Text('Clear'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _bytes.isEmpty
                  ? const Center(child: Text('No images selected'))
                  : GridView.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                      itemCount: _bytes.length,
                      itemBuilder: (c, i) => ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(_bytes[i], fit: BoxFit.cover),
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _uploading ? null : _uploadAndReturn,
              icon: _uploading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.upload),
              label: Text(_uploading ? 'Uploading...' : 'Upload & Return'),
            ),
          ],
        ),
      ),
    );
  }
}
