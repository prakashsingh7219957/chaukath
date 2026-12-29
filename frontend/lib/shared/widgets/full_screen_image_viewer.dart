import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';

const _mediaChannel = MethodChannel('com.chaukath.media');

/// Reusable full-screen pinch-to-zoom lightbox with 1-tap Save to Gallery
/// (`Pictures/Chaukath` via Android MediaStore — zero storage permission prompt!).
class FullScreenImageViewer extends StatefulWidget {
  const FullScreenImageViewer({
    super.key,
    required this.title,
    this.imageUrl,
    this.assetPath,
    this.localFilePath,
    this.memoryBytes,
  });

  final String title;
  final String? imageUrl;
  final String? assetPath;
  final String? localFilePath;
  final Uint8List? memoryBytes;

  static Future<void> open(
    BuildContext context, {
    required String title,
    String? imageUrl,
    String? assetPath,
    String? localFilePath,
    Uint8List? memoryBytes,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => FullScreenImageViewer(
          title: title,
          imageUrl: imageUrl,
          assetPath: assetPath,
          localFilePath: localFilePath,
          memoryBytes: memoryBytes,
        ),
      ),
    );
  }

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer> {
  final TransformationController _txCtrl = TransformationController();
  bool _saving = false;

  @override
  void dispose() {
    _txCtrl.dispose();
    super.dispose();
  }

  Future<Uint8List?> _loadBytes() async {
    if (widget.memoryBytes != null) return widget.memoryBytes;
    if (widget.localFilePath != null) {
      final f = File(widget.localFilePath!);
      if (await f.exists()) return f.readAsBytes();
    }
    if (widget.assetPath != null) {
      final data = await rootBundle.load(widget.assetPath!);
      return data.buffer.asUint8List();
    }
    if (widget.imageUrl != null && widget.imageUrl!.isNotEmpty) {
      final dio = Dio(
        BaseOptions(
          responseType: ResponseType.bytes,
          headers: const {'ngrok-skip-browser-warning': 'true'},
          receiveTimeout: const Duration(seconds: 25),
        ),
      );
      final res = await dio.get<List<int>>(widget.imageUrl!);
      if (res.data != null) return Uint8List.fromList(res.data!);
    }
    return null;
  }

  Future<void> _download() async {
    setState(() => _saving = true);
    try {
      final bytes = await _loadBytes();
      if (bytes == null || bytes.isEmpty) {
        throw Exception('No image bytes available');
      }
      final safeName = widget.title
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_|_$'), '');
      final fileName =
          '${safeName.isEmpty ? "chaukath" : safeName}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final ok = await _mediaChannel.invokeMethod<bool>(
        'saveImageBytes',
        {'bytes': bytes, 'fileName': fileName},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok == true
                ? 'Saved to Pictures / Chaukath!'
                : 'Could not save image on this device.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Download failed. Please check connection and retry.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget imageWidget;
    if (widget.imageUrl != null && widget.imageUrl!.isNotEmpty) {
      imageWidget = Image.network(
        widget.imageUrl!,
        headers: const {'ngrok-skip-browser-warning': 'true'},
        fit: BoxFit.contain,
        loadingBuilder: (_, child, progress) => progress == null
            ? child
            : const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
        errorBuilder: (_, __, ___) => widget.assetPath != null
            ? Image.asset(widget.assetPath!, fit: BoxFit.contain)
            : const Icon(Icons.broken_image_outlined,
                color: Colors.white54, size: 48),
      );
    } else if (widget.memoryBytes != null) {
      imageWidget = Image.memory(widget.memoryBytes!, fit: BoxFit.contain);
    } else if (widget.localFilePath != null) {
      imageWidget =
          Image.file(File(widget.localFilePath!), fit: BoxFit.contain);
    } else if (widget.assetPath != null) {
      imageWidget = Image.asset(widget.assetPath!, fit: BoxFit.contain);
    } else {
      imageWidget = const Icon(Icons.image_outlined, color: Colors.white54);
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.title,
          style: const TextStyle(fontSize: 15, color: Colors.white),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Save to Gallery',
            onPressed: _saving ? null : _download,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded),
          ),
        ],
      ),
      body: GestureDetector(
        onDoubleTap: () => _txCtrl.value = Matrix4.identity(),
        child: InteractiveViewer(
          transformationController: _txCtrl,
          minScale: 1.0,
          maxScale: 4.0,
          child: SizedBox.expand(child: Center(child: imageWidget)),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: _saving ? null : _download,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(
              _saving ? 'Saving...' : 'Download to Gallery (Pinch to Zoom)',
            ),
          ),
        ),
      ),
    );
  }
}
