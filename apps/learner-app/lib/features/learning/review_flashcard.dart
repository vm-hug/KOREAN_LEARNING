import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:platform_client/platform_client.dart';

class ReviewFlashcard extends StatelessWidget {
  const ReviewFlashcard({
    super.key,
    required this.card,
    required this.flipped,
    required this.onFlip,
  });

  final Json card;
  final bool flipped;
  final VoidCallback? onFlip;

  String get _korean => switch (card['direction']) {
    'KO_VI' => (card['front'] as String).trim(),
    'VI_KO' => (card['back'] as String).trim(),
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: flipped ? 1.0 : 0.0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 360),
      curve: Curves.easeInOutCubic,
      builder: (context, progress, _) {
        final showBack = progress >= 0.5;
        final angle = math.pi * (showBack ? progress - 1 : progress);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0015)
            ..rotateY(angle),
          child: Card(
            clipBehavior: Clip.antiAlias,
            color: colors.primaryContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Stack(
              children: [
                InkWell(
                  onTap: onFlip,
                  child: IndexedStack(
                    index: showBack ? 1 : 0,
                    alignment: Alignment.center,
                    sizing: StackFit.passthrough,
                    children: [
                      _face(context, back: false),
                      _face(context, back: true),
                    ],
                  ),
                ),
                if (_korean.isNotEmpty)
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: KoreanSpeechButton(text: _korean),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _face(BuildContext context, {required bool back}) {
    final theme = Theme.of(context);
    final romanization = (card['romanization'] as String?)?.trim() ?? '';
    final koreanFace = card['direction'] == (back ? 'VI_KO' : 'KO_VI');
    final sentence = card['exampleKo'] as String? ?? '';
    final translation = (card['exampleVi'] as String?)?.trim() ?? '';
    final fallbackStart = _korean.isEmpty ? -1 : sentence.indexOf(_korean);
    final start = card['exampleHighlightStart'] as int?;
    final end = card['exampleHighlightEnd'] as int?;
    final hasMarkedRange =
        start != null &&
        end != null &&
        start >= 0 &&
        end > start &&
        end <= sentence.length;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 222),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 45, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(back ? 'Mặt sau' : 'Mặt trước', textAlign: TextAlign.center),
            const SizedBox(height: 14),
            Text(
              card[back ? 'back' : 'front'] as String,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontSize: 38,
                height: 1.25,
              ),
            ),
            if (koreanFace && romanization.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                romanization,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ],
            if (back && sentence.isNotEmpty) ...[
              const SizedBox(height: 12),
              HighlightedKoreanText(
                sentence: sentence,
                start: hasMarkedRange ? start : fallbackStart,
                end: hasMarkedRange ? end : fallbackStart + _korean.length,
                textAlign: TextAlign.center,
                highlightBackground: theme.colorScheme.surface,
              ),
              if (translation.isNotEmpty)
                Text(translation, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 12),
            Text(
              back ? 'Nhấn để xem mặt trước' : 'Nhấn để lật thẻ',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
