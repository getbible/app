import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../application/commentary_controller.dart';
import '../../core/ui_strings.dart';
import '../../domain/models/commentary.dart';
import '../../domain/models/reference.dart';
import '../../domain/models/service_envelopes.dart';
import '../../domain/models/study_context.dart';
import '../../services/commentary_citations.dart';
import 'study_offline_status.dart';

/// Plain native study text. The injected preview action reuses the reader's
/// selected-Bible Query surface; this widget owns no network or storage access.
final class CommentaryPanel extends StatefulWidget {
  const CommentaryPanel({
    required this.controller,
    required this.context,
    required this.onPreviewReference,
    super.key,
  });

  final CommentaryController controller;
  final StudyContext context;
  final Future<void> Function(ReferenceRequest) onPreviewReference;

  @override
  State<CommentaryPanel> createState() => _CommentaryPanelState();
}

final class _CommentaryPanelState extends State<CommentaryPanel> {
  int _openingGeneration = 0;

  @override
  void initState() {
    super.initState();
    _openAfterBuild();
  }

  @override
  void didUpdateWidget(CommentaryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.context != widget.context) {
      oldWidget.controller.close(notify: false);
      _openAfterBuild();
    }
  }

  void _openAfterBuild() {
    final int generation = ++_openingGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _openingGeneration) {
        unawaited(widget.controller.open(widget.context));
      }
    });
  }

  @override
  void dispose() {
    _openingGeneration++;
    widget.controller.close(notify: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (BuildContext context, Widget? child) {
      final CommentaryController controller = widget.controller;
      final CommentaryMetadata? metadata = controller.metadata;
      final controls = Material(
        color: Theme.of(context).colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (controller.modules.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: ValueKey<String>(
                    'commentary-module-${controller.selectedModule?.id ?? 'none'}',
                  ),
                  initialValue: controller.selectedModule?.id,
                  isExpanded: true,
                  isDense: false,
                  itemHeight: null,
                  selectedItemBuilder: (context) => [
                    // The dropdown sizes its stack to the tallest child. Only
                    // the active name should reserve space above the text.
                    for (final module in controller.modules)
                      if (module.id == controller.selectedModule?.id)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text('${module.name} (${module.language})'),
                        )
                      else
                        const SizedBox.shrink(),
                  ],
                  decoration: InputDecoration(
                    labelText: UiStrings.of(
                      context,
                    ).text('Commentary resource'),
                    border: OutlineInputBorder(),
                  ),
                  hint: Text(UiStrings.of(context).text('Choose a commentary')),
                  items: controller.modules
                      .map(
                        (CommentaryModule module) => DropdownMenuItem<String>(
                          value: module.id,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text('${module.name} (${module.language})'),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (String? id) {
                    if (id != null) unawaited(controller.selectModule(id));
                  },
                ),
              if (controller.canSelectVerse)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(UiStrings.of(context).text('Whole chapter')),
                  value: !controller.verseMode,
                  onChanged: (value) => controller.setVerseMode(value != true),
                ),
            ],
          ),
        ),
      );
      final body = SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        sliver: SliverList.list(
          children: [
            if (controller.selectedModule != null &&
                !controller.isCompatible(
                  controller.selectedModule!,
                )) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                UiStrings.of(context).text(
                  'This resource is in {sourceLanguage}; your Bible is in {bibleLanguage}.',
                  {
                    'sourceLanguage': controller.selectedModule!.language,
                    'bibleLanguage': widget.context.language,
                  },
                ),
              ),
            ],
            if (controller.preferenceWarning != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(UiStrings.of(context).text(controller.preferenceWarning!)),
            ],
            const SizedBox(height: 16),
            if (controller.introduction != null)
              _Introduction(
                title: UiStrings.of(context).text('Book introduction'),
                entries: controller.introduction!.entries,
                studyContext: widget.context,
                language: metadata?.language ?? widget.context.language,
                onPreviewReference: widget.onPreviewReference,
              ),
            if (controller.chapter?.entries.any((entry) => entry.verse == 0) ??
                false)
              _Introduction(
                title: UiStrings.of(context).text('Chapter introduction'),
                entries: controller.chapter!.entries
                    .where((entry) => entry.verse == 0)
                    .toList(),
                studyContext: widget.context,
                language: metadata?.language ?? widget.context.language,
                onPreviewReference: widget.onPreviewReference,
              ),
            if (controller.introductionError != null)
              _Status(
                message: UiStrings.of(context).text(
                  'The book introduction could not be loaded. Chapter commentary remains available.',
                ),
                onRetry: controller.retry,
              ),
            if (controller.isLoading)
              Semantics(
                label: UiStrings.of(context).text('Loading commentary'),
                liveRegion: true,
                child: const LinearProgressIndicator(),
              )
            else if (controller.error != null)
              _Status(
                message: controller.error.toString(),
                onRetry: controller.retry,
              )
            else if (controller.availability ==
                CommentaryAvailability.selectResource)
              Text(
                UiStrings.of(context).text(
                  'No commentary in this Bible’s language is selected. Choose an available resource explicitly; its source language will be shown.',
                ),
              )
            else if (controller.availability ==
                CommentaryAvailability.unavailableChapter)
              _Status(
                message: UiStrings.of(context).text(
                  'This resource has no published commentary for {reference}.',
                  {'reference': widget.context.label},
                ),
                onRetry: controller.retry,
              )
            else if (controller.availability ==
                CommentaryAvailability.unavailableVerse)
              Text(
                controller.verseMode
                    ? UiStrings.of(context).text(
                        'This chapter has no commentary covering verse {verse}. Try Whole chapter to read its other material.',
                        {'verse': widget.context.verseNumber!},
                      )
                    : UiStrings.of(context).text(
                        'This published chapter contains no commentary entries.',
                      ),
              )
            else
              for (final CommentaryQuotation quotation
                  in CommentaryQuotation.group(
                    controller.entries.where((entry) => !entry.isIntroduction),
                  ))
                _Quotation(
                  quotation: quotation,
                  studyContext: widget.context,
                  language: metadata?.language ?? widget.context.language,
                  onPreviewReference: widget.onPreviewReference,
                ),
            if (metadata != null)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                title: Text('${metadata.license} · ${metadata.language}'),
                children: [
                  StudyOfflineStatus(installed: controller.isInstalled),
                  Text(
                    UiStrings.of(context).text('Source: {name} · {language}', {
                      'name': metadata.name,
                      'language': metadata.language,
                    }),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    '${metadata.sourceName}\n${metadata.sourceModuleUrl}\n${metadata.license}${metadata.copyright.isEmpty ? '' : '\n${metadata.copyright}'}',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    UiStrings.of(context).text(
                      'Citations were resolved by {api} ({versification}). Preview requests use {bible}; availability and versification may differ.',
                      {
                        'api': metadata.references.api,
                        'versification': metadata.references.versification,
                        'bible':
                            widget.context.translationName ??
                            widget.context.translation.toUpperCase(),
                      },
                    ),
                  ),
                  if (metadata.about.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SelectableText(metadata.about),
                    ),
                ],
              ),
          ],
        ),
      );
      return LayoutBuilder(
        builder: (context, constraints) {
          // Keep the current resource in view on ordinary screens. Let controls
          // scroll with the entries when the keyboard or large text needs space.
          final pin =
              constraints.maxHeight >= 360 &&
              constraints.maxWidth >= 350 &&
              MediaQuery.textScalerOf(context).scale(16) <= 24;
          final entries = CustomScrollView(
            key: ValueKey((
              widget.context,
              controller.selectedModule?.id,
              controller.verseMode,
            )),
            slivers: [
              if (!pin) SliverToBoxAdapter(child: controls),
              body,
            ],
          );
          if (!pin) return entries;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              controls,
              Expanded(child: entries),
            ],
          );
        },
      );
    },
  );
}

