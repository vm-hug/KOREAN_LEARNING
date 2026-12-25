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
    return Card(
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
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 222),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 45, 22, 22),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      flipped ? 'Mặt sau' : 'Mặt trước',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      card[flipped ? 'back' : 'front'] as String,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontSize: 38, height: 1.25),
                    ),
                    if (flipped &&
                        (card['exampleKo'] as String? ?? '').isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        card['exampleKo'] as String,
                        textAlign: TextAlign.center,
                      ),
                      Text(
                        card['exampleVi'] as String? ?? '',
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      flipped ? 'Nhấn để xem mặt trước' : 'Nhấn để lật thẻ',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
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
    );
  }
}
