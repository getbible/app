import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../application/app_state.dart';
import '../../core/ui_strings.dart';
import '../../domain/models/cache.dart';
import 'scripture_verification_badge.dart';

/// The toolbar and the two reading margins share the same chapter actions.
/// Use the available width inside the safe area, including in split windows.
class ReaderNavigation extends StatefulWidget {
  const ReaderNavigation({
    super.key,
    required this.state,
    required this.expanded,
    required this.visibleVerse,
    required this.onMenu,
    required this.onHome,
    required this.onSearch,
    required this.onStudy,
    required this.onMarkdown,
    required this.onPreview,
    required this.onTranslation,
    required this.onPassage,
    required this.onTurn,
  });

  static const compactWidth = 720.0;
  static const margin = 64.0;

  final AppState state;
  final bool expanded;
  final ValueListenable<int?> visibleVerse;
  final VoidCallback onMenu;
  final VoidCallback onHome;
  final VoidCallback onSearch;
  final VoidCallback onStudy;
  final VoidCallback onMarkdown;
  final VoidCallback onPreview;
  final VoidCallback? onTranslation;
  final VoidCallback? onPassage;
  final ValueChanged<int>? onTurn;

  @override
  State<ReaderNavigation> createState() => _ReaderNavigationState();
}

class _ReaderNavigationState extends State<ReaderNavigation> {
  bool _verificationOpen = false;
  AppState get state => widget.state;

