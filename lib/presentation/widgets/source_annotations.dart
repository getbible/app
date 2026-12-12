import 'package:flutter/material.dart';

import '../../core/ui_strings.dart';
import '../../domain/models/bible.dart';
import '../../services/source_annotations.dart';

/// Native source notes below Scripture, outside its selection document.
class ScriptureSourceAnnotations extends StatelessWidget {
  const ScriptureSourceAnnotations({
    super.key,
    required this.verse,
    this.onReference,
  });
  final Verse verse;
  final ValueChanged<String>? onReference;

  @override
  Widget build(BuildContext context) {
    final ui = UiStrings.of(context);
    final annotations = verseSourceAnnotations(verse, localizeLabel: ui.text);
    if (annotations.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final summary = annotations.length == 1 && annotations.single.isSpeaker
        ? '${annotations.single.label}: ${annotations.single.text}'
        : '${ui.text('Source note')} (${annotations.length})';
    // Whole-verse bookmarks may paint a ColoredBox above this surface. Keep
    // native expansion and citation ink visible without covering that marking.
    return Material(
      type: MaterialType.transparency,
      child: ExpansionTile(
        // A PageStorageKey would also become the nested SelectableText
        // scroll position's key, mixing an expansion bool with a double.
        key: ObjectKey(verse),
        dense: true,
        minTileHeight: kMinInteractiveDimension,
        tilePadding: const EdgeInsetsDirectional.only(start: 12, end: 8),
        title: Text(summary, style: theme.textTheme.labelMedium),
        collapsedTextColor: theme.colorScheme.onSurfaceVariant,
        childrenPadding: const EdgeInsetsDirectional.only(start: 20, end: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final annotation in annotations) ...[
            Text(annotation.label, style: theme.textTheme.labelMedium),
            if (annotation.text.isNotEmpty)
              SelectableText(annotation.text, style: theme.textTheme.bodySmall),
            for (final detail in annotation.details)
              SelectableText(detail, style: theme.textTheme.bodySmall),
            if (annotation.references.isNotEmpty)
              Wrap(
                spacing: 8,
                children: [
                  for (final reference in annotation.references)
                    TextButton.icon(
                      onPressed: onReference == null
                          ? null
                          : () => onReference!(reference),
                      icon: const Icon(Icons.find_in_page_outlined),
                      label: Text(reference),
                    ),
                ],
              ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
