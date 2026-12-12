import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getbible/domain/models/bible.dart';
import 'package:getbible/presentation/widgets/reader_translation_picker.dart';

void main() {
  testWidgets('the picker retains selectable licensing, history and source', (
    tester,
  ) async {
    const translation = Translation(
      translation: 'Test Bible',
      abbreviation: 'tst',
      lang: 'en',
      language: 'English',
      direction: 'LTR',
      sha: 'test',
      distributionVersion: '2.1',
      distributionVersionDate: '2026-05-21',
      distributionLicense: 'Sample license and copyright',
      distributionSourceType: 'OSIS',
      distributionVersification: 'KJV',
      distributionLcsh: 'Bible.English',
      distributionHistory: {'2.1': 'Revised spelling'},
      url: 'https://example.org/translation',
    );
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final launches = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') {
        launches.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: ReaderTranslationPicker(
              translations: const [translation],
              value: translation.abbreviation,
              onOpen: (_) async => fail('Browsing must not open a passage'),
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Open in reader').hitTestable(), findsOneWidget);
    for (final value in [
      translation.distributionVersion,
      translation.distributionVersionDate,
      translation.distributionLicense,
      translation.distributionSourceType,
      translation.distributionVersification,
      translation.distributionLcsh,
    ]) {
      expect(
        find.ancestor(
          of: find.text(value),
          matching: find.byType(SelectionArea),
        ),
        findsOneWidget,
      );
    }
    Future<void> activate(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await activate('Translation history');
    expect(find.text('Revised spelling'), findsOneWidget);
    expect(launches, isEmpty);
    await activate('Translation source');
    expect(launches, [translation.url]);
  });
}
