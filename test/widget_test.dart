import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dev_splitter/main.dart';
import 'package:dev_splitter/models/devasya_apps.dart';
import 'package:dev_splitter/services/app_controller.dart';
import 'package:dev_splitter/services/media_engine_service.dart';
import 'package:dev_splitter/services/storage_service.dart';
import 'package:dev_splitter/services/video_extractor_service.dart';
import 'package:dev_splitter/theme/whitehole_theme.dart';
import 'package:dev_splitter/widgets/support_dialog.dart';

void main() {
  test('formatBytes and formatDurationMs format cleanly', () {
    expect(formatBytes(0), '0 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
    expect(formatDurationMs(65000), '01:05');
    expect(formatDurationMs(3661000), '01:01:01');
  });

  test('DevasyaCatalog exposes apps with valid smart URLs', () {
    expect(DevasyaCatalog.apps.length, greaterThanOrEqualTo(10));
    for (final app in DevasyaCatalog.apps) {
      final url = app.resolveSmartUrl();
      expect(url.startsWith('https://'), isTrue);
      expect(app.iconUrl.startsWith('https://'), isTrue);
    }
  });

  testWidgets('Dev Splitter app renders Hub shell', (WidgetTester tester) async {
    final tmpDir = Directory.systemTemp.createTempSync('dev_splitter_test_');
    final storage = _FakeStorageService(tmpDir)..initSync();
    final controller = AppController(
      storage: storage,
      mediaEngine: MediaEngineService(),
      extractor: VideoExtractorService(),
    );

    await tester.pumpWidget(WhiteholeApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('DEV SPLITTER'), findsOneWidget);
    expect(find.text('CAPTURE'), findsOneWidget);
    expect(find.text('Vault'), findsOneWidget);
    expect(find.text('Split Lab'), findsOneWidget);
    expect(find.text('Version 1.0.1'), findsOneWidget);
    expect(find.text('Check if latest release available'), findsOneWidget);
    tmpDir.deleteSync(recursive: true);
  });

  testWidgets('showDonatePromptDialog shows download reminder and UPI info', (
    WidgetTester tester,
  ) async {
    final tmpDir = Directory.systemTemp.createTempSync('donate_dialog_test_');
    final storage = _FakeStorageService(tmpDir)..initSync();
    final controller = AppController(
      storage: storage,
      mediaEngine: MediaEngineService(),
      extractor: VideoExtractorService(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => showDonatePromptDialog(
                ctx,
                controller,
                downloadedTitle: 'Sample Clip',
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('DOWNLOAD COMPLETE'), findsOneWidget);
    expect(find.text('Enjoying Ad-Free Downloads?'), findsOneWidget);
    expect(find.text(SupportConstants.upiId), findsOneWidget);
    expect(find.text('Donate Now'), findsOneWidget);
    expect(find.text('Maybe Later'), findsOneWidget);

    await tester.tap(find.text('Maybe Later'));
    await tester.pumpAndSettle();
    tmpDir.deleteSync(recursive: true);
  });
}

class _FakeStorageService extends StorageService {
  final Directory _dir;
  _FakeStorageService(this._dir);

  void initSync() {
    downloadsDir = Directory('${_dir.path}/dl')..createSync(recursive: true);
    splitsDir = Directory('${_dir.path}/sp')..createSync(recursive: true);
    thumbsDir = Directory('${_dir.path}/th')..createSync(recursive: true);
  }
}