  @override
  void didUpdateWidget(ReaderNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.expanded) _verificationOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = bounds.maxWidth;
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final compact = width <= ReaderNavigation.compactWidth;
        if (!widget.expanded && !compact) return const SizedBox.shrink();
        final singleRow = width >= 1120 && width >= 900 + scale * 220;
        final hasChapter = state.current != null;
        final barHeight = compact ? 58.0 : 68.0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.expanded)
              AppBar(
                primary: false,
                automaticallyImplyLeading: false,
                excludeHeaderSemantics: true,
                toolbarHeight: barHeight,
                titleSpacing: compact ? 4 : 12,
                centerTitle: false,
                title: Row(
                  textDirection: TextDirection.ltr,
                  children: [
                    _action(
                      Icons.menu_rounded,
                      state.ui('readerOptions'),
                      widget.onMenu,
                    ),
                    if (compact)
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _brand(showName: width >= 264 + 112 * scale),
                        ),
                      )
                    else ...[
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 130 * scale.clamp(1.0, 1.5),
                        ),
                        child: _brand(showName: true),
                      ),
                      const SizedBox(width: 22),
                    ],
                    if (compact)
                      _action(
                        Icons.search_rounded,
                        state.ui('searchThisTranslation'),
                        widget.onSearch,
                      )
                    else ...[
                      Expanded(child: _search(colors)),
                      const SizedBox(width: 14),
                    ],
                    if (hasChapter) _translation(compact, width, scale),
                    if (hasChapter && singleRow) ...[
                      const _Divider(),
                      _turn(true),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: width * .16),
                        child: _passage(),
                      ),
                      _turn(false),
                      ..._referenceActions(),
                      const _Divider(),
                    ],
                    _action(
                      Icons.menu_book_outlined,
                      state.ui('openAsMarkdown'),
                      state.current?.verses.isNotEmpty == true
                          ? widget.onMarkdown
                          : null,
                    ),
                    if (compact)
                      _action(
                        Icons.school_outlined,
                        state.ui('study'),
                        widget.onStudy,
                      )
                    else ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: state.ui('study'),
                        excludeFromSemantics: true,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: 128,
                            minHeight: 48,
                          ),
                          child: FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.primary.withValues(
                                alpha: .09,
                              ),
                              foregroundColor: colors.primary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                            ),
                            onPressed: widget.onStudy,
                            icon: const Icon(Icons.school_outlined, size: 19),
                            label: Text(
                              state.ui('study'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            if (hasChapter && !singleRow)
              Container(
                constraints: const BoxConstraints(minHeight: 50),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: widget.expanded
                      ? colors.primary.withValues(alpha: .045)
                      : colors.surface,
                  border: Border(
                    bottom: BorderSide(color: colors.outlineVariant),
                  ),
                ),
                child: Row(
                  textDirection: TextDirection.ltr,
                  children: [
                    _turn(true),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        textDirection: TextDirection.ltr,
                        children: [
                          Flexible(child: _passage(allowWrap: true)),
                          if (widget.expanded) ..._referenceActions(),
                        ],
                      ),
                    ),
                    _turn(false),
                  ],
                ),
              ),
            if (hasChapter && _verificationOpen)
              ScriptureVerificationNotice(
                freshness: state.freshness ?? CacheFreshness.cachedUnverified,
                onClose: () => setState(() => _verificationOpen = false),
              ),
          ],
        );
      },
    );
  }

  Widget _action(IconData icon, String tooltip, VoidCallback? onPressed) =>
      SizedBox.square(
        dimension: 48,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: 23),
        ),
      );

  Widget _brand({required bool showName}) {
    final name = UiStrings.of(context).text('getBible');
    return InkWell(
      onTap: widget.onHome,
      borderRadius: BorderRadius.circular(6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            Image.asset(
              'assets/branding/getbible_app_icon.png',
              width: 31,
              height: 31,
              semanticLabel: showName ? null : name,
            ),
            if (showName) ...[
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -.8,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _search(ColorScheme colors) => Tooltip(
    message: state.ui('searchThisTranslation'),
    child: TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: colors.onSurfaceVariant,
        backgroundColor: colors.primary.withValues(alpha: .065),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        alignment: AlignmentDirectional.centerStart,
        minimumSize: const Size(48, 48),
        visualDensity: VisualDensity.standard,
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      onPressed: widget.onSearch,
      icon: const Icon(Icons.search_rounded, size: 21),
      label: Text(
        UiStrings.of(context).text('Search'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );

  Widget _translation(bool compact, double width, double scale) {
    final chapter = state.current!;
    final name = state.currentTranslation?.translation ?? chapter.translation;
    final short = compact || width < 850 || scale > 1.5;
    final abbreviation = chapter.abbreviation.toUpperCase();
    final iconOnly =
        compact && (width < 270 + scale * 32 || abbreviation.length > 5);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: compact ? (width - 248).clamp(48.0, 100.0) : width * .19,
      ),
      child: Tooltip(
        message: name,
        excludeFromSemantics: true,
        child: TextButton(
          key: const ValueKey('reader-translation-selector'),
          style: _selectorStyle(short ? 4 : 10),
          onPressed: widget.onTranslation,
          child: iconOnly
              ? Icon(Icons.translate, semanticLabel: name)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!short) ...[
                      const Icon(Icons.translate_rounded, size: 20),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        short ? abbreviation : name,
                        semanticsLabel: name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: short ? 15 : 16,
                          fontWeight: short
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 19),
                  ],
                ),
        ),
      ),
    );
  }

  ButtonStyle _selectorStyle(double padding) => TextButton.styleFrom(
    minimumSize: const Size(48, 48),
    visualDensity: VisualDensity.standard,
    padding: EdgeInsets.symmetric(horizontal: padding),
  );

  Widget _passage({bool allowWrap = false}) {
    final chapter = state.current!;
    return TextButton(
      key: const ValueKey('reader-passage-selector'),
      style: _selectorStyle(6),
      onPressed: widget.onPassage,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ValueListenableBuilder<int?>(
              valueListenable: widget.visibleVerse,
              builder: (context, verse, _) => Text(
                verse == null ? chapter.name : '${chapter.name}:$verse',
                textDirection: chapter.isRtl
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                maxLines: allowWrap ? 2 : 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ),
          const Icon(Icons.keyboard_arrow_down_rounded, size: 19),
        ],
      ),
    );
  }

  List<Widget> _referenceActions() => [
    _action(
      Icons.find_in_page_outlined,
      UiStrings.of(context).text('Reference preview'),
      widget.onPreview,
    ),
    SizedBox.square(
      dimension: 48,
      child: ScriptureVerificationBadge(
        expanded: _verificationOpen,
        onPressed: () => setState(() => _verificationOpen = !_verificationOpen),
        freshness: state.freshness ?? CacheFreshness.cachedUnverified,
      ),
    ),
  ];

  Widget _turn(bool previous) => ChapterTurnButton(
    state: state,
    previous: previous,
    onTurn: widget.onTurn,
  );
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 24, child: VerticalDivider(width: 16));
}

class ChapterTurnButton extends StatelessWidget {
  const ChapterTurnButton({
    super.key,
    required this.state,
    required this.previous,
    required this.onTurn,
    this.inMargin = false,
  });

  final AppState state;
  final bool previous;
  final ValueChanged<int>? onTurn;
  final bool inMargin;

  @override
  Widget build(BuildContext context) {
    final enabled = previous ? state.canGoPrevious : state.canGoNext;
    final colors = Theme.of(context).colorScheme;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox.square(
        dimension: 48,
        child: IconButton(
          tooltip: state.ui(previous ? 'previousChapter' : 'nextChapter'),
          onPressed: enabled && onTurn != null
              ? () => onTurn!(previous ? -1 : 1)
              : null,
          color: colors.primary,
          hoverColor: colors.primary.withValues(alpha: .18),
          icon: Container(
            alignment: Alignment.center,
            width: 38,
            height: 38,
            decoration: inMargin
                ? BoxDecoration(
                    color: colors.primary.withValues(alpha: .075),
                    shape: BoxShape.circle,
                  )
                : null,
            child: Icon(
              previous
                  ? Icons.chevron_left_rounded
                  : Icons.chevron_right_rounded,
              size: 26,
            ),
          ),
          padding: EdgeInsets.zero,
        ),
      ),
    );
  }
}