final class _Status extends StatelessWidget {
  const _Status({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Semantics(liveRegion: true, child: Text(message)),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => unawaited(onRetry()),
        icon: const Icon(Icons.refresh),
        label: Text(UiStrings.of(context).text('Retry')),
      ),
    ],
  );
}

final class _Quotation extends StatelessWidget {
  const _Quotation({
    required this.quotation,
    required this.studyContext,
    required this.language,
    required this.onPreviewReference,
  });
  final CommentaryQuotation quotation;
  final StudyContext studyContext;
  final String language;
  final Future<void> Function(ReferenceRequest) onPreviewReference;

  @override
  Widget build(BuildContext context) {
    final citations = CommentaryCitations(
      quotation.entries.expand((entry) => entry.references),
    );
    final bool rtl = <String>{
      'ar',
      'he',
      'fa',
      'ur',
    }.contains(language.toLowerCase().split('-').first);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in quotation.entries)
          Semantics(
            header: true,
            child: Tooltip(
              message: entry.osis ?? '',
              excludeFromSemantics: true,
              child: Text(
                _coverage(context, entry),
                semanticsLabel: _coverage(context, entry, includeChapter: true),
                style: theme.textTheme.titleSmall,
              ),
            ),
          ),
        const SizedBox(height: 8),
        _CommentaryText(
          text: quotation.text,
          direction: rtl ? TextDirection.rtl : TextDirection.ltr,
          links: citations.links(quotation.text, studyContext),
          onPreviewReference: onPreviewReference,
        ),
        // Also offer each exact passage as a keyboard-accessible touch target.
        if (citations.targets.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final citation in citations.targets)
                TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: theme.colorScheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  onPressed: citation.isScripture
                      ? () => unawaited(
                          onPreviewReference(citation.requestFor(studyContext)),
                        )
                      : null,
                  child: Text(citation.reference),
                ),
            ],
          ),
          if (citations.targets.any((citation) => !citation.isScripture))
            Text(
              UiStrings.of(context).text(
                'An introduction citation has no Scripture verse to preview.',
              ),
            ),
        ],
        const Divider(height: 32),
      ],
    );
  }
}

