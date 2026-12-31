import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/video_item.dart';
import 'media_engine_service.dart';
import 'storage_service.dart';
import 'video_extractor_service.dart';

class AppController extends ChangeNotifier {
  final StorageService storage;
  final MediaEngineService mediaEngine;
  final VideoExtractorService extractor;

  AppController({
    required this.storage,
    required this.mediaEngine,
    required this.extractor,
  });

  AppSettings _settings = const AppSettings();
  List<VideoItem> _vault = [];
  final List<DownloadTask> _tasks = [];
  bool _isInitialized = false;
  bool _companionOnline = false;
  bool _isSplitting = false;

  AppSettings get settings => _settings;
  List<VideoItem> get vault => List.unmodifiable(_vault);
  List<DownloadTask> get activeTasks => List.unmodifiable(_tasks);
  bool get isInitialized => _isInitialized;
  bool get companionOnline => _companionOnline;
  bool get isSplitting => _isSplitting;

  Future<void> init() async {
    await storage.init();
    _settings = await storage.loadSettings();
    _vault = await storage.loadVault();
    _isInitialized = true;
    notifyListeners();
    if (_settings.backendUrl.isNotEmpty) {
      checkCompanionStatus();
    }
  }

  Future<void> triggerHaptic() async {
    if (_settings.hapticsEnabled) {
      await HapticFeedback.lightImpact();
    }
  }

  Future<void> updateSettings(AppSettings updated) async {
    _settings = updated;
    await storage.saveSettings(updated);
    notifyListeners();
    if (updated.backendUrl.isNotEmpty) {
      await checkCompanionStatus();
    } else {
      _companionOnline = false;
      notifyListeners();
    }
  }

  Future<bool> checkCompanionStatus() async {
    _companionOnline = await extractor.checkCompanionHealth(_settings.backendUrl);
    notifyListeners();
    return _companionOnline;
  }

  Future<ResolvedMedia> resolveUrl(String url) async {
    return extractor.resolveUrl(url, backendUrl: _settings.backendUrl);
  }

