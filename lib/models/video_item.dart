import 'package:dio/dio.dart';

class VideoItem {
  final String id;
  final String title;
  final String filePath;
  final String? thumbnailPath;
  final String? sourceUrl;
  final int durationMs;
  final int width;
  final int height;
  final int sizeBytes;
  final DateTime createdAt;
  final bool isSplitPart;
  final String? parentTitle;
  final int? partIndex;
  final int? totalParts;
  final bool savedToGallery;
  final String? qualityLabel;

  const VideoItem({
    required this.id,
    required this.title,
    required this.filePath,
    this.thumbnailPath,
    this.sourceUrl,
    required this.durationMs,
    required this.width,
    required this.height,
    required this.sizeBytes,
    required this.createdAt,
    this.isSplitPart = false,
    this.parentTitle,
    this.partIndex,
    this.totalParts,
    this.savedToGallery = false,
    this.qualityLabel,
  });

  String get resolutionBadge {
    if (qualityLabel != null && qualityLabel!.isNotEmpty) return qualityLabel!;
    final minDim = width < height ? width : height;
    if (minDim >= 2160) return '4K';
    if (minDim >= 1440) return '1440p';
    if (minDim >= 1080) return '1080p';
    if (minDim >= 720) return '720p';
    if (minDim >= 480) return '480p';
    if (minDim > 0) return '${minDim}p';
    return 'VIDEO';
  }

  VideoItem copyWith({
    String? title,
    String? filePath,
    String? thumbnailPath,
    bool? savedToGallery,
    int? durationMs,
    int? width,
    int? height,
    int? sizeBytes,
  }) {
    return VideoItem(
      id: id,
      title: title ?? this.title,
      filePath: filePath ?? this.filePath,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      sourceUrl: sourceUrl,
      durationMs: durationMs ?? this.durationMs,
      width: width ?? this.width,
      height: height ?? this.height,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      createdAt: createdAt,
      isSplitPart: isSplitPart,
      parentTitle: parentTitle,
      partIndex: partIndex,
      totalParts: totalParts,
      savedToGallery: savedToGallery ?? this.savedToGallery,
      qualityLabel: qualityLabel,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'filePath': filePath,
        'thumbnailPath': thumbnailPath,
        'sourceUrl': sourceUrl,
        'durationMs': durationMs,
        'width': width,
        'height': height,
        'sizeBytes': sizeBytes,
        'createdAt': createdAt.toIso8601String(),
        'isSplitPart': isSplitPart,
        'parentTitle': parentTitle,
        'partIndex': partIndex,
        'totalParts': totalParts,
        'savedToGallery': savedToGallery,
        'qualityLabel': qualityLabel,
      };

  factory VideoItem.fromJson(Map<String, dynamic> json) => VideoItem(
        id: json['id'] as String,
        title: json['title'] as String,
        filePath: json['filePath'] as String,
        thumbnailPath: json['thumbnailPath'] as String?,
        sourceUrl: json['sourceUrl'] as String?,
        durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
        width: (json['width'] as num?)?.toInt() ?? 0,
        height: (json['height'] as num?)?.toInt() ?? 0,
        sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
        isSplitPart: json['isSplitPart'] as bool? ?? false,
        parentTitle: json['parentTitle'] as String?,
        partIndex: (json['partIndex'] as num?)?.toInt(),
        totalParts: (json['totalParts'] as num?)?.toInt(),
        savedToGallery: json['savedToGallery'] as bool? ?? false,
        qualityLabel: json['qualityLabel'] as String?,
      );
}

class MediaFormatOption {
  final String id;
  final String label;
  final String ext;
  final String downloadUrl;
  final int? filesizeBytes;
  final bool isHls;
  final bool isAudioOnly;
  final bool viaCompanion;

  const MediaFormatOption({
    required this.id,
    required this.label,
    required this.ext,
    required this.downloadUrl,
    this.filesizeBytes,
    this.isHls = false,
    this.isAudioOnly = false,
    this.viaCompanion = false,
  });
}

class ResolvedMedia {
  final String originalUrl;
  final String title;
  final String? uploader;
  final String? thumbnailUrl;
  final int? durationSeconds;
  final List<MediaFormatOption> formats;
  final String extractorSource;

  const ResolvedMedia({
    required this.originalUrl,
    required this.title,
    this.uploader,
    this.thumbnailUrl,
    this.durationSeconds,
    required this.formats,
    required this.extractorSource,
  });
}

enum DownloadStage { resolving, downloading, finalizing, completed, failed, cancelled }

class DownloadTask {
  final String id;
  final String sourceUrl;
  final String title;
  final String qualityLabel;
  final DownloadStage stage;
  final double progress;
  final int receivedBytes;
  final int totalBytes;
  final double speedBytesPerSec;
  final String? errorMessage;
  final CancelToken cancelToken;

  const DownloadTask({
    required this.id,
    required this.sourceUrl,
    required this.title,
    required this.qualityLabel,
    required this.stage,
    this.progress = 0,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.speedBytesPerSec = 0,
    this.errorMessage,
    required this.cancelToken,
  });

  DownloadTask copyWith({
    String? title,
    String? qualityLabel,
    DownloadStage? stage,
    double? progress,
    int? receivedBytes,
    int? totalBytes,
    double? speedBytesPerSec,
    String? errorMessage,
  }) {
    return DownloadTask(
      id: id,
      sourceUrl: sourceUrl,
      title: title ?? this.title,
      qualityLabel: qualityLabel ?? this.qualityLabel,
      stage: stage ?? this.stage,
      progress: progress ?? this.progress,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      errorMessage: errorMessage ?? this.errorMessage,
      cancelToken: cancelToken,
    );
  }
}
