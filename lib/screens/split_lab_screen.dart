import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/video_item.dart';
import '../services/app_controller.dart';
import '../theme/whitehole_theme.dart';

enum _SplitMode { autoParts, customTrim }

class SplitLabScreen extends StatefulWidget {
  final AppController controller;
  final VideoItem? preselectedVideo;
  final VoidCallback onOpenVault;

  const SplitLabScreen({
    super.key,
    required this.controller,
    this.preselectedVideo,
    required this.onOpenVault,
  });

  @override
  State<SplitLabScreen> createState() => _SplitLabScreenState();
}

class _SplitLabScreenState extends State<SplitLabScreen> {
  final ImagePicker _imagePicker = ImagePicker();

  VideoItem? _selected;
  _SplitMode _mode = _SplitMode.autoParts;
  int _segmentSeconds = 30;
  RangeValues _trimRange = const RangeValues(0, 1000);
  List<VideoItem> _lastCreated = [];

  @override
  void initState() {
    super.initState();
    _segmentSeconds = widget.controller.settings.defaultSplitSeconds;
    if (widget.preselectedVideo != null) {
      _setVideo(widget.preselectedVideo!);
    }
  }

  @override
  void didUpdateWidget(covariant SplitLabScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.preselectedVideo != null &&
        widget.preselectedVideo?.id != oldWidget.preselectedVideo?.id) {
      _setVideo(widget.preselectedVideo!);
    }
  }

  void _setVideo(VideoItem item) {
    setState(() {
      _selected = item;
      _lastCreated = [];
      final maxMs = item.durationMs > 1000 ? item.durationMs.toDouble() : 1000.0;
      _trimRange = RangeValues(0, maxMs);
    });
  }

  Future<void> _pickFromPhotos() async {
    if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
      await _pickFromFiles();
      return;
    }
    final xfile = await _imagePicker.pickVideo(source: ImageSource.gallery);
    if (xfile == null) return;
    final imported = await widget.controller.importLocalVideo(
      xfile.path,
      customTitle: xfile.name.split('.').first,
    );
    _setVideo(imported);
  }

  Future<void> _pickFromFiles() async {
    final files = await FilePicker.pickFiles(type: FileType.video);
    if (files.isEmpty || files.first.path == null) return;
    final imported = await widget.controller.importLocalVideo(
      files.first.path!,
      customTitle: files.first.name.split('.').first,
    );
    _setVideo(imported);
  }

  Future<void> _pickFromVault() async {
    final vault = widget.controller.vault;
    if (vault.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vault is empty — download or pick a video first.')),
      );
      return;
    }
    final picked = await showModalBottomSheet<VideoItem>(
      context: context,
      backgroundColor: WhiteholeColors.obsidian,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'SELECT FROM VAULT',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.8,
                  color: WhiteholeColors.iceCyan,
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: vault.length,
                itemBuilder: (_, i) {
                  final v = vault[i];
                  return ListTile(
                    leading: const Icon(Icons.movie_rounded, color: WhiteholeColors.whiteGold),
                    title: Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${formatDurationMs(v.durationMs)} · ${formatBytes(v.sizeBytes)}',
                    ),
                    onTap: () => Navigator.of(ctx).pop(v),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (picked != null) _setVideo(picked);
  }

  Future<void> _runSplitOrTrim() async {
    final source = _selected;
    if (source == null || widget.controller.isSplitting) return;

    try {
      if (_mode == _SplitMode.autoParts) {
        final created = await widget.controller.splitVideoIntoParts(
          source: source,
          segmentSeconds: _segmentSeconds,
        );
        if (!mounted) return;
        setState(() => _lastCreated = created);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Created ${created.length} lossless clip(s) in Vault!'),
            action: SnackBarAction(
              label: 'Vault',
              textColor: WhiteholeColors.iceCyan,
              onPressed: widget.onOpenVault,
            ),
          ),
        );
      } else {
        final trimmed = await widget.controller.trimVideoRange(
          source: source,
          startMs: _trimRange.start.round(),
          endMs: _trimRange.end.round(),
        );
        if (!mounted) return;
        setState(() => _lastCreated = [trimmed]);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved trimmed clip "${trimmed.title}"!'),
            action: SnackBarAction(
              label: 'Vault',
              textColor: WhiteholeColors.iceCyan,
              onPressed: widget.onOpenVault,
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Split failed: $e'),
          backgroundColor: WhiteholeColors.crimson,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.controller.isSplitting;
    final durMs = _selected?.durationMs ?? 0;
    final estimatedParts = durMs > 0 ? (durMs / (_segmentSeconds * 1000)).ceil() : 0;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'SPLIT LAB',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: 3.2,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              '100% on-device lossless video splitting & trimming',
              style: TextStyle(fontSize: 12, color: WhiteholeColors.textSecondary),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (Platform.isIOS || Platform.isAndroid) ...[
                  Expanded(
                    child: _SourceBtn(
                      icon: Icons.photo_library_rounded,
                      label: 'Photos',
                      onTap: _pickFromPhotos,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: _SourceBtn(
                    icon: Icons.folder_open_rounded,
                    label: (Platform.isIOS || Platform.isAndroid) ? 'Files' : 'Choose Video',
                    onTap: _pickFromFiles,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SourceBtn(
                    icon: Icons.video_library_rounded,
                    label: 'Vault',
                    onTap: _pickFromVault,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (_selected == null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
                decoration: BoxDecoration(
                  color: WhiteholeColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: WhiteholeColors.border),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.content_cut_rounded,
                        size: 42, color: WhiteholeColors.whiteGold),
                    SizedBox(height: 12),
                    Text(
                      'Choose a video from Photos, Files, or Vault',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: WhiteholeColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              _SelectedPreviewCard(item: _selected!),
              const SizedBox(height: 18),
              SegmentedButton<_SplitMode>(
                segments: const [
                  ButtonSegment(
                    value: _SplitMode.autoParts,
                    label: Text('Auto Split'),
                    icon: Icon(Icons.view_column_rounded, size: 17),
                  ),
                  ButtonSegment(
                    value: _SplitMode.customTrim,
                    label: Text('Exact Trim'),
                    icon: Icon(Icons.tune_rounded, size: 17),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (set) => setState(() => _mode = set.first),
              ),
              const SizedBox(height: 18),
              if (_mode == _SplitMode.autoParts) ...[
                const Text(
                  'SOCIAL PRESETS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                    color: WhiteholeColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _PresetChip(
                      label: '15s · IG Story',
                      selected: _segmentSeconds == 15,
                      onTap: () => setState(() => _segmentSeconds = 15),
                    ),
                    _PresetChip(
                      label: '30s · WhatsApp',
                      selected: _segmentSeconds == 30,
                      onTap: () => setState(() => _segmentSeconds = 30),
                    ),
                    _PresetChip(
                      label: '60s · Reels / Shorts',
                      selected: _segmentSeconds == 60,
                      onTap: () => setState(() => _segmentSeconds = 60),
                    ),
                    _PresetChip(
                      label: '90s · IG Reels',
                      selected: _segmentSeconds == 90,
                      onTap: () => setState(() => _segmentSeconds = 90),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: WhiteholeColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: WhiteholeColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Segment Length: ${_segmentSeconds}s',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            estimatedParts > 0
                                ? '≈ $estimatedParts part${estimatedParts == 1 ? '' : 's'}'
                                : '',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: WhiteholeColors.iceCyan,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _segmentSeconds.toDouble(),
                        min: 5,
                        max: 180,
                        divisions: 35,
                        activeColor: WhiteholeColors.iceCyan,
                        onChanged: (v) => setState(() => _segmentSeconds = v.round()),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: WhiteholeColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: WhiteholeColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Start: ${formatDurationMs(_trimRange.start.round())}',
                            style: const TextStyle(color: WhiteholeColors.iceCyan),
                          ),
                          Text(
                            'Clip: ${formatDurationMs((_trimRange.end - _trimRange.start).round())}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'End: ${formatDurationMs(_trimRange.end.round())}',
                            style: const TextStyle(color: WhiteholeColors.whiteGold),
                          ),
                        ],
                      ),
                      RangeSlider(
                        values: _trimRange,
                        min: 0,
                        max: durMs > 1000 ? durMs.toDouble() : 1000.0,
                        activeColor: WhiteholeColors.whiteGold,
                        onChanged: (r) {
                          if (r.end - r.start >= 500) {
                            setState(() => _trimRange = r);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: WhiteholeColors.whiteGold,
                    foregroundColor: WhiteholeColors.abyss,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: busy ? null : _runSplitOrTrim,
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: WhiteholeColors.abyss,
                          ),
                        )
                      : const Icon(Icons.auto_fix_high_rounded),
                  label: Text(
                    busy
                        ? 'PROCESSING ON DEVICE...'
                        : (_mode == _SplitMode.autoParts
                            ? 'SPLIT INTO PARTS'
                            : 'EXPORT TRIMMED CLIP'),
                    style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.0),
                  ),
                ),
              ),
              if (_lastCreated.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'CREATED CLIPS (${_lastCreated.length})',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                    color: WhiteholeColors.emerald,
                  ),
                ),
                const SizedBox(height: 8),
                ..._lastCreated.map(
                  (c) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(Icons.check_circle_rounded,
                          color: WhiteholeColors.emerald),
                      title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${formatDurationMs(c.durationMs)} · ${formatBytes(c.sizeBytes)}'
                        '${c.savedToGallery ? ' · Saved to Gallery' : ''}',
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.save_alt_rounded,
                            color: WhiteholeColors.iceCyan),
                        onPressed: () async {
                          final res = await widget.controller.saveToGallery(c);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(res.message)),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SourceBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SourceBtn({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: WhiteholeColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: WhiteholeColors.border),
        ),
        child: Column(
          children: [
            Icon(icon, color: WhiteholeColors.iceCyan, size: 22),
            const SizedBox(height: 5),
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedPreviewCard extends StatelessWidget {
  final VideoItem item;

  const _SelectedPreviewCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: WhiteholeColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: WhiteholeColors.iceCyan.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: item.thumbnailPath != null && File(item.thumbnailPath!).existsSync()
                ? Image.file(
                    File(item.thumbnailPath!),
                    width: 84,
                    height: 58,
                    fit: BoxFit.cover,
                  )
                : Container(
                    width: 84,
                    height: 58,
                    color: WhiteholeColors.obsidian,
                    child: const Icon(Icons.movie_rounded, color: WhiteholeColors.iceCyan),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatDurationMs(item.durationMs)} · ${item.resolutionBadge} · ${formatBytes(item.sizeBytes)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: WhiteholeColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: WhiteholeColors.iceCyan.withValues(alpha: 0.22),
      side: BorderSide(
        color: selected ? WhiteholeColors.iceCyan : WhiteholeColors.border,
      ),
    );
  }
}