  Future<VideoItem?> startDownload({
    required ResolvedMedia resolved,
    required MediaFormatOption format,
  }) async {
    await triggerHaptic();
    final taskId = 'dl_${DateTime.now().microsecondsSinceEpoch}';
    final cancelToken = CancelToken();

    final task = DownloadTask(
      id: taskId,
      sourceUrl: resolved.originalUrl,
      title: resolved.title,
      qualityLabel: format.label,
      stage: DownloadStage.downloading,
      cancelToken: cancelToken,
    );
    _tasks.insert(0, task);
    notifyListeners();

    final safeSlug = resolved.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final baseName = safeSlug.isEmpty ? 'dev_splitter' : safeSlug;
    final outPath =
        '${storage.downloadsDir.path}/${baseName}_${DateTime.now().millisecondsSinceEpoch}.${format.ext}';

    try {
      await extractor.downloadMedia(
        format: format,
        savePath: outPath,
        cancelToken: cancelToken,
        onProgress: (received, total, speed) {
          final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
          _updateTask(
            taskId,
            (t) => t.copyWith(
              progress: progress,
              receivedBytes: received,
              totalBytes: total,
              speedBytesPerSec: speed,
            ),
          );
        },
      );

      _updateTask(
        taskId,
        (t) => t.copyWith(stage: DownloadStage.finalizing, progress: 1.0),
      );

      final info = await mediaEngine.getVideoInfo(outPath);
      final thumbPath = '${storage.thumbsDir.path}/$taskId.jpg';
      final generatedThumb = format.isAudioOnly
          ? null
          : await mediaEngine.generateThumbnail(videoPath: outPath, outputPath: thumbPath);

      bool savedGallery = false;
      if (_settings.autoSaveToGallery && !format.isAudioOnly) {
        final saveRes = await mediaEngine.saveVideoToGallery(outPath);
        savedGallery = saveRes.success;
      }

      final item = VideoItem(
        id: taskId,
        title: resolved.title,
        filePath: outPath,
        thumbnailPath: generatedThumb,
        sourceUrl: resolved.originalUrl,
        durationMs: info.durationMs > 0
            ? info.durationMs
            : ((resolved.durationSeconds ?? 0) * 1000),
        width: info.width,
        height: info.height,
        sizeBytes: info.sizeBytes,
        createdAt: DateTime.now(),
        savedToGallery: savedGallery,
        qualityLabel: format.label,
      );

      _vault.insert(0, item);
      await storage.saveVault(_vault);
      _updateTask(taskId, (t) => t.copyWith(stage: DownloadStage.completed));
      notifyListeners();

      Future.delayed(const Duration(seconds: 3), () {
        _tasks.removeWhere((t) => t.id == taskId);
        notifyListeners();
      });

      return item;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        _updateTask(taskId, (t) => t.copyWith(stage: DownloadStage.cancelled));
      } else {
        _updateTask(
          taskId,
          (t) => t.copyWith(
            stage: DownloadStage.failed,
            errorMessage: e.message ?? 'Download failed',
          ),
        );
      }
      return null;
    } catch (e) {
      _updateTask(
        taskId,
        (t) => t.copyWith(
          stage: DownloadStage.failed,
          errorMessage: e.toString().replaceFirst('Exception: ', ''),
        ),
      );
      return null;
    }
  }

  void cancelDownload(String taskId) {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx != -1 && !_tasks[idx].cancelToken.isCancelled) {
      _tasks[idx].cancelToken.cancel('Cancelled by user');
    }
  }

  void dismissTask(String taskId) {
    _tasks.removeWhere((t) => t.id == taskId);
    notifyListeners();
  }

  Future<VideoItem> importLocalVideo(String sourcePath, {String? customTitle}) async {
    final file = File(sourcePath);
    final rawName = customTitle ?? file.uri.pathSegments.last.split('.').first;
    final info = await mediaEngine.getVideoInfo(sourcePath);
    final id = 'loc_${DateTime.now().microsecondsSinceEpoch}';
    final thumbPath = '${storage.thumbsDir.path}/$id.jpg';
    final thumb = await mediaEngine.generateThumbnail(
      videoPath: sourcePath,
      outputPath: thumbPath,
    );

    final item = VideoItem(
      id: id,
      title: rawName.isEmpty ? 'Local Video' : rawName,
      filePath: sourcePath,
      thumbnailPath: thumb,
      durationMs: info.durationMs,
      width: info.width,
      height: info.height,
      sizeBytes: info.sizeBytes,
      createdAt: DateTime.now(),
    );

    _vault.insert(0, item);
    await storage.saveVault(_vault);
    notifyListeners();
    return item;
  }

  Future<List<VideoItem>> splitVideoIntoParts({
    required VideoItem source,
    required int segmentSeconds,
  }) async {
    _isSplitting = true;
    notifyListeners();
    try {
      final batchDir = Directory(
        '${storage.splitsDir.path}/split_${DateTime.now().millisecondsSinceEpoch}',
      );
      final prefix = source.title
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final safePrefix = prefix.isEmpty ? 'clip' : prefix;

      final segments = await mediaEngine.splitVideo(
        sourcePath: source.filePath,
        segmentSeconds: segmentSeconds,
        outputDir: batchDir.path,
        prefix: safePrefix,
      );

      final created = <VideoItem>[];
      final sourceInfo = await mediaEngine.getVideoInfo(source.filePath);

      for (final seg in segments) {
        final id = 'sp_${DateTime.now().microsecondsSinceEpoch}_${seg.index}';
        final thumbPath = '${storage.thumbsDir.path}/$id.jpg';
        final thumb = await mediaEngine.generateThumbnail(
          videoPath: seg.path,
          outputPath: thumbPath,
        );
        bool savedGallery = false;
        if (_settings.autoSaveToGallery) {
          final saveRes = await mediaEngine.saveVideoToGallery(seg.path);
          savedGallery = saveRes.success;
        }

        final item = VideoItem(
          id: id,
          title: '${source.title} · Part ${seg.index}/${segments.length}',
          filePath: seg.path,
          thumbnailPath: thumb,
          durationMs: seg.durationMs,
          width: sourceInfo.width,
          height: sourceInfo.height,
          sizeBytes: seg.sizeBytes,
          createdAt: DateTime.now(),
          isSplitPart: true,
          parentTitle: source.title,
          partIndex: seg.index,
          totalParts: segments.length,
          savedToGallery: savedGallery,
        );
        created.add(item);
      }

      _vault.insertAll(0, created.reversed);
      await storage.saveVault(_vault);
      await triggerHaptic();
      return created;
    } finally {
      _isSplitting = false;
      notifyListeners();
    }
  }

  Future<VideoItem> trimVideoRange({
    required VideoItem source,
    required int startMs,
    required int endMs,
  }) async {
    _isSplitting = true;
    notifyListeners();
    try {
      final id = 'tr_${DateTime.now().microsecondsSinceEpoch}';
      final outPath = '${storage.splitsDir.path}/${id}_trim.mp4';
      final trimmedInfo = await mediaEngine.trimVideo(
        sourcePath: source.filePath,
        startMs: startMs,
        endMs: endMs,
        outputPath: outPath,
      );
      final thumbPath = '${storage.thumbsDir.path}/$id.jpg';
      final thumb = await mediaEngine.generateThumbnail(
        videoPath: outPath,
        outputPath: thumbPath,
      );
      bool savedGallery = false;
      if (_settings.autoSaveToGallery) {
        final saveRes = await mediaEngine.saveVideoToGallery(outPath);
        savedGallery = saveRes.success;
      }

      final item = VideoItem(
        id: id,
        title: '${source.title} (Trimmed)',
        filePath: outPath,
        thumbnailPath: thumb,
        durationMs: trimmedInfo.durationMs,
        width: trimmedInfo.width,
        height: trimmedInfo.height,
        sizeBytes: trimmedInfo.sizeBytes,
        createdAt: DateTime.now(),
        isSplitPart: true,
        parentTitle: source.title,
        savedToGallery: savedGallery,
      );

      _vault.insert(0, item);
      await storage.saveVault(_vault);
      await triggerHaptic();
      return item;
    } finally {
      _isSplitting = false;
      notifyListeners();
    }
  }

  Future<GallerySaveResult> saveToGallery(VideoItem item) async {
    final res = await mediaEngine.saveVideoToGallery(item.filePath);
    if (res.success) {
      final idx = _vault.indexWhere((e) => e.id == item.id);
      if (idx != -1) {
        _vault[idx] = _vault[idx].copyWith(savedToGallery: true);
        await storage.saveVault(_vault);
        notifyListeners();
      }
    }
    return res;
  }

  Future<void> openAppSettings() => mediaEngine.openAppSettings();

  Future<String> getAppVersion() => mediaEngine.getAppVersion();

  Future<bool> openExternalUrl(String url) => mediaEngine.openExternalUrl(url);

  Future<void> deleteVideo(VideoItem item) async {
    _vault.removeWhere((e) => e.id == item.id);
    await storage.saveVault(_vault);
    try {
      final f = File(item.filePath);
      if (await f.exists()) await f.delete();
      if (item.thumbnailPath != null) {
        final t = File(item.thumbnailPath!);
        if (await t.exists()) await t.delete();
      }
    } catch (_) {}
    notifyListeners();
  }

  void _updateTask(String id, DownloadTask Function(DownloadTask) transform) {
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx != -1) {
      _tasks[idx] = transform(_tasks[idx]);
      notifyListeners();
    }
  }
}
