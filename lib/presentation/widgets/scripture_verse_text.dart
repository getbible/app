import 'package:flutter/material.dart';

import '../../domain/models/annotations.dart';
import '../../domain/models/bible.dart';
import '../../domain/models/passage.dart';
import '../../services/scripture_text.dart';
import 'native_scripture_text.dart';

/// The verse's original text remains Flutter's native selectable document.
///
/// Reader-specific marking/menu actions can be supplied without recreating the
/// default native Copy and selection controls. Source styles never add characters
/// or replace the source string with transformed/normalized text.
class ScriptureVerseText extends StatelessWidget {
  const ScriptureVerseText({
    super.key,
    required this.verse,
    required this.style,
    this.heading,
    this.passage,
    this.markings = const <Marking>[],
    this.groups = const <MarkingGroup>[],
    this.emphasis = const <ScriptureTextEmphasis>[],
    this.showSourceStyles = true,
    this.includeWholeVerse = true,
    this.textDirection,
    this.contextMenuBuilder,
    this.onSelectionChanged,
    this.focusNode,
    this.onWordTap,
    this.trailing,
  });

  final Verse verse;
  final TextStyle style;
  final String? heading;
  final Passage? passage;
  final List<Marking> markings;
  final List<MarkingGroup> groups;
  final List<ScriptureTextEmphasis> emphasis;
  final bool showSourceStyles;
  final bool includeWholeVerse;
  final TextDirection? textDirection;
  final EditableTextContextMenuBuilder? contextMenuBuilder;
  final SelectionChangedCallback? onSelectionChanged;
  final FocusNode? focusNode;
  final void Function(Verse, ScriptureTextRange)? onWordTap;

  /// An inline control outside the selectable source-text coordinates.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final TextSpan span = scriptureVerseSpan(
      context: context,
      verse: verse,
      style: style,
      heading: heading,
      passage: passage,
      markings: markings,
      groups: groups,
      emphasis: emphasis,
      showSourceStyles: showSourceStyles,
      interactive: onWordTap != null,
      includeWholeVerse: includeWholeVerse,
    );
    return NativeScriptureText(
      span: trailing == null
          ? span
          : TextSpan(
              style: style,
              children: [
                span,
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: trailing!,
                ),
              ],
            ),
      mapping: ScriptureParagraphTextMap(<Verse>[
        verse,
      ], verseSuffix: trailing == null ? null : (_) => '\uFFFC'),
      textDirection: textDirection,
      contextMenuBuilder: contextMenuBuilder,
      onSelectionChanged: onSelectionChanged,
      focusNode: focusNode,
      onWordTap: onWordTap,
    );
  }
}

/// Also usable by a chapter's native paragraph document.
TextSpan scriptureVerseSpan({
  required BuildContext context,
  required Verse verse,
  required TextStyle style,
  String? heading,
  Passage? passage,
  List<Marking> markings = const <Marking>[],
  List<MarkingGroup> groups = const <MarkingGroup>[],
  List<ScriptureTextEmphasis> emphasis = const <ScriptureTextEmphasis>[],
  bool showSourceStyles = true,
  bool interactive = false,
  bool includeWholeVerse = true,
}) {
  final ColorScheme colors = Theme.of(context).colorScheme;
  final List<ScriptureTextSegment> segments = const ScriptureTextComposer()
      .compose(
        verse: verse,
        heading: heading,
        passage: passage,
        markings: markings,
        groups: groups,
        emphasis: emphasis,
        showSourceStyles: showSourceStyles,
        includeWholeVerse: includeWholeVerse,
      );
  return TextSpan(
    style: style,
    children: <InlineSpan>[
      for (final ScriptureTextSegment segment in segments)
        TextSpan(
          text: segment.text,
          mouseCursor: interactive
              ? SystemMouseCursors.click
              : MouseCursor.defer,
          style: TextStyle(
            fontStyle: segment.sourceStyle.italic ? FontStyle.italic : null,
            color: segment.sourceStyle.jesusWords
                ? (Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xffffa8a8)
                      : const Color(0xffa31524))
                : null,
            fontWeight: segment.sourceStyle.bold ? FontWeight.bold : null,
            fontFeatures: segment.sourceStyle.divineName
                ? const [FontFeature.enable('smcp')]
                : null,
            backgroundColor: segment.markingGroup == null
                ? null
                : _groupColor(segment.markingGroup!.color).withAlpha(95),
            // A separate visual channel keeps personal colors visible during
            // temporary result emphasis. No source/private layer is discarded.
            decoration: segment.emphasized ? TextDecoration.underline : null,
            decorationColor: segment.emphasized ? colors.primary : null,
            decorationThickness: segment.emphasized ? 2 : null,
          ),
        ),
    ],
  );
}

Color _groupColor(String hex) =>
    Color(int.parse(hex.substring(1), radix: 16) | 0xff000000);
