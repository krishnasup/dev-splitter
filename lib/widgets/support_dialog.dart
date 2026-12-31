import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_controller.dart';
import '../theme/whitehole_theme.dart';

class SupportConstants {
  SupportConstants._();

  static const String upiId = 'krishna.dsvv-3@okicici';

  static String buildUpiUri({int? amountInr}) {
    final base =
        'upi://pay?pa=$upiId&pn=Krishna%20Upadhyay&tn=Support%20Devasya%20Innovations&cu=INR';
    if (amountInr != null && amountInr > 0) {
      return '$base&am=$amountInr';
    }
    return base;
  }
}

Future<void> copyUpiIdWithFeedback(
  BuildContext context,
  AppController controller,
) async {
  await controller.triggerHaptic();
  await Clipboard.setData(const ClipboardData(text: SupportConstants.upiId));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Copied UPI ID: ${SupportConstants.upiId}')),
  );
}

Future<void> launchUpiOrShowDialog(
  BuildContext context,
  AppController controller, {
  int? amountInr,
  String? downloadedTitle,
}) async {
  await controller.triggerHaptic();
  final opened = await controller.openExternalUrl(
    SupportConstants.buildUpiUri(amountInr: amountInr),
  );
  if (!opened && context.mounted) {
    await showDonatePromptDialog(
      context,
      controller,
      downloadedTitle: downloadedTitle,
    );
  }
}

Future<void> showDonatePromptDialog(
  BuildContext context,
  AppController controller, {
  String? downloadedTitle,
}) async {
  final isDownloadReminder =
      downloadedTitle != null && downloadedTitle.isNotEmpty;

  await showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: WhiteholeColors.obsidian,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: WhiteholeColors.whiteGold.withValues(alpha: 0.4),
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: (isDownloadReminder
                        ? WhiteholeColors.emerald
                        : WhiteholeColors.whiteGold)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                isDownloadReminder
                    ? 'DOWNLOAD COMPLETE'
                    : 'SUPPORT DEVASYA INNOVATIONS',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.3,
                  color: isDownloadReminder
                      ? WhiteholeColors.emerald
                      : WhiteholeColors.whiteGold,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Enjoying Ad-Free Downloads?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: WhiteholeColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isDownloadReminder
                  ? '"$downloadedTitle" is ready! Dev Splitter has zero ads — buy Devasya Innovations a coffee via UPI to support it.'
                  : 'Dev Splitter has zero ads and zero trackers. Buy Devasya Innovations a coffee via UPI if you love the app.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: WhiteholeColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/upi_qr.png',
                width: 210,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: WhiteholeColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: WhiteholeColors.border),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: SelectableText(
                      SupportConstants.upiId,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: WhiteholeColors.iceCyan,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => copyUpiIdWithFeedback(ctx, controller),
                    child: const Text(
                      'COPY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: WhiteholeColors.whiteGold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [51, 101, 251]
                  .map(
                    (amt) => ActionChip(
                      label: Text('₹$amt'),
                      backgroundColor: WhiteholeColors.surface,
                      side: const BorderSide(color: WhiteholeColors.border),
                      labelStyle: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: WhiteholeColors.whiteGold,
                      ),
                      onPressed: () async {
                        await controller.triggerHaptic();
                        final ok = await controller.openExternalUrl(
                          SupportConstants.buildUpiUri(amountInr: amt),
                        );
                        if (!ok && ctx.mounted) {
                          await copyUpiIdWithFeedback(ctx, controller);
                        }
                      },
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Maybe Later'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: WhiteholeColors.whiteGold,
                      foregroundColor: WhiteholeColors.abyss,
                    ),
                    onPressed: () async {
                      await controller.triggerHaptic();
                      final ok = await controller.openExternalUrl(
                        SupportConstants.buildUpiUri(),
                      );
                      if (!ok && ctx.mounted) {
                        await copyUpiIdWithFeedback(ctx, controller);
                      } else if (ctx.mounted) {
                        Navigator.of(ctx).pop();
                      }
                    },
                    icon: const Icon(Icons.coffee_rounded, size: 16),
                    label: const Text(
                      'Donate Now',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
