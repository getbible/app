import '../domain/models/reference.dart';
import '../domain/models/study_citation.dart';
import '../domain/models/study_context.dart';

/// A printed citation may describe several passages. Only the published
/// coordinates identify a destination. Never parse abbreviations from prose.
final class CommentaryCitations {
  CommentaryCitations(Iterable<StudyCitation> citations) {
    for (final citation in citations) {
      final verses = citation.verses.isEmpty
          ? [if (citation.verse != null) citation.verse!]
          : (citation.verses.toList()..sort());
      final key = '${citation.book}/${citation.chapter}/${verses.join(',')}';
      _targets.putIfAbsent(key, () => citation);
      final label = citation.text;
      if (label != null && label.isNotEmpty && citation.isScripture) {
        (_groups[label] ??= {}).putIfAbsent(key, () => citation);
      }
    }
  }

  final _targets = <String, StudyCitation>{};
  final _groups = <String, Map<String, StudyCitation>>{};
  Iterable<StudyCitation> get targets => _targets.values;

  static final _word = RegExp(r'[\p{L}\p{N}]', unicode: true);
  static final _continuation = RegExp(r'\d[ \t]*[-–,:][ \t]*(?=\d)');

  /// Match complete published labels, preferring the longest at each offset.
  /// In particular, "John 1:1" cannot claim "John 1:10" or "John 1:1-3".
  Iterable<({int start, int end, ReferenceRequest request})> links(
    String text,
    StudyContext context,
  ) sync* {
    final matches = <({int start, int end, ReferenceRequest request})>[];
    // A bare verse label such as "4" must not link the end of "John 2:4"
    // or the start of "4–6" to an unrelated passage.
    final continuations = _continuation.allMatches(text).toList();
    final inside = {for (final match in continuations) match.end};
    final unfinished = {for (final match in continuations) match.start + 1};
    for (final group in _groups.entries) {
      final label = group.key;
      final citations = group.value.values;
      final requests = citations
          .map((item) => item.requestFor(context))
          .toList();
      // Whole chapters and extended books use source spellings. Never drop
      // part of a mixed group or guess a v3 identity for a v2 extended book.
      if (requests.length > 1 &&
          requests.any((r) => r is TextReferenceRequest)) {
        continue;
      }
      final request = requests.length == 1
          ? requests.single
          : StructuredReferenceRequest(
              translation: context.translation,
              translationName: context.translationName,
              translationDirection: context.direction,
              sourceLabel: citations.map((item) => item.reference).join('; '),
              selections: requests.cast<StructuredReferenceRequest>().expand(
                (request) => request.selections,
              ),
            );
      for (final match in label.allMatches(text)) {
        final start = match.start;
        final end = match.end;
        if (inside.contains(start) || unfinished.contains(end)) continue;
        if (start > 0 &&
            _word.hasMatch(label[0]) &&
            _word.hasMatch(text[start - 1])) {
          continue;
        }
        if (end < text.length &&
            _word.hasMatch(label[label.length - 1]) &&
            _word.hasMatch(text[end])) {
          continue;
        }
        matches.add((start: start, end: end, request: request));
      }
    }
    matches.sort(
      (a, b) => a.start == b.start
          ? b.end.compareTo(a.end)
          : a.start.compareTo(b.start),
    );
    var offset = 0;
    for (final match in matches) {
      if (match.start < offset) continue;
      yield match;
      offset = match.end;
    }
  }
}