/// Preserve the source paragraphs and native selection, including across links.
class _CommentaryText extends StatefulWidget {
  const _CommentaryText({
    required this.text,
    required this.direction,
    required this.links,
    required this.onPreviewReference,
  });
  final String text;
  final TextDirection direction;
  final Iterable<({int start, int end, ReferenceRequest request})> links;
  final Future<void> Function(ReferenceRequest) onPreviewReference;

  @override
  State<_CommentaryText> createState() => _CommentaryTextState();
}

class _CommentaryTextState extends State<_CommentaryText> {
  final _taps = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final tap in _taps) {
      tap.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    var offset = 0;
    var used = 0;
    for (final link in widget.links) {
      if (offset < link.start) {
        spans.add(TextSpan(text: widget.text.substring(offset, link.start)));
      }
      if (_taps.length == used) _taps.add(TapGestureRecognizer());
      final tap = _taps[used++];
      tap.onTap = () => unawaited(widget.onPreviewReference(link.request));
      spans.add(
        TextSpan(
          text: widget.text.substring(link.start, link.end),
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            decoration: TextDecoration.underline,
          ),
          recognizer: tap,
          semanticsLabel: link.request.label,
        ),
      );
      offset = link.end;
    }
    while (_taps.length > used) {
      _taps.removeLast().dispose();
    }
    if (spans.isEmpty) {
      return SelectableText(widget.text, textDirection: widget.direction);
    }
    spans.add(TextSpan(text: widget.text.substring(offset)));
    return SelectionArea(
      child: Text.rich(
        TextSpan(children: spans),
        textDirection: widget.direction,
      ),
    );
  }
}

/// Introductions keep their source chapter/verse-zero identity and never become
/// fabricated Scripture coordinates. Each section can be expanded by keyboard.
final class _Introduction extends StatelessWidget {
  const _Introduction({
    required this.title,
    required this.entries,
    required this.studyContext,
    required this.language,
    required this.onPreviewReference,
  });
  final String title;
  final List<CommentaryEntry> entries;
  final StudyContext studyContext;
  final String language;
  final Future<void> Function(ReferenceRequest) onPreviewReference;
  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(title),
    children: [
      for (final quotation in CommentaryQuotation.group(entries))
        _Quotation(
          quotation: quotation,
          studyContext: studyContext,
          language: language,
          onPreviewReference: onPreviewReference,
        ),
    ],
  );
}

String _coverage(
  BuildContext context,
  CommentaryEntry entry, {
  bool includeChapter = false,
}) {
  final ui = UiStrings.of(context);
  if (entry.chapter == 0) return ui.text('Book introduction');
  if (entry.verse == 0) return ui.text('Chapter introduction');
  final verses = entry.verses.isEmpty ? [entry.verse] : entry.verses;
  if (!includeChapter && verses.length == 1) {
    return ui.text('Verse {verse}', {'verse': verses.single});
  }
  return verses.length == 1
      ? ui.text('Chapter {chapter} · verse {verses}', {
          'chapter': entry.chapter,
          'verses': verses.single,
        })
      : ui.text('Chapter {chapter} · verses {verses}', {
          'chapter': entry.chapter,
          'verses': verses.join(', '),
        });
}
