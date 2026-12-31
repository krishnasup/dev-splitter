import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/devasya_apps.dart';
import '../models/video_item.dart';
import '../services/app_controller.dart';
import '../theme/whitehole_theme.dart';
import '../widgets/quality_sheet.dart';
import '../widgets/support_dialog.dart';
import '../widgets/whitehole_orb.dart';

class HubScreen extends StatefulWidget {
  final AppController controller;
  final VoidCallback onOpenVault;
  final VoidCallback onOpenSplitLab;
  final VoidCallback onOpenSettings;

  const HubScreen({
    super.key,
    required this.controller,
    required this.onOpenVault,
    required this.onOpenSplitLab,
    required this.onOpenSettings,
  });

  @override
  State<HubScreen> createState() => _HubScreenState();
}

class _HubScreenState extends State<HubScreen> {
  bool _resolving = false;
  String _appVersion = DevasyaCatalog.fallbackAppVersion;

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    final version = await widget.controller.getAppVersion();
    if (mounted && version != _appVersion) {
      setState(() => _appVersion = version);
    }
  }

  Future<void> _openLatestReleasePage() async {
    await widget.controller.triggerHaptic();
    final ok = await widget.controller.openExternalUrl(
      DevasyaCatalog.devSplitterUrl,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open ${DevasyaCatalog.devSplitterUrl}'),
        ),
      );
    }
  }

  Future<void> _onOrbTapped() async {
    if (_resolving) return;
    await widget.controller.triggerHaptic();

    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final clipText = clip?.text?.trim() ?? '';
    final uri = Uri.tryParse(clipText);
    if (uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https')) {
      await _processUrl(clipText);
      return;
    }

    if (!mounted) return;
    final entered = await _showUrlInputSheet(initialText: clipText);
    if (entered != null && entered.isNotEmpty) {
      await _processUrl(entered);
    }
  }

  Future<void> _onManualPastePressed() async {
    await widget.controller.triggerHaptic();
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final entered = await _showUrlInputSheet(initialText: clip?.text?.trim() ?? '');
    if (entered != null && entered.isNotEmpty) {
      await _processUrl(entered);
    }
  }

  Future<void> _processUrl(String url) async {
    setState(() => _resolving = true);
    try {
      final resolved = await widget.controller.resolveUrl(url);
      if (!mounted) return;

      MediaFormatOption? chosen;
      if (resolved.formats.length == 1) {
        chosen = resolved.formats.first;
      } else if (widget.controller.settings.preferHighestQuality &&
          resolved.formats.isNotEmpty &&
          resolved.formats.every((f) => f.isAudioOnly == false) &&
          resolved.formats.first.viaCompanion == false) {
        chosen = resolved.formats.first;
      } else {
        chosen = await showModalBottomSheet<MediaFormatOption>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => QualityPickerSheet(media: resolved),
        );
      }

      if (chosen == null || !mounted) return;
      final item = await widget.controller.startDownload(
        resolved: resolved,
        format: chosen,
      );
      if (!mounted) return;
      setState(() => _resolving = false);
      if (item != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              item.savedToGallery
                  ? 'Captured & saved "${item.title}" to Gallery'
                  : 'Captured "${item.title}" into Vault',
            ),
            action: SnackBarAction(
              label: 'Vault',
              textColor: WhiteholeColors.iceCyan,
              onPressed: widget.onOpenVault,
            ),
          ),
        );
        await showDonatePromptDialog(
          context,
          widget.controller,
          downloadedTitle: item.title,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: WhiteholeColors.crimson.withValues(alpha: 0.9),
        ),
      );
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  Future<String?> _showUrlInputSheet({String initialText = ''}) async {
    final ctrl = TextEditingController(text: initialText);
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SafeArea(
            child: Container(
              decoration: const BoxDecoration(
                color: WhiteholeColors.obsidian,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                border: Border(top: BorderSide(color: WhiteholeColors.border)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: WhiteholeColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'DROP VIDEO LINK',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.8,
                      color: WhiteholeColors.iceCyan,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: ctrl,
                    autofocus: true,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      hintText: 'https://... (MP4, HLS, or Social Link)',
                      suffixIcon: IconButton(
                        tooltip: 'Paste from clipboard',
                        icon: const Icon(Icons.content_paste_rounded,
                            color: WhiteholeColors.whiteGold),
                        onPressed: () async {
                          final data = await Clipboard.getData(Clipboard.kTextPlain);
                          if (data?.text != null) {
                            ctrl.text = data!.text!.trim();
                          }
                        },
                      ),
                    ),
                    onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: WhiteholeColors.iceCyan,
                        foregroundColor: WhiteholeColors.abyss,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
                      icon: const Icon(Icons.bolt_rounded),
                      label: const Text(
                        'EXTRACT & DOWNLOAD',
                        style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1.0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.controller.settings;
    final tasks = widget.controller.activeTasks;
    final hasCompanion = settings.backendUrl.isNotEmpty;

    return SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'DEV SPLITTER',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 3.6,
                          color: WhiteholeColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: widget.onOpenSettings,
                        child: Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: hasCompanion
                                    ? (widget.controller.companionOnline
                                        ? WhiteholeColors.emerald
                                        : WhiteholeColors.crimson)
                                    : WhiteholeColors.iceCyan,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              hasCompanion
                                  ? (widget.controller.companionOnline
                                      ? 'COMPANION ENGINE READY'
                                      : 'COMPANION OFFLINE')
                                  : 'ON-DEVICE ENGINE · AD-FREE',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.1,
                                color: WhiteholeColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _AutoSavePill(
                    enabled: settings.autoSaveToGallery,
                    onToggle: () async {
                      await widget.controller.triggerHaptic();
                      await widget.controller.updateSettings(
                        settings.copyWith(
                          autoSaveToGallery: !settings.autoSaveToGallery,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  WhiteholeOrb(
                    isBusy: _resolving,
                    onTap: _onOrbTapped,
                    subtitle: _resolving ? 'RESOLVING STREAM' : 'TAP CLIPBOARD',
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Tap the orb to pull your copied link',
                    style: TextStyle(
                      fontSize: 13,
                      color: WhiteholeColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        _ActionChip(
                          icon: Icons.link_rounded,
                          label: 'Paste URL',
                          color: WhiteholeColors.iceCyan,
                          onTap: _onManualPastePressed,
                        ),
                        _ActionChip(
                          icon: Icons.content_cut_rounded,
                          label: 'Split Video',
                          color: WhiteholeColors.whiteGold,
                          onTap: widget.onOpenSplitLab,
                        ),
                        _ActionChip(
                          icon: Icons.video_library_rounded,
                          label: 'Vault (${widget.controller.vault.length})',
                          color: WhiteholeColors.nebulaViolet,
                          onTap: widget.onOpenVault,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (tasks.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ACTIVE TRANSFERS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.6,
                        color: WhiteholeColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...tasks.map(
                      (task) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _DownloadTaskCard(
                          task: task,
                          onCancel: () => widget.controller.cancelDownload(task.id),
                          onDismiss: () => widget.controller.dismissTask(task.id),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Version $_appVersion',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                        color: WhiteholeColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: _openLatestReleasePage,
                      borderRadius: BorderRadius.circular(10),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Check if latest release available',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: WhiteholeColors.iceCyan,
                                decoration: TextDecoration.underline,
                                decorationColor: WhiteholeColors.iceCyan,
                              ),
                            ),
                            SizedBox(width: 5),
                            Icon(
                              Icons.open_in_new_rounded,
                              size: 14,
                              color: WhiteholeColors.iceCyan,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AutoSavePill extends StatelessWidget {
  final bool enabled;
  final VoidCallback onToggle;

  const _AutoSavePill({required this.enabled, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onToggle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: WhiteholeColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: WhiteholeColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _pillPart('ON', enabled),
                _pillPart('OFF', !enabled),
              ],
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Auto save',
            style: TextStyle(fontSize: 10, color: WhiteholeColors.whiteGold),
          ),
        ],
      ),
    );
  }

  Widget _pillPart(String text, bool active) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: active ? WhiteholeColors.whiteGold : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: active ? WhiteholeColors.abyss : WhiteholeColors.textMuted,
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: WhiteholeColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: WhiteholeColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DownloadTaskCard extends StatelessWidget {
  final DownloadTask task;
  final VoidCallback onCancel;
  final VoidCallback onDismiss;

  const _DownloadTaskCard({
    required this.task,
    required this.onCancel,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final isDone = task.stage == DownloadStage.completed;
    final isFailed =
        task.stage == DownloadStage.failed || task.stage == DownloadStage.cancelled;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: WhiteholeColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isFailed
              ? WhiteholeColors.crimson.withValues(alpha: 0.5)
              : isDone
                  ? WhiteholeColors.emerald.withValues(alpha: 0.5)
                  : WhiteholeColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              if (isFailed || isDone)
                GestureDetector(
                  onTap: onDismiss,
                  child: const Icon(Icons.close_rounded,
                      size: 18, color: WhiteholeColors.textSecondary),
                )
              else
                GestureDetector(
                  onTap: onCancel,
                  child: const Icon(Icons.cancel_rounded,
                      size: 18, color: WhiteholeColors.crimson),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (!isFailed)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: task.progress > 0 ? task.progress : null,
                minHeight: 5,
                backgroundColor: WhiteholeColors.obsidian,
                color: isDone ? WhiteholeColors.emerald : WhiteholeColors.iceCyan,
              ),
            ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  isFailed
                      ? (task.errorMessage ?? 'Cancelled')
                      : isDone
                          ? 'Completed · ${formatBytes(task.receivedBytes)}'
                          : '${formatBytes(task.receivedBytes)}'
                              '${task.totalBytes > 0 ? ' / ${formatBytes(task.totalBytes)}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: isFailed
                        ? WhiteholeColors.crimson
                        : WhiteholeColors.textSecondary,
                  ),
                ),
              ),
              if (!isFailed && !isDone && task.speedBytesPerSec > 0)
                Text(
                  '${formatBytes(task.speedBytesPerSec.round())}/s',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: WhiteholeColors.iceCyan,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
