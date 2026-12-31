import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models/video_item.dart';
import '../services/app_controller.dart';
import '../theme/whitehole_theme.dart';
import 'player_screen.dart';

enum VaultFilter { all, downloads, splits }

class VaultScreen extends StatefulWidget {
  final AppController controller;
  final void Function(VideoItem item) onSplitItem;

  const VaultScreen({
    super.key,
    required this.controller,
    required this.onSplitItem,
  });

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  VaultFilter _filter = VaultFilter.all;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final items = widget.controller.vault.where((item) {
      if (_filter == VaultFilter.downloads && item.isSplitPart) return false;
      if (_filter == VaultFilter.splits && !item.isSplitPart) return false;
      if (_query.isNotEmpty &&
          !item.title.toLowerCase().contains(_query.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'VAULT',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 3.2,
                  ),
                ),
                Text(
                  '${widget.controller.vault.length} items',
                  style: const TextStyle(
                    fontSize: 12,
                    color: WhiteholeColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: const InputDecoration(
                hintText: 'Search downloaded or split videos...',
                prefixIcon: Icon(Icons.search_rounded, color: WhiteholeColors.textMuted),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                _FilterPill(
                  label: 'All',
                  selected: _filter == VaultFilter.all,
                  onTap: () => setState(() => _filter = VaultFilter.all),
                ),
                const SizedBox(width: 8),
                _FilterPill(
                  label: 'Downloads',
                  selected: _filter == VaultFilter.downloads,
                  onTap: () => setState(() => _filter = VaultFilter.downloads),
                ),
                const SizedBox(width: 8),
                _FilterPill(
                  label: 'Split Clips',
                  selected: _filter == VaultFilter.splits,
                  onTap: () => setState(() => _filter = VaultFilter.splits),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.blur_circular_rounded,
                          size: 56,
                          color: WhiteholeColors.textMuted.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Your Vault is empty',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: WhiteholeColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Pull a video from the Orb or split one in Split Lab.',
                          style: TextStyle(
                            fontSize: 12,
                            color: WhiteholeColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final item = items[idx];
                      return _VaultCard(
                        item: item,
                        onPlay: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PlayerScreen(
                              item: item,
                              controller: widget.controller,
                              onSplitRequested: () => widget.onSplitItem(item),
                            ),
                          ),
                        ),
                        onSplit: () => widget.onSplitItem(item),
                        onSaveGallery: () async {
                          final res = await widget.controller.saveToGallery(item);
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
                        onShare: () => SharePlus.instance.share(
                          ShareParams(files: [XFile(item.filePath)]),
                        ),
                        onDelete: () => widget.controller.deleteVideo(item),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? WhiteholeColors.iceCyan : WhiteholeColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? WhiteholeColors.iceCyan : WhiteholeColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? WhiteholeColors.abyss : WhiteholeColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _VaultCard extends StatelessWidget {
  final VideoItem item;
  final VoidCallback onPlay;
  final VoidCallback onSplit;
  final VoidCallback onSaveGallery;
  final VoidCallback onShare;
  final VoidCallback onDelete;

  const _VaultCard({
    required this.item,
    required this.onPlay,
    required this.onSplit,
    required this.onSaveGallery,
    required this.onShare,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onPlay,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: WhiteholeColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: WhiteholeColors.border),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: item.thumbnailPath != null &&
                              File(item.thumbnailPath!).existsSync()
                          ? Image.file(
                              File(item.thumbnailPath!),
                              width: 94,
                              height: 64,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              width: 94,
                              height: 64,
                              color: WhiteholeColors.obsidian,
                              child: const Icon(
                                Icons.play_circle_outline_rounded,
                                color: WhiteholeColors.iceCyan,
                                size: 28,
                              ),
                            ),
                    ),
                    if (item.durationMs > 0)
                      Positioned(
                        right: 5,
                        bottom: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            formatDurationMs(item.durationMs),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: WhiteholeColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _Badge(
                            text: item.resolutionBadge,
                            color: WhiteholeColors.iceCyan,
                          ),
                          _Badge(
                            text: formatBytes(item.sizeBytes),
                            color: WhiteholeColors.textSecondary,
                          ),
                          if (item.isSplitPart)
                            const _Badge(
                              text: 'CLIP',
                              color: WhiteholeColors.whiteGold,
                            ),
                          if (item.savedToGallery)
                            const _Badge(
                              text: 'SAVED',
                              color: WhiteholeColors.emerald,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: WhiteholeColors.border),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _MiniBtn(icon: Icons.play_arrow_rounded, label: 'Play', onTap: onPlay),
                _MiniBtn(
                  icon: Icons.content_cut_rounded,
                  label: 'Split',
                  color: WhiteholeColors.whiteGold,
                  onTap: onSplit,
                ),
                _MiniBtn(
                  icon: Icons.save_alt_rounded,
                  label: 'Gallery',
                  color: WhiteholeColors.iceCyan,
                  onTap: onSaveGallery,
                ),
                _MiniBtn(icon: Icons.ios_share_rounded, label: 'Share', onTap: onShare),
                _MiniBtn(
                  icon: Icons.delete_outline_rounded,
                  label: 'Delete',
                  color: WhiteholeColors.crimson,
                  onTap: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;

  const _Badge({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

class _MiniBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _MiniBtn({
    required this.icon,
    required this.label,
    this.color = WhiteholeColors.textSecondary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
