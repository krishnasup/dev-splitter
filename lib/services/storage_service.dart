import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/video_item.dart';

class AppSettings {
  final bool autoSaveToGallery;
  final int defaultSplitSeconds;
  final String backendUrl;
  final bool preferHighestQuality;
  final bool hapticsEnabled;

  const AppSettings({
    this.autoSaveToGallery = true,
    this.defaultSplitSeconds = 30,
    this.backendUrl = '',
    this.preferHighestQuality = true,
    this.hapticsEnabled = true,
  });

  AppSettings copyWith({
    bool? autoSaveToGallery,
    int? defaultSplitSeconds,
    String? backendUrl,
    bool? preferHighestQuality,
    bool? hapticsEnabled,
  }) {
    return AppSettings(
      autoSaveToGallery: autoSaveToGallery ?? this.autoSaveToGallery,
      defaultSplitSeconds: defaultSplitSeconds ?? this.defaultSplitSeconds,
      backendUrl: backendUrl ?? this.backendUrl,
      preferHighestQuality: preferHighestQuality ?? this.preferHighestQuality,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
    );
  }
}

class StorageService {
  static const _kAutoSave = 'wh_auto_save';
  static const _kSplitSec = 'wh_split_sec';
  static const _kBackendUrl = 'wh_backend_url';
  static const _kPreferHd = 'wh_prefer_hd';
  static const _kHaptics = 'wh_haptics';

  late final Directory _rootDir;
  late final Directory downloadsDir;
  late final Directory splitsDir;
  late final Directory thumbsDir;
  late final File _vaultFile;

  Future<void> init() async {
    _rootDir = await getApplicationDocumentsDirectory();
    downloadsDir = Directory('${_rootDir.path}/whitehole_downloads');
    splitsDir = Directory('${_rootDir.path}/whitehole_splits');
    thumbsDir = Directory('${_rootDir.path}/whitehole_thumbs');
    _vaultFile = File('${_rootDir.path}/whitehole_vault.json');

    await Future.wait([
      downloadsDir.create(recursive: true),
      splitsDir.create(recursive: true),
      thumbsDir.create(recursive: true),
    ]);
  }

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      autoSaveToGallery: prefs.getBool(_kAutoSave) ?? true,
      defaultSplitSeconds: prefs.getInt(_kSplitSec) ?? 30,
      backendUrl: prefs.getString(_kBackendUrl) ?? '',
      preferHighestQuality: prefs.getBool(_kPreferHd) ?? true,
      hapticsEnabled: prefs.getBool(_kHaptics) ?? true,
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setBool(_kAutoSave, settings.autoSaveToGallery),
      prefs.setInt(_kSplitSec, settings.defaultSplitSeconds),
      prefs.setString(_kBackendUrl, settings.backendUrl.trim()),
      prefs.setBool(_kPreferHd, settings.preferHighestQuality),
      prefs.setBool(_kHaptics, settings.hapticsEnabled),
    ]);
  }

  Future<List<VideoItem>> loadVault() async {
    if (!await _vaultFile.exists()) return [];
    try {
      final raw = await _vaultFile.readAsString();
      final list = jsonDecode(raw) as List<dynamic>;
      final items = <VideoItem>[];
      for (final entry in list) {
        final item = VideoItem.fromJson(entry as Map<String, dynamic>);
        if (await File(item.filePath).exists()) {
          items.add(item);
        }
      }
      return items;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveVault(List<VideoItem> items) async {
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await _vaultFile.writeAsString(encoded, flush: true);
  }
}
