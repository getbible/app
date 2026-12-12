import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getbible/application/app_state.dart';
import 'package:getbible/core/ui_strings.dart';
import 'package:getbible/data/api/getbible_api_client.dart';
import 'package:getbible/data/database/local_database.dart';
import 'package:getbible/domain/models/passage.dart';
import 'package:getbible/main.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

const _origin = Passage(translation: 'tst', book: 1, chapter: 1, verse: 3);
const _extendedBook = 1000000042;
const _captureScreenshots = bool.fromEnvironment('CAPTURE_READER_NAV');

void main() {
  setUpAll(() async {
    if (_captureScreenshots) {
      final loader = FontLoader('Roboto')
        ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
      await loader.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
    }
  });
  for (final compact in [true, false]) {
    testWidgets(
      '${compact ? 'phone' : 'desktop'} passage picker previews discovered books and opens an exact sparse chapter',
      (tester) async {
        _viewport(
          tester,
          compact ? const Size(390, 844) : const Size(1250, 900),
        );
        final fixture = _NavigationFixture();
        final state = await _reader(tester, fixture);
        final before = await tester.runAsync(
          state.settings.getLastReadingPosition,
        );
        final selector = find.byKey(const ValueKey('reader-passage-selector'));
        final translation = find.byKey(
          const ValueKey('reader-translation-selector'),
        );
        final search = find.byTooltip(state.ui('searchThisTranslation'));
        final previous = find.byTooltip(state.ui('previousChapter'));
        final next = find.byTooltip(state.ui('nextChapter'));
        final preview = find.byTooltip('Reference preview');
        final verified = find.byTooltip('Verified Scripture');
        _expectRow(tester, [search, translation]);
        if (compact) {
          _expectRow(tester, [previous, selector, preview, verified, next]);
          expect(
            tester.getRect(previous).top,
            greaterThanOrEqualTo(tester.getRect(translation).bottom),
          );
        } else {
          _expectRow(tester, [
            translation,
            previous,
            selector,
            next,
            preview,
            verified,
          ]);
        }
        expect(
          find.descendant(
            of: translation,
            matching: find.text(compact ? 'TST' : 'Fixture Bible'),
          ),
          findsOneWidget,
        );
        // A short chapter opened at verse 3 still starts at the very top.
        expect(
          find.descendant(of: selector, matching: find.text('Genesis 1')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(ListView),
            matching: find.text('Fixture Bible'),
          ),
          findsNothing,
        );
        await _capture(tester, compact ? 'phone-reader' : 'desktop-reader');
        await tester.tap(selector);
        await _settle(tester);
        await _capture(tester, compact ? 'phone-books' : 'desktop-books');
        await tester.tap(
          find.byKey(const ValueKey('passage-book-$_extendedBook')),
        );
        await _settle(tester);
        expect(find.byKey(const ValueKey('passage-chapter-7')), findsOneWidget);
        expect(find.byKey(const ValueKey('passage-chapter-9')), findsOneWidget);
        await _capture(tester, compact ? 'phone-chapters' : 'desktop-chapters');
        expect(find.byKey(const ValueKey('passage-chapter-1')), findsNothing);
        expect(state.passage, _origin);
        expect(
          (await tester.runAsync(
            state.settings.getLastReadingPosition,
          ))?.updatedAt,
          before?.updatedAt,
        );
        expect(fixture.paths, isNot(contains('/v3/tst/$_extendedBook/1.json')));
        await tester.tap(find.byKey(const ValueKey('passage-chapter-9')));
        await _settle(tester);
        const selected = Passage(
          translation: 'tst',
          book: _extendedBook,
          chapter: 9,
        );
        expect(state.passage, selected);
        expect(state.error, isNull);
        expect(
          find.byKey(const ValueKey('passage-picker-close')),
          findsNothing,
        );
        expect(
          (await tester.runAsync(
            state.settings.getLastReadingPosition,
          ))?.passage,
          selected,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(
        compact ? TargetPlatform.android : TargetPlatform.linux,
      ),
    );

    testWidgets(
      '${compact ? 'phone' : 'desktop'} keeps both chapter controls outside Scripture and tracks the visible verse',
      (tester) async {
        _viewport(tester, Size(compact ? 390 : 1250, 700));
        const initial = Passage(
          translation: 'tst',
          book: _extendedBook,
          chapter: 7,
          verse: 1,
        );
        final fixture = _NavigationFixture(
          verseIds: [for (var id = 1; id <= 99; id += 2) id],
        );
        final state = await _reader(tester, fixture, initial: initial);
        final list = find.byType(ListView);
        final previous = find.byTooltip(state.ui('previousChapter'));
        final next = find.byTooltip(state.ui('nextChapter'));
        final passage = find.byKey(const ValueKey('reader-passage-selector'));
        final translation = find.byKey(
          const ValueKey('reader-translation-selector'),
        );
        final width = tester.getSize(list).width;

        Future<void> scroll(double dy) async {
          await tester.drag(list, Offset(0, dy));
          await tester.pumpAndSettle();
          await _settle(tester);
          expect(tester.getSize(list).width, width);
          expect(state.passage, initial);
        }

        Future<void> checkPosition() async {
          final viewport = tester.getRect(list);
          final visible = tester
              .widgetList<Semantics>(
                find.descendant(of: list, matching: find.byType(Semantics)),
              )
              .firstWhere(
                (widget) =>
                    widget.properties.label?.startsWith('Extended Book 7:') ==
                        true &&
                    tester.getRect(find.byWidget(widget)).overlaps(viewport),
              );
          final reference = visible.properties.label!.split('.').first;
          expect(reference, isNot('Extended Book 7:1'));
          expect(
            find.descendant(of: passage, matching: find.text(reference)),
            findsOneWidget,
          );
          final saved = await tester.runAsync(
            state.settings.getLastReadingPosition,
          );
          expect(saved?.verse, int.parse(reference.split(':').last));
        }

        await scroll(-420);
        expect(translation, findsNothing);
        final viewport = tester.getRect(list);
        final left = tester.getRect(previous);
        final right = tester.getRect(next);
        for (final control in [previous, next]) {
          expect(control.hitTestable(), findsOneWidget);
          expect(tester.getSize(control).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(control).height, greaterThanOrEqualTo(48));
          expect(tester.getRect(control).overlaps(viewport), isFalse);
        }
        if (compact) {
          _expectRow(tester, [previous, passage, next]);
          expect(left.bottom, lessThanOrEqualTo(viewport.top));
          expect(find.byTooltip('Reference preview'), findsNothing);
          await checkPosition();
        } else {
          expect(left.right, lessThanOrEqualTo(viewport.left));
          expect(right.left, greaterThanOrEqualTo(viewport.right));
          expect(left.center.dy, closeTo(viewport.center.dy, 1));
          expect(right.center.dy, closeTo(viewport.center.dy, 1));
        }
        await _capture(tester, compact ? 'phone-reading' : 'desktop-reading');
        await scroll(100);
        expect(translation.hitTestable(), findsOneWidget);
        await checkPosition();

        await scroll(-180);
        expect(translation, findsNothing);
        await tester.tap(next);
        await _until(tester, () => !state.loading);
        await _settle(tester);
        expect(state.passage, initial.copyWith(chapter: 9, clearVerse: true));
        expect(translation.hitTestable(), findsOneWidget);
        expect(find.text('Extended Book 9'), findsOneWidget);
        expect(
          find.byTooltip('Bookmarks for Extended Book 9:1').hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    '320px RTL reader keeps arrows on opposite sides and keyboard picker controls reachable at 200% text',
    (tester) async {
      _viewport(tester, const Size(320, 900));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final fixture = _NavigationFixture();
      final initial = _origin.copyWith(verse: 1);
      final state = await _reader(tester, fixture, rtl: true, initial: initial);
      final passage = find.byKey(const ValueKey('reader-passage-selector'));
      final translation = find.byKey(
        const ValueKey('reader-translation-selector'),
      );
      for (final control in [passage, translation]) {
        final bounds = tester.getRect(control);
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(320));
        expect(bounds.width, greaterThanOrEqualTo(48));
        expect(bounds.height, greaterThanOrEqualTo(48));
      }
      _expectRow(tester, [
        find.byTooltip(state.ui('previousChapter')),
        passage,
        find.byTooltip(state.ui('nextChapter')),
      ]);
      await tester.tap(passage);
      await _settle(tester);
      expect(
        Directionality.of(
          tester.element(find.byKey(const ValueKey('passage-picker-search'))),
        ),
        TextDirection.rtl,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('passage-picker-search'));
      await tester.ensureVisible(search);
      await tester.pumpAndSettle();
      await tester.enterText(search, 'Extended');
      await tester.pumpAndSettle();
      final book = find.byKey(const ValueKey('passage-book-$_extendedBook'));
      await tester.ensureVisible(book);
      await tester.pumpAndSettle();
      expect(book.hitTestable(), findsOneWidget);
      expect(tester.getRect(book).bottom, lessThanOrEqualTo(620));
      await tester.tap(book);
      await _settle(tester);
      final chapter = find.byKey(const ValueKey('passage-chapter-9'));
      await tester.ensureVisible(chapter);
      await tester.pumpAndSettle();
      expect(chapter.hitTestable(), findsOneWidget);
      expect(tester.getRect(chapter).bottom, lessThanOrEqualTo(620));
      await _capture(tester, 'phone-rtl-large-keyboard');
      final close = find.byKey(const ValueKey('passage-picker-close'));
      await tester.ensureVisible(close);
      await tester.pumpAndSettle();
      await tester.tap(close);
      await _settle(tester);
      await _chooseTranslation(tester, 'alt');
      final open = find.byKey(const ValueKey('translation-picker-open'));
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      expect(open.hitTestable(), findsOneWidget);
      expect(tester.getRect(open).bottom, lessThanOrEqualTo(620));
      await _capture(tester, 'phone-rtl-large-translation-keyboard');
      expect(
        fixture.paths.where((path) => path.startsWith('/v3/alt')),
        isEmpty,
      );
      expect(state.passage, initial);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'landscape reader and picker remain bounded with 200% text and an open keyboard',
    (tester) async {
      _viewport(tester, const Size(640, 360));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final fixture = _NavigationFixture();
      final initial = _origin.copyWith(verse: 1);
      final state = await _reader(tester, fixture, initial: initial);
      await tester.tap(find.byKey(const ValueKey('reader-passage-selector')));
      await _settle(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 180);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final search = find.byKey(const ValueKey('passage-picker-search'));
      await _revealPassageControl(tester, search);
      expect(search.hitTestable(), findsOneWidget);
      expect(tester.getRect(search).bottom, lessThanOrEqualTo(180));
      await tester.enterText(search, 'Extended');
      await tester.pumpAndSettle();
      final book = find.byKey(const ValueKey('passage-book-$_extendedBook'));
      await _revealPassageControl(tester, book);
      expect(book.hitTestable(), findsOneWidget);
      await tester.tap(book);
      await _settle(tester);
      final chapter = find.byKey(const ValueKey('passage-chapter-9'));
      await _revealPassageControl(tester, chapter);
      expect(chapter.hitTestable(), findsOneWidget);
      expect(tester.getRect(chapter).bottom, lessThanOrEqualTo(180));
      await _capture(tester, 'phone-landscape-large-keyboard');
      expect(state.passage, initial);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'translation preview is separate; explicit Open preserves book and chapter',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final fixture = _NavigationFixture();
      final state = await _reader(tester, fixture);
      final before = await tester.runAsync(
        state.settings.getLastReadingPosition,
      );
      await _chooseTranslation(tester, 'alt');
      expect(find.text('Description for Alternate Bible'), findsOneWidget);
      await _capture(tester, 'phone-translation-details');
      expect(find.text('Fixture public domain license'), findsOneWidget);
      expect(state.passage, _origin);
      expect(
        fixture.paths.where((path) => path.startsWith('/v3/alt')),
        isEmpty,
      );
      await tester.tap(find.byKey(const ValueKey('translation-picker-close')));
      await _settle(tester);
      expect(state.passage, _origin);
      expect(
        (await tester.runAsync(
          state.settings.getLastReadingPosition,
        ))?.updatedAt,
        before?.updatedAt,
      );
      await _chooseTranslation(tester, 'alt');
      final open = find.byKey(const ValueKey('translation-picker-open'));
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await _settle(tester);
      const selected = Passage(translation: 'alt', book: 1, chapter: 1);
      expect(state.passage, selected);
      expect(state.error, isNull);
      expect(
        find.byKey(const ValueKey('translation-picker-close')),
        findsNothing,
      );
      expect(
        (await tester.runAsync(state.settings.getLastReadingPosition))?.passage,
        selected,
      );
      expect(
        fixture.paths.where((path) => path.startsWith('/v3/partial')),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a translation lacking the current book waits for an explicit discovered chapter',
    (tester) async {
      _viewport(tester, const Size(1250, 900));
      final fixture = _NavigationFixture();
      final state = await _reader(tester, fixture);
      final before = await tester.runAsync(
        state.settings.getLastReadingPosition,
      );
      await _chooseTranslation(tester, 'partial');
      final open = find.byKey(const ValueKey('translation-picker-open'));
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await _settle(tester);
      expect(find.byKey(const ValueKey('passage-book-1')), findsNothing);
      expect(
        find.byKey(const ValueKey('passage-book-$_extendedBook')),
        findsOneWidget,
      );
      expect(state.passage, _origin);
      expect(fixture.paths, isNot(contains('/v3/partial.json')));
      expect(
        (await tester.runAsync(
          state.settings.getLastReadingPosition,
        ))?.updatedAt,
        before?.updatedAt,
      );
      await tester.tap(
        find.byKey(const ValueKey('passage-book-$_extendedBook')),
      );
      await _settle(tester);
      expect(state.passage, _origin);
      await tester.tap(find.byKey(const ValueKey('passage-chapter-7')));
      await _settle(tester);
      const selected = Passage(
        translation: 'partial',
        book: _extendedBook,
        chapter: 7,
      );
      expect(state.passage, selected);
      expect(state.error, isNull);
      expect(find.byKey(const ValueKey('passage-picker-close')), findsNothing);
      expect(
        find.byKey(const ValueKey('translation-picker-close')),
        findsNothing,
      );
      expect(
        (await tester.runAsync(state.settings.getLastReadingPosition))?.passage,
        selected,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'closing a pending chapter open preserves the reader and saved position',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final fixture = _NavigationFixture();
      final state = await _reader(tester, fixture);
      final before = await tester.runAsync(
        state.settings.getLastReadingPosition,
      );
      await tester.tap(find.byKey(const ValueKey('reader-passage-selector')));
      await _settle(tester);
      await tester.tap(
        find.byKey(const ValueKey('passage-book-$_extendedBook')),
      );
      await _settle(tester);
      fixture.delayChapter = Completer<void>();
      await tester.tap(find.byKey(const ValueKey('passage-chapter-7')));
      await _until(tester, () => fixture.chapterStarted.isCompleted);
      await tester.tap(find.byKey(const ValueKey('passage-picker-close')));
      await tester.pumpAndSettle();
      fixture.delayChapter!.complete();
      await _until(tester, () => !state.loading);
      await _settle(tester);
      expect(state.passage, _origin);
      expect(state.error, isNull);
      final after = await tester.runAsync(
        state.settings.getLastReadingPosition,
      );
      expect(after?.passage, before?.passage);
      expect(after?.updatedAt, before?.updatedAt);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

void _expectRow(WidgetTester tester, List<Finder> controls) {
  final centre = tester.getCenter(controls.first).dy;
  double left = 0;
  for (final control in controls) {
    final bounds = tester.getRect(control);
    expect(bounds.center.dy, closeTo(centre, 1), reason: control.toString());
    expect(bounds.left, greaterThanOrEqualTo(left), reason: control.toString());
    expect(bounds.width, greaterThanOrEqualTo(48), reason: control.toString());
    expect(bounds.height, greaterThanOrEqualTo(48), reason: control.toString());
    left = bounds.right;
  }
}

Future<void> _revealPassageControl(WidgetTester tester, Finder control) async {
  final scrollable = tester.state<ScrollableState>(
    find
        .descendant(
          of: find.byKey(const ValueKey('passage-picker-scroll')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  // Realize lazy children through the viewport's actual scroll position. A
  // gesture at the viewport center can instead hit the search caret/handles.
  for (var step = 0; step < 20 && control.evaluate().isEmpty; step++) {
    final position = scrollable.position;
    final next = (position.pixels + 80).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (next == position.pixels) break;
    position.jumpTo(next);
    await tester.pump();
  }
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
}

Future<void> _chooseTranslation(
  WidgetTester tester,
  String abbreviation,
) async {
  await tester.tap(find.byKey(const ValueKey('reader-translation-selector')));
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('translation-picker-choice')));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const ValueKey('translation-picker-search')),
    abbreviation,
  );
  await tester.pumpAndSettle();
  final candidate = find.byKey(
    ValueKey('translation-picker-option-$abbreviation'),
  );
  await tester.ensureVisible(candidate);
  await tester.pumpAndSettle();
  await tester.tap(candidate);
  await _settle(tester);
}

void _viewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<AppState> _reader(
  WidgetTester tester,
  _NavigationFixture fixture, {
  bool rtl = false,
  Passage initial = _origin,
}) async {
  final state = (await tester.runAsync(() async {
    final state = AppState.fromDatabase(
      await LocalDatabase.memory(),
      api: fixture.api,
    );
    await state.loadPassage(initial);
    if (_captureScreenshots) await state.setReaderFont('system');
    if (rtl) state.ui = const UiStrings('ar', []);
    return state;
  }))!;
  addTearDown(() async {
    if (fixture.delayChapter case final pending? when !pending.isCompleted) {
      pending.complete();
    }
    await tester.runAsync(state.close);
  });
  expect(state.error, isNull);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('reader-navigation-capture'),
      child: ChangeNotifierProvider.value(
        value: state,
        child: const GetBibleApp(),
      ),
    ),
  );
  await _settle(tester);
  return state;
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (!_captureScreenshots) return;
  await tester.pumpAndSettle();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('reader-navigation-capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('/tmp/getbible-navigation')
      ..createSync(recursive: true);
    File(
      '${directory.path}/$name.png',
    ).writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> _settle(WidgetTester tester) async {
  // A translation awaiting an explicit passage keeps its progress indicator
  // below the nested route. Advance finite route/SQLite work without requiring
  // an unrelated covered animation to become idle.
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _until(WidgetTester tester, bool Function() done) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsed > const Duration(seconds: 5)) {
      fail('Navigation did not reach its expected milestone.');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

final class _NavigationFixture {
  _NavigationFixture({this.verseIds = const [1, 3]}) {
    api = GetBibleApiClient(client: MockClient(_respond));
  }
  final List<int> verseIds;
  late final GetBibleApiClient api;
  final List<String> paths = [];
  Completer<void>? delayChapter;
  final chapterStarted = Completer<void>();
  static const _titles = {
    'tst': 'Fixture Bible',
    'alt': 'Alternate Bible',
    'partial': 'Only Extended Bible',
  };

  Future<http.Response> _respond(http.Request request) async {
    final path = request.url.path;
    paths.add(path);
    if (path == '/v3/translations.json') {
      return _json({for (final id in _titles.keys) id: _translation(id)});
    }
    final match = RegExp(r'^/v3/(tst|alt|partial)/(.*)$').firstMatch(path);
    if (match == null) {
      return http.Response('Unavailable fixture resource', 404);
    }
    final id = match[1]!;
    final resource = match[2]!;
    final books = id == 'partial' ? [_extendedBook] : [1, _extendedBook];
    if (resource == 'books.json') {
      return _json({
        for (final book in books)
          '$book': {
            'nr': book,
            'name': _bookName(book),
            'sha': _hash(_book(id, book)),
          },
      });
    }
    final chapterIndex = RegExp(r'^(\d+)/chapters.json$').firstMatch(resource);
    if (chapterIndex != null) {
      final book = int.parse(chapterIndex[1]!);
      return _json({
        for (final chapter in _chapters(book))
          '$chapter': {
            'chapter': chapter,
            'name': '${_bookName(book)} $chapter',
            'sha': _hash(_chapter(id, book, chapter)),
          },
      });
    }
    final bookDocument = RegExp(r'^(\d+)\.(json|sha)$').firstMatch(resource);
    if (bookDocument != null) {
      final body = _book(id, int.parse(bookDocument[1]!));
      return bookDocument[2] == 'sha'
          ? http.Response(_hash(body), 200)
          : _json(body);
    }
    final chapterDocument = RegExp(
      r'^(\d+)/(\d+)\.(json|sha)$',
    ).firstMatch(resource);
    if (chapterDocument != null) {
      final book = int.parse(chapterDocument[1]!);
      final chapter = int.parse(chapterDocument[2]!);
      if (book == _extendedBook &&
          chapter == 7 &&
          chapterDocument[3] == 'json' &&
          delayChapter != null) {
        if (!chapterStarted.isCompleted) chapterStarted.complete();
        await delayChapter!.future;
      }
      final body = _chapter(id, book, chapter);
      return chapterDocument[3] == 'sha'
          ? http.Response(_hash(body), 200)
          : _json(body);
    }
    return http.Response('Unavailable fixture resource', 404);
  }

  List<int> _chapters(int book) => book == 1 ? [1] : [7, 9];
  String _bookName(int book) => book == 1 ? 'Genesis' : 'Extended Book';
  Map<String, Object?> _translation(String id) => {
    'translation': _titles[id],
    'abbreviation': id,
    'lang': 'en',
    'language': 'English',
    'direction': 'LTR',
    'description': 'Description for ${_titles[id]}',
    'distribution_license': 'Fixture public domain license',
    'sha': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  };
  Map<String, Object?> _book(String id, int book) => {
    ..._translation(id),
    'nr': book,
    'name': _bookName(book),
    'chapters': [
      for (final chapter in _chapters(book)) _chapter(id, book, chapter),
    ],
  };
  Map<String, Object?> _chapter(String id, int book, int chapter) => {
    ..._translation(id),
    'book_nr': book,
    'book_name': _bookName(book),
    'chapter': chapter,
    'name': '${_bookName(book)} $chapter',
    'verses': [
      for (final verse in verseIds)
        {
          'chapter': chapter,
          'verse': verse,
          'name': '${_bookName(book)} $chapter:$verse',
          'text': '${_titles[id]} verse $verse.',
        },
    ],
  };
  String _hash(Object body) =>
      sha1.convert(utf8.encode(jsonEncode(body))).toString();
  http.Response _json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {
      'content-type': 'application/json',
      'cache-control': 'max-age=600',
    },
  );
}
