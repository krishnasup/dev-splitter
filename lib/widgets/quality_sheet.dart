import 'package:flutter/material.dart';

import '../models/video_item.dart';
import '../theme/whitehole_theme.dart';

class QualityPickerSheet extends StatelessWidget {
  final ResolvedMedia media;

  const QualityPickerSheet({super.key, required this.media});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        decoration: const BoxDecoration(
          color: WhiteholeColors.obsidian,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(top: BorderSide(color: WhiteholeColors.border)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (media.thumbnailUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      media.thumbnailUrl!,
                      width: 82,
                      height: 58,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _placeholderThumb(),
                    ),
                  )
                else
                  _placeholderThumb(),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        media.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: WhiteholeColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          _Tag(label: media.extractorSource, color: WhiteholeColors.iceCyan),
                          if (media.durationSeconds != null && media.durationSeconds! > 0)
                            _Tag(
                              label: formatDurationMs(media.durationSeconds! * 1000),
                              color: WhiteholeColors.whiteGold,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'SELECT STREAM QUALITY',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6,
                color: WhiteholeColors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: media.formats.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final fmt = media.formats[index];
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.of(context).pop(fmt),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: WhiteholeColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: index == 0
                              ? WhiteholeColors.iceCyan.withValues(alpha: 0.5)
                              : WhiteholeColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            fmt.isAudioOnly
                                ? Icons.audiotrack_rounded
                                : Icons.hd_rounded,
                            color: fmt.isAudioOnly
                                ? WhiteholeColors.nebulaViolet
                                : WhiteholeColors.iceCyan,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  fmt.label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: WhiteholeColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  fmt.filesizeBytes != null && fmt.filesizeBytes! > 0
                                      ? '${fmt.ext.toUpperCase()} · ${formatBytes(fmt.filesizeBytes!)}'
                                      : fmt.ext.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: WhiteholeColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.download_rounded,
                            color: WhiteholeColors.whiteGold,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholderThumb() {
    return Container(
      width: 82,
      height: 58,
      decoration: BoxDecoration(
        color: WhiteholeColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WhiteholeColors.border),
      ),
      child: const Icon(Icons.movie_rounded, color: WhiteholeColors.iceCyan),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;

  const _Tag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}
