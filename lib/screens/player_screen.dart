import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../models/video_item.dart';
import '../services/app_controller.dart';
import '../theme/whitehole_theme.dart';

class PlayerScreen extends StatefulWidget {
  final VideoItem item;
  final AppController controller;
  final VoidCallback? onSplitRequested;

  const PlayerScreen({
    super.key,
    required this.item,
    required this.controller,
    this.onSplitRequested,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final VideoPlayerController _vp;
  bool _ready = false;
  String? _loadError;
  double _speed = 1.0;

  @override
  void initState() {
    super.initState();
    final file = File(widget.item.filePath);
    if (!file.existsSync()) {
      _loadError = 'Video file was not found on device.';
      _vp = VideoPlayerController.file(file);
      return;
    }

    _vp = VideoPlayerController.file(file);
    _vp.addListener(() {
      if (!mounted) return;
      if (_vp.value.hasError && _loadError == null) {
        setState(() {
          _loadError = _vp.value.errorDescription ??
              'This media format cannot be played by the native player.';
        });
      } else {
        setState(() {});
      }
    });

    _vp.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _vp.play();
      _vp.setLooping(true);
    }).catchError((Object err) {
      if (!mounted) return;
      final isTs = widget.item.filePath.toLowerCase().endsWith('.ts');
      setState(() {
        _loadError = isTs
            ? 'This item was saved as a raw .ts stream, which iOS cannot play directly. Please delete and re-download the link (now downloads MP4).'
            : 'Failed to load video: $err';
      });
    });
  }

  @override
  void dispose() {
    _vp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final posMs = _vp.value.position.inMilliseconds;
    final durMs = _vp.value.duration.inMilliseconds;

    return Scaffold(
      backgroundColor: WhiteholeColors.abyss,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      widget.item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Share',
                    icon: const Icon(Icons.ios_share_rounded),
                    onPressed: () => SharePlus.instance.share(
                      ShareParams(files: [XFile(widget.item.filePath)]),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: _loadError != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 46,
                              color: WhiteholeColors.crimson,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _loadError!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                color: WhiteholeColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: () async {
                                await widget.controller.deleteVideo(widget.item);
                                if (context.mounted) Navigator.of(context).pop();
                              },
                              icon: const Icon(Icons.delete_outline_rounded,
                                  color: WhiteholeColors.crimson),
                              label: const Text(
                                'Delete Broken File',
                                style: TextStyle(color: WhiteholeColors.crimson),
                              ),
                            ),
                          ],
                        ),
                      )
                    : _ready
                        ? GestureDetector(
                            onTap: () =>
                                _vp.value.isPlaying ? _vp.pause() : _vp.play(),
                            child: AspectRatio(
                              aspectRatio: _vp.value.aspectRatio == 0
                                  ? 16 / 9
                                  : _vp.value.aspectRatio,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  VideoPlayer(_vp),
                                  if (!_vp.value.isPlaying)
                                    Container(
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: WhiteholeColors.abyss
                                            .withValues(alpha: 0.65),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.play_arrow_rounded,
                                        size: 46,
                                        color: WhiteholeColors.whiteGold,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          )
                        : const CircularProgressIndicator(
                            color: WhiteholeColors.iceCyan),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: const BoxDecoration(
                color: WhiteholeColors.obsidian,
                border: Border(top: BorderSide(color: WhiteholeColors.border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        formatDurationMs(posMs),
                        style: const TextStyle(
                          fontSize: 12,
                          color: WhiteholeColors.textSecondary,
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: durMs > 0 ? posMs.clamp(0, durMs).toDouble() : 0,
                          max: durMs > 0 ? durMs.toDouble() : 1,
                          activeColor: WhiteholeColors.iceCyan,
                          inactiveColor: WhiteholeColors.border,
                          onChanged: (val) {
                            _vp.seekTo(Duration(milliseconds: val.round()));
                          },
                        ),
                      ),
                      Text(
                        formatDurationMs(durMs),
                        style: const TextStyle(
                          fontSize: 12,
                          color: WhiteholeColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: Icon(
                          _vp.value.isPlaying
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_filled_rounded,
                          size: 38,
                          color: WhiteholeColors.whiteGold,
                        ),
                        onPressed: () =>
                            _vp.value.isPlaying ? _vp.pause() : _vp.play(),
                      ),
                      PopupMenuButton<double>(
                        color: WhiteholeColors.surfaceElevated,
                        onSelected: (s) {
                          setState(() => _speed = s);
                          _vp.setPlaybackSpeed(s);
                        },
                        itemBuilder: (_) => [0.5, 1.0, 1.25, 1.5, 2.0]
                            .map((s) => PopupMenuItem(value: s, child: Text('${s}x')))
                            .toList(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: WhiteholeColors.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: WhiteholeColors.border),
                          ),
                          child: Text(
                            '${_speed}x',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          if (widget.onSplitRequested != null)
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onSplitRequested!();
                              },
                              icon: const Icon(Icons.content_cut_rounded, size: 16),
                              label: const Text('Split'),
                            ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: WhiteholeColors.iceCyan,
                              foregroundColor: WhiteholeColors.abyss,
                            ),
                            onPressed: () async {
                              final res = await widget.controller.saveToGallery(widget.item);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(res.message),
                                  action: res.needsSettings
                                      ? SnackBarAction(
                                          label: 'Settings',
                                          textColor: WhiteholeColors.iceCyan,
                                          onPressed: widget.controller.openAppSettings,
                                        )
                                      : null,
                                ),
                              );
                            },
                            icon: const Icon(Icons.save_alt_rounded, size: 16),
                            label: const Text('Save'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
