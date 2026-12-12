import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getbible/application/dictionary_lookup.dart';
import 'package:getbible/domain/models/bible.dart';
import 'package:getbible/domain/models/passage.dart';
import 'package:getbible/domain/models/study_context.dart';
import 'package:getbible/presentation/widgets/scripture_verse_text.dart';
import 'package:getbible/presentation/widgets/source_annotations.dart';
import 'package:getbible/services/source_annotations.dart';

Verse _sourceVerse() => Verse(
  chapter: 1,
  verse: 1,
  name: 'John 1:1',
  text: 'Exact 😀 words.',
  spans: [
    ScriptureSpan.fromJson({
      'tag': 'q',
      'span': 'words.',
      'word_start': 3,
      'word_end': 3,
      'token_start': 0,
      'token_end': 0,
      'attrs': {'who': '#Jesus'},
    }),
    ScriptureSpan.fromJson({
      'tag': 'note',
      'span': 'A complete source footnote.',
      'word_start': 0,
      'word_end': 0,
      'token_start': -1,
      'token_end': -1,
      'attrs': {'osisRef': 'John.1.3', 'type': 'study'},
    }),
    ScriptureSpan.fromJson({
      'tag': 'reference',
      'span': 'Literal unsafe attribute',
      'word_start': 0,
      'word_end': 0,
      'token_start': -1,
      'token_end': -1,
      'attrs': {'target': 'javascript:alert(1)'},
    }),
  ],
  tokens: [
    ScriptureToken.fromJson({
      'token': 'λόγος',
      'word_start': 0,
      'word_end': 0,
      'lemma': {
        'strong': ['G3056'],
      },
      'morph': {
        'robinson': ['N-NSM'],
      },
    }),
  ],
);

// Psalm 39:4 (KJV v3), retaining just the divine name and supplied-word
// metadata needed to exercise formatting, word selection and lexical lookup.
Verse _divineNameVerse(int word, {String? text}) => Verse.fromJson({
  'chapter': 39,
  'verse': 4,
  'name': 'Psalms 39:4',
  'text':
      text ??
      'LORD, make me to know mine end, and the measure of my days, what it is; that I may know how frail I am.',
  'tokens': [
    {
      'token': 'Lord',
      'word_start': word,
      'word_end': word,
      'lemma': {
        'strong': ['H03068'],
      },
    },
    if (text == null) {'token': 'is', 'word_start': 16, 'word_end': 16},
  ],
  'spans': [
    {
      'tag': 'divineName',
      'span': 'Lord',
      'word_start': word,
      'word_end': word,
      'token_start': 0,
      'token_end': 0,
    },
    if (text == null)
      {
        'tag': 'transChange',
        'attrs': {'type': 'added'},
        'span': 'is',
        'word_start': 16,
        'word_end': 16,
        'token_start': 1,
        'token_end': 1,
      },
  ],
});

void main() {
  for (final position in [1, 0]) {
    testWidgets(
      'divine name reads and opens inline at word position $position',
      (tester) async {
        final verse = _divineNameVerse(position);
        StudyContext? study;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  ScriptureVerseText(
                    verse: verse,
                    style: const TextStyle(fontSize: 20),
                    onWordTap: (source, range) => study = StudyContext(
                      passage: const Passage(
                        translation: 'kjv',
                        book: 19,
                        chapter: 39,
                      ),
                      bookName: 'Psalms',
                      language: 'en',
                      verse: source,
                      selectionStart: range.start,
                      selectionEnd: range.end,
                    ),
                  ),
                  ScriptureSourceAnnotations(verse: verse),
                ],
              ),
            ),
          ),
        );
        final text = find.byType(SelectableText);
        final scripture = tester.widget<SelectableText>(text).textSpan!;
        final spans = scripture.children!.cast<TextSpan>();
        expect(scripture.toPlainText(), verse.text);
        expect(spans.first.text, 'LORD');
        expect(
          spans.first.style!.fontFeatures,
          contains(const FontFeature.enable('smcp')),
        );
        expect(spans.first.mouseCursor, SystemMouseCursors.click);
        expect(
          spans.singleWhere((span) => span.text == 'is').style!.fontStyle,
          FontStyle.italic,
        );
        expect(find.byType(ExpansionTile), findsNothing);
        await tester.tapAt(tester.getTopLeft(text) + const Offset(15, 12));
        await tester.pump(const Duration(milliseconds: 400));
        expect(study?.verseNumber, 4);
        expect(study?.selectedText, 'LORD,');
        final lookup = DictionaryLookupBuilder.fromContext(study!);
        expect(lookup.strongs, ['H03068']);
        expect(lookup.candidates, contains('LORD'));
        expect(verse.tokens.first.wordStart, position);
      },
    );
  }

  test(
    'repeated names and partial matches retain unlocated source details',
    () {
      for (final text in ['LORD, my Lord.', 'Landlord', 'Lordship']) {
        final verse = _divineNameVerse(0, text: text);
        final notes = verseSourceAnnotations(verse);
        expect(notes, hasLength(2));
        expect(notes.last.details, contains('Lemma (strong): H03068'));
      }
    },
  );

  test(
    'notes and unlocated lexical metadata retain source; Jesus is not repeated',
    () {
      final verse = _sourceVerse();
      final annotations = verseSourceAnnotations(verse);
      expect(annotations.length, 3);
      expect(annotations.first.references, ['John.1.3']);
      expect(annotations[1].references, isEmpty);
      expect(annotations.last.details, contains('Lemma (strong): G3056'));
      expect(
        annotations.last.details,
        contains('Morphology (robinson): N-NSM'),
      );
      expect(verse.text, 'Exact 😀 words.');
    },
  );

  testWidgets(
    'marked source notes retain native citation ink and selection at 200% RTL',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      String? preview;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: ColoredBox(
                    color: const Color(0x2d336699),
                    child: Column(
                      children: [
                        ScriptureVerseText(
                          verse: _sourceVerse(),
                          style: const TextStyle(fontSize: 20),
                        ),
                        ScriptureSourceAnnotations(
                          verse: _sourceVerse(),
                          onReference: (value) => preview = value,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final scripture = tester
          .widgetList<SelectableText>(find.byType(SelectableText))
          .first;
      expect(scripture.textSpan!.toPlainText(), 'Exact 😀 words.');
      final spans = scripture.textSpan!.children!.cast<TextSpan>();
      expect(spans.last.style!.color, const Color(0xffa31524));
      expect(find.byType(ExpansionTile), findsOneWidget);
      expect(find.text('Unlocated source word'), findsNothing);
      await tester.tap(find.byType(ExpansionTile));
      await tester.pumpAndSettle();
      expect(find.text('Reference'), findsOneWidget);
      expect(find.text('Unlocated source word'), findsOneWidget);
      await tester.ensureVisible(find.widgetWithText(TextButton, 'John.1.3'));
      await tester.tap(find.widgetWithText(TextButton, 'John.1.3'));
      expect(preview, 'John.1.3');
      expect(tester.takeException(), isNull);
    },
  );
}
