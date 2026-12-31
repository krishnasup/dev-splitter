import 'package:flutter/material.dart';

import '../models/devasya_apps.dart';
import '../services/app_controller.dart';
import '../theme/whitehole_theme.dart';
import '../widgets/support_dialog.dart';

class SettingsScreen extends StatefulWidget {
  final AppController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _backendCtrl;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    _backendCtrl = TextEditingController(text: widget.controller.settings.backendUrl);
  }

  @override
  void dispose() {
    _backendCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndTestBackend() async {
    setState(() => _testing = true);
    final url = _backendCtrl.text.trim();
    await widget.controller.updateSettings(
      widget.controller.settings.copyWith(backendUrl: url),
    );
    final ok = await widget.controller.checkCompanionStatus();
    if (!mounted) return;
    setState(() => _testing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          url.isEmpty
              ? 'Companion Engine cleared. Using on-device extractor.'
              : (ok
                  ? 'Connected to Dev Splitter Companion Engine!'
                  : 'Could not reach Companion Engine at $url'),
        ),
      ),
    );
  }

  Future<void> _launchLink(String url) async {
    final ok = await widget.controller.openExternalUrl(url);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $url')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;
    final online = widget.controller.companionOnline;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        children: [
          const Text(
            'ENGINE',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 3.2,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: WhiteholeColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: WhiteholeColors.border),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    'assets/whitehole_icon_1024.png',
                    width: 54,
                    height: 54,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dev Splitter',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Zero Ads · Zero Trackers · On-Device Splitter',
                        style: TextStyle(
                          fontSize: 12,
                          color: WhiteholeColors.emerald,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SectionHeader('BEHAVIOR'),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Auto-Save to Photos / Gallery'),
                  subtitle: const Text('Automatically save downloads & split clips'),
                  value: s.autoSaveToGallery,
                  activeThumbColor: WhiteholeColors.whiteGold,
                  onChanged: (v) => widget.controller
                      .updateSettings(s.copyWith(autoSaveToGallery: v)),
                ),
                const Divider(height: 1, color: WhiteholeColors.border),
                SwitchListTile(
                  title: const Text('Auto-Pick Highest Quality'),
                  subtitle: const Text('Skip prompt for single-stream direct links'),
                  value: s.preferHighestQuality,
                  activeThumbColor: WhiteholeColors.iceCyan,
                  onChanged: (v) => widget.controller
                      .updateSettings(s.copyWith(preferHighestQuality: v)),
                ),
                const Divider(height: 1, color: WhiteholeColors.border),
                SwitchListTile(
                  title: const Text('Haptic Feedback'),
                  subtitle: const Text('Tactile response on capture & split'),
                  value: s.hapticsEnabled,
                  activeThumbColor: WhiteholeColors.iceCyan,
                  onChanged: (v) => widget.controller
                      .updateSettings(s.copyWith(hapticsEnabled: v)),
                ),
                const Divider(height: 1, color: WhiteholeColors.border),
                ListTile(
                  title: const Text('Default Split Duration'),
                  trailing: DropdownButton<int>(
                    value: [15, 30, 60, 90].contains(s.defaultSplitSeconds)
                        ? s.defaultSplitSeconds
                        : 30,
                    dropdownColor: WhiteholeColors.surfaceElevated,
                    underline: const SizedBox.shrink(),
                    items: const [15, 30, 60, 90]
                        .map((sec) => DropdownMenuItem(value: sec, child: Text('${sec}s')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        widget.controller
                            .updateSettings(s.copyWith(defaultSplitSeconds: v));
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const _SectionHeader('COMPANION ENGINE (OPTIONAL YT-DLP SERVER)'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: WhiteholeColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: online
                    ? WhiteholeColors.emerald.withValues(alpha: 0.5)
                    : WhiteholeColors.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Direct MP4, HLS (.m3u8), X, Instagram, and Facebook links work on-device. '
                  'To unlock 1,000+ platforms (including YouTube & TikTok) in up to 4K, run backend/server.py on your Mac or LAN and enter its URL:',
                  style: TextStyle(fontSize: 12, color: WhiteholeColors.textSecondary),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _backendCtrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    hintText: 'http://192.168.1.10:8787',
                    prefixIcon: Icon(Icons.dns_rounded, color: WhiteholeColors.iceCyan),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: WhiteholeColors.iceCyan,
                          foregroundColor: WhiteholeColors.abyss,
                        ),
                        onPressed: _testing ? null : _saveAndTestBackend,
                        icon: _testing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.sync_rounded),
                        label: Text(_testing ? 'Testing...' : 'Save & Test'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      decoration: BoxDecoration(
                        color: WhiteholeColors.obsidian,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: WhiteholeColors.border),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.circle,
                            size: 9,
                            color: s.backendUrl.isEmpty
                                ? WhiteholeColors.textMuted
                                : (online
                                    ? WhiteholeColors.emerald
                                    : WhiteholeColors.crimson),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            s.backendUrl.isEmpty
                                ? 'LOCAL'
                                : (online ? 'ONLINE' : 'OFFLINE'),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const _SectionHeader('SUPPORT DEVASYA INNOVATIONS'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: WhiteholeColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: WhiteholeColors.whiteGold.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: WhiteholeColors.whiteGold.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.coffee_rounded,
                        color: WhiteholeColors.whiteGold,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Support Devasya Innovations',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            '100% ad-free for friends. Buy us a coffee via UPI if you love the app.',
                            style: TextStyle(
                              fontSize: 12,
                              color: WhiteholeColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: WhiteholeColors.obsidian,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: WhiteholeColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 16,
                        color: WhiteholeColors.iceCyan,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          SupportConstants.upiId,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: WhiteholeColors.textPrimary,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => copyUpiIdWithFeedback(context, widget.controller),
                        child: const Text(
                          'COPY',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: WhiteholeColors.iceCyan,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => showDonatePromptDialog(context, widget.controller),
                        icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                        label: const Text('Show UPI QR'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: WhiteholeColors.whiteGold,
                          foregroundColor: WhiteholeColors.abyss,
                        ),
                        onPressed: () => launchUpiOrShowDialog(context, widget.controller),
                        icon: const Icon(Icons.bolt_rounded, size: 18),
                        label: const Text(
                          'Tip via UPI',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const _SectionHeader('DEVELOPER'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: WhiteholeColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: WhiteholeColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        DevasyaCatalog.developerLogoUrl,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: WhiteholeColors.obsidian,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: WhiteholeColors.whiteGold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DevasyaCatalog.developerName,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            DevasyaCatalog.developerTagline,
                            style: TextStyle(
                              fontSize: 12,
                              color: WhiteholeColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _launchLink(DevasyaCatalog.websiteUrl),
                        icon: const Icon(Icons.language_rounded, size: 16),
                        label: const Text('Website'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _launchLink(DevasyaCatalog.portfolioUrl),
                        icon: const Icon(Icons.apps_rounded, size: 16),
                        label: const Text('All Apps'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Email Devasya Innovations',
                      onPressed: () => _launchLink(DevasyaCatalog.contactEmailUrl),
                      icon: const Icon(Icons.mail_outline_rounded, size: 18),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const _SectionHeader('APPS BY DEVASYA INNOVATIONS'),
          const SizedBox(height: 8),
          ...DevasyaCatalog.apps.map(
            (app) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _DevasyaAppCard(
                app: app,
                onOpenSmartLink: () => _launchLink(app.resolveSmartUrl()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DevasyaAppCard extends StatelessWidget {
  final DevasyaAppInfo app;
  final VoidCallback onOpenSmartLink;

  const _DevasyaAppCard({
    required this.app,
    required this.onOpenSmartLink,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onOpenSmartLink,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: WhiteholeColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: WhiteholeColors.border),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                app.iconUrl,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 48,
                  height: 48,
                  color: WhiteholeColors.obsidian,
                  child: const Icon(Icons.apps_rounded, color: WhiteholeColors.iceCyan),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    app.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: WhiteholeColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    app.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: WhiteholeColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 5,
                    children: app.platforms
                        .map(
                          (p) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: WhiteholeColors.obsidian,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: WhiteholeColors.border),
                            ),
                            child: Text(
                              p,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: WhiteholeColors.textSecondary,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: WhiteholeColors.iceCyan.withValues(alpha: 0.16),
                foregroundColor: WhiteholeColors.iceCyan,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: WhiteholeColors.iceCyan.withValues(alpha: 0.4),
                  ),
                ),
              ),
              onPressed: onOpenSmartLink,
              child: Text(
                app.smartActionLabel(),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;

  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.6,
        color: WhiteholeColors.textSecondary,
      ),
    );
  }
}
