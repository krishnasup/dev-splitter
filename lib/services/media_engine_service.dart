import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';

class VideoInfo {
  final int durationMs;
  final int width;
  final int height;
  final int sizeBytes;

  const VideoInfo({
    required this.durationMs,
    required this.width,
    required this.height,
    required this.sizeBytes,
  });

  factory VideoInfo.fromMap(Map<dynamic, dynamic> map) => VideoInfo(
        durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
        width: (map['width'] as num?)?.toInt() ?? 0,
        height: (map['height'] as num?)?.toInt() ?? 0,
        sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      );
}

class SplitSegmentResult {
  final String path;
  final int index;
  final int startMs;
  final int endMs;
  final int durationMs;
  final int sizeBytes;

  const SplitSegmentResult({
    required this.path,
    required this.index,
    required this.startMs,
    required this.endMs,
    required this.durationMs,
    required this.sizeBytes,
  });

  factory SplitSegmentResult.fromMap(Map<dynamic, dynamic> map) => SplitSegmentResult(
        path: map['path'] as String,
        index: (map['index'] as num).toInt(),
        startMs: (map['startMs'] as num).toInt(),
        endMs: (map['endMs'] as num).toInt(),
        durationMs: (map['durationMs'] as num).toInt(),
        sizeBytes: (map['sizeBytes'] as num).toInt(),
      );
}

class MediaEngineService {
  static const MethodChannel _channel = MethodChannel('com.devsplitter.app/media_engine');

  Future<VideoInfo> getVideoInfo(String path) async {
    try {
      final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getVideoInfo',
        {'path': path},
      );
      if (result != null) return VideoInfo.fromMap(result);
    } catch (_) {
      // Fall back to file size only if native metadata fails (e.g., audio-only).
    }
    final size = await File(path).exists() ? await File(path).length() : 0;
    return VideoInfo(durationMs: 0, width: 0, height: 0, sizeBytes: size);
  }

  Future<String?> generateThumbnail({
    required String videoPath,
    required String outputPath,
    int timeMs = 500,
  }) async {
    try {
      final res = await _channel.invokeMethod<String>('generateThumbnail', {
        'path': videoPath,
        'timeMs': timeMs,
        'outputPath': outputPath,
      });
      return res;
    } catch (_) {
      return null;
    }
  }

  Future<VideoInfo> trimVideo({
    required String sourcePath,
    required int startMs,
    required int endMs,
    required String outputPath,
  }) async {
    final res = await _channel.invokeMethod<Map<dynamic, dynamic>>('trimVideo', {
      'path': sourcePath,
      'startMs': startMs,
      'endMs': endMs,
      'outputPath': outputPath,
    });
    if (res == null) {
      throw StateError('Native trim returned null');
    }
    final info = await getVideoInfo(outputPath);
    return VideoInfo(
      durationMs: (res['durationMs'] as num?)?.toInt() ?? info.durationMs,
      width: info.width,
      height: info.height,
      sizeBytes: (res['sizeBytes'] as num?)?.toInt() ?? info.sizeBytes,
    );
  }

  Future<List<SplitSegmentResult>> splitVideo({
    required String sourcePath,
    required int segmentSeconds,
    required String outputDir,
    required String prefix,
  }) async {
    final res = await _channel.invokeMethod<List<dynamic>>('splitVideo', {
      'path': sourcePath,
      'segmentSeconds': segmentSeconds,
      'outputDir': outputDir,
      'prefix': prefix,
    });
    if (res == null) return [];
    return res
        .map((e) => SplitSegmentResult.fromMap(e as Map<dynamic, dynamic>))
        .toList();
  }

  Future<GallerySaveResult> saveVideoToGallery(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      return const GallerySaveResult(
        success: false,
        message: 'Video file no longer exists on device.',
      );
    }
    final lower = path.toLowerCase();
    if (lower.endsWith('.ts')) {
      return const GallerySaveResult(
        success: false,
        message:
            'Raw .ts stream cannot be saved to iOS Photos. Re-download as MP4.',
      );
    }

    if (Platform.isIOS || Platform.isMacOS || Platform.isWindows) {
      try {
        final res = await _channel.invokeMethod<Map<dynamic, dynamic>>(
          'saveToPhotos',
          {'path': path},
        );
        final ok = res?['success'] == true;
        final status = res?['status']?.toString() ?? '';
        final msg = res?['message']?.toString() ?? 'Save failed';
        return GallerySaveResult(
          success: ok,
          message: msg,
          needsSettings: !ok && (status == 'denied' || status == 'restricted'),
        );
      } catch (e) {
        return GallerySaveResult(success: false, message: 'Save failed: $e');
      }
    }

    try {
      var hasAccess = await Gal.hasPermission(toAlbum: true);
      if (!hasAccess) {
        hasAccess = await Gal.requestPermission(toAlbum: true);
      }
      if (hasAccess) {
        await Gal.putVideo(path, album: 'Dev Splitter');
        return const GallerySaveResult(success: true, message: 'Saved to Dev Splitter album');
      }

      // Fall back to add-only permission (root Camera Roll without album access).
      var addOnlyAccess = await Gal.hasPermission(toAlbum: false);
      if (!addOnlyAccess) {
        addOnlyAccess = await Gal.requestPermission(toAlbum: false);
      }
      if (!addOnlyAccess) {
        return const GallerySaveResult(
          success: false,
          message: 'Photos access denied. Enable Photos access in device Settings.',
          needsSettings: true,
        );
      }
      await Gal.putVideo(path);
      return const GallerySaveResult(success: true, message: 'Saved to Photos / Gallery');
    } on GalException catch (e) {
      if (e.type == GalExceptionType.notSupportedFormat) {
        return const GallerySaveResult(
          success: false,
          message: 'Unsupported video format or corrupt file — cannot save to Photos.',
        );
      }
      if (e.type == GalExceptionType.permissionDenied) {
        return const GallerySaveResult(
          success: false,
          message: 'Photos permission denied in iOS/Android Settings.',
          needsSettings: true,
        );
      }
      return GallerySaveResult(
        success: false,
        message: 'Save failed: ${e.type.message}',
      );
    } catch (e) {
      return GallerySaveResult(success: false, message: 'Save failed: $e');
    }
  }

  Future<void> openAppSettings() async {
    if (Platform.isIOS || Platform.isMacOS || Platform.isWindows) {
      try {
        await _channel.invokeMethod<bool>('openAppSettings');
      } catch (_) {}
    }
  }

  Future<String> getAppVersion() async {
    try {
      final v = await _channel.invokeMethod<String>('getAppVersion');
      if (v != null && v.trim().isNotEmpty) return v.trim();
    } catch (_) {}
    return '1.0.0';
  }

  Future<bool> openExternalUrl(String url) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'openExternalUrl',
        {'url': url},
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }
}

class GallerySaveResult {
  final bool success;
  final String message;
  final bool needsSettings;

  const GallerySaveResult({
    required this.success,
    required this.message,
    this.needsSettings = false,
  });
}
