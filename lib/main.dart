import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/video_item.dart';
import 'screens/hub_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/split_lab_screen.dart';
import 'screens/vault_screen.dart';
import 'services/app_controller.dart';
import 'services/media_engine_service.dart';
import 'services/storage_service.dart';
import 'services/video_extractor_service.dart';
import 'theme/whitehole_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarBrightness: Brightness.dark,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: WhiteholeColors.obsidian,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final controller = AppController(
    storage: StorageService(),
    mediaEngine: MediaEngineService(),
    extractor: VideoExtractorService(),
  );
  await controller.init();

  runApp(WhiteholeApp(controller: controller));
}

class WhiteholeApp extends StatelessWidget {
  final AppController controller;

  const WhiteholeApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Dev Splitter',
          debugShowCheckedModeBanner: false,
          theme: WhiteholeTheme.build(),
          home: _MainShell(controller: controller),
        );
      },
    );
  }
}

class _MainShell extends StatefulWidget {
  final AppController controller;

  const _MainShell({required this.controller});

  @override
  State<_MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<_MainShell> {
  int _tab = 0;
  VideoItem? _splitTarget;

  void _openSplitFor(VideoItem item) {
    setState(() {
      _splitTarget = item;
      _tab = 2;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HubScreen(
        controller: widget.controller,
        onOpenVault: () => setState(() => _tab = 1),
        onOpenSplitLab: () => setState(() => _tab = 2),
        onOpenSettings: () => setState(() => _tab = 3),
      ),
      VaultScreen(
        controller: widget.controller,
        onSplitItem: _openSplitFor,
      ),
      SplitLabScreen(
        controller: widget.controller,
        preselectedVideo: _splitTarget,
        onOpenVault: () => setState(() => _tab = 1),
      ),
      SettingsScreen(controller: widget.controller),
    ];

    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: WhiteholeColors.obsidian,
          border: Border(top: BorderSide(color: WhiteholeColors.border)),
        ),
        child: NavigationBar(
          backgroundColor: WhiteholeColors.obsidian,
          indicatorColor: WhiteholeColors.iceCyan.withValues(alpha: 0.16),
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.blur_on_rounded),
              selectedIcon: Icon(Icons.blur_on_rounded, color: WhiteholeColors.iceCyan),
              label: 'Hub',
            ),
            NavigationDestination(
              icon: Icon(Icons.video_library_outlined),
              selectedIcon: Icon(Icons.video_library_rounded, color: WhiteholeColors.iceCyan),
              label: 'Vault',
            ),
            NavigationDestination(
              icon: Icon(Icons.content_cut_rounded),
              selectedIcon: Icon(Icons.content_cut_rounded, color: WhiteholeColors.whiteGold),
              label: 'Split Lab',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_rounded),
              selectedIcon: Icon(Icons.tune_rounded, color: WhiteholeColors.iceCyan),
              label: 'Engine',
            ),
          ],
        ),
      ),
    );
  }
}
