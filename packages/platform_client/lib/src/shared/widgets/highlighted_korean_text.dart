import 'package:flutter/material.dart';

class HighlightedKoreanText extends StatelessWidget {
  const HighlightedKoreanText({
    super.key,
    required this.sentence,
    this.start,
    this.end,
    this.textAlign,
    this.highlightBackground,
  });

  final String sentence;
  final int? start, end;
  final TextAlign? textAlign;
  final Color? highlightBackground;

  @override
  Widget build(BuildContext context) {
    final from = start, to = end;
    if (from == null ||
        to == null ||
        from < 0 ||
        to <= from ||
        to > sentence.length) {
      return Text(sentence, textAlign: textAlign);
    }
    final colors = Theme.of(context).colorScheme;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: sentence.substring(0, from)),
          TextSpan(
            text: sentence.substring(from, to),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: colors.primary,
              backgroundColor: highlightBackground ?? colors.primaryContainer,
            ),
          ),
          TextSpan(text: sentence.substring(to)),
        ],
      ),
      textAlign: textAlign,
    );
  }
}
