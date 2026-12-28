import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:platform_client/platform_client.dart';
import 'package:share_plus/share_plus.dart';

import '../assistant/assistant_ui.dart' show assistantRequestId;

part 'writing_pad.dart';

const _writing = '$learningApi/writing';

class WritingPage extends StatefulWidget {
  const WritingPage({super.key, required this.api});
  final PlatformClient api;
  @override
  State<WritingPage> createState() => _WritingPageState();
}

class _WritingPageState extends State<WritingPage> {
  final text = TextEditingController();
  final strokes = <int, List<_InkStroke>>{};
  _InkColor ink = _InkColor.blue;
  _PenWidth pen = _PenWidth.fine;
  late final Future<Map<String, String>> decks = loadDecks();
  String? deck;
  String? current;
  List<String> samples = [];
  int index = 0;
  int repetitions = 4;
  int cell = 16;
  bool loading = false;
  bool busy = false;
  bool saved = false;
  String? error;
  String eventId = assistantRequestId();

  List<String> get glyphs =>
      (current ?? '').runes.where(_isHangul).map(String.fromCharCode).toList();
  bool get traced =>
      glyphs.isNotEmpty &&
      List<int>.generate(
        glyphs.length,
        (i) => i,
      ).every((i) => strokes[i]?.isNotEmpty == true);
  bool get working => busy || loading;

  @override
  void initState() {
    super.initState();
    loadTemplates();
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<Map<String, String>> loadDecks() async {
    final sources = await (
      widget.api.get('$learningApi/decks', query: {'size': 100}),
      widget.api.get('$learningApi/catalog/decks', query: {'size': 100}),
    ).wait;
    return {
      for (final row in [
        ...jsonItems(sources.$1['items']),
        ...jsonItems(sources.$2['items']),
      ])
        if (row['canStudy'] == true)
          row['id'] as String: row['title'] as String,
    };
  }

  Future<void> loadTemplates({String? custom}) async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.get(
        '$_writing/templates',
        query: {if (deck != null) 'deckId': deck, 'text': ?custom},
      );
      if (!mounted) return;
      setState(() {
        samples = (result['texts'] as List).cast<String>();
        choose(samples.firstOrNull);
      });
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void choose(String? value) {
    current = value;
    strokes.clear();
    index = 0;
    saved = false;
    eventId = assistantRequestId();
  }

  Future<void> openPad(int position, String letter) async {
    final original = strokes[position] ?? const <_InkStroke>[];
    final draft = _WritingDraft(List.of(original), ink, pen);
    FocusScope.of(context).unfocus();
    await showDialog<void>(
      context: context,
      barrierLabel: 'Đóng khung viết',
      barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: .58),
      builder: (_) => _WritingPad(letter: letter, draft: draft),
    );
    if (!mounted) return;
    setState(() {
      index = position;
      ink = draft.ink;
      pen = draft.pen;
      if (!listEquals(original, draft.strokes)) {
        if (draft.strokes.isEmpty) {
          strokes.remove(position);
        } else {
          strokes[position] = List.unmodifiable(draft.strokes);
        }
        if (saved) eventId = assistantRequestId();
        saved = false;
      }
    });
  }

  Future<void> save() => run(() async {
    await widget.api.post('$_writing/attempts', {
      'eventId': eventId,
      'deckId': deck,
      'text': current,
      'characterCount': glyphs.length,
    });
    if (mounted) setState(() => saved = true);
  });

  Future<void> exportPdf(BuildContext button) => run(() async {
    final render = button.findRenderObject() as RenderBox?;
    final origin = render == null
        ? null
        : render.localToGlobal(Offset.zero) & render.size;
    final bytes = await widget.api.postBytes('$_writing/worksheets', {
      'deckId': deck,
      'text': current,
      'repetitions': repetitions,
      'cellMm': cell,
    });
    if (!mounted) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/pdf')],
        fileNameOverrides: const ['hangul-worksheet.pdf'],
        sharePositionOrigin: origin,
        downloadFallbackEnabled: true,
      ),
    );
  });

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final letters = glyphs;
    return LearningContent(
      title: 'Luyện viết Hangul',
      maxWidth: 680,
      children: [
        FutureBuilder(
          future: decks,
          builder: (context, snapshot) => DropdownButtonFormField<String>(
            initialValue: deck ?? '',
            decoration: const InputDecoration(labelText: 'Nguồn luyện viết'),
            items: [
              const DropdownMenuItem(
                value: '',
                child: Text('Mẫu có sẵn hoặc tự nhập'),
              ),
              for (final entry in (snapshot.data ?? <String, String>{}).entries)
                DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            isExpanded: true,
            onChanged: working
                ? null
                : (value) {
                    setState(() {
                      deck = value == '' ? null : value;
                      choose(null);
                    });
                    loadTemplates();
                  },
          ),
        ),
        if (deck == null)
          TextField(
            controller: text,
            enabled: !working,
            maxLength: 80,
            decoration: InputDecoration(
              labelText: 'Từ hoặc câu tiếng Hàn tự nhập',
              suffixIcon: IconButton(
                tooltip: 'Dùng văn bản này',
                onPressed: working
                    ? null
                    : () => loadTemplates(custom: text.text),
                icon: const Icon(Icons.check),
              ),
            ),
            onSubmitted: working
                ? null
                : (value) => loadTemplates(custom: value),
          ),
        if (loading) const LinearProgressIndicator(),
        if (samples.isNotEmpty)
          Wrap(
            spacing: 8,
            children: [
              for (final sample in samples)
                ChoiceChip(
                  label: Text(sample),
                  selected: sample == current,
                  onSelected: working
                      ? null
                      : (selected) {
                          if (selected && current != sample) {
                            setState(() => choose(sample));
                          }
                        },
                ),
            ],
          )
        else if (!loading && deck != null)
          const Text('Bộ thẻ này chưa có nội dung Hangul phù hợp.'),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (letters.isNotEmpty) ...[
          const SizedBox(height: 12),
          practice(letters),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: working || !traced || saved ? null : save,
              child: Text(saved ? 'Đã lưu luyện viết' : 'Lưu luyện viết'),
            ),
          ),
          const Divider(height: 32),
          Text('Phiếu luyện viết PDF', style: theme.textTheme.titleMedium),
          Wrap(
            spacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Số ô tự viết'),
              DropdownButton<int>(
                value: repetitions,
                onChanged: working
                    ? null
                    : (value) => setState(() => repetitions = value ?? 4),
                items: [
                  for (final n in [2, 4, 6, 8])
                    DropdownMenuItem(value: n, child: Text('$n')),
                ],
              ),
              const Text('Cỡ ô'),
              DropdownButton<int>(
                value: cell,
                onChanged: working
                    ? null
                    : (value) => setState(() => cell = value ?? 16),
                items: [
                  for (final n in [12, 16, 22, 28])
                    DropdownMenuItem(value: n, child: Text('$n mm')),
                ],
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Builder(
              builder: (button) => OutlinedButton.icon(
                onPressed: working ? null : () => exportPdf(button),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Xuất PDF'),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget practice(List<String> letters) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final letter = letters[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Chữ ${index + 1}/${letters.length}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      '${strokes.length}/${letters.length} đã viết',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Material(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: working ? null : () => openPad(index, letter),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Container(
                            constraints: const BoxConstraints(
                              minWidth: 60,
                              minHeight: 60,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              letter,
                              style: theme.textTheme.headlineMedium,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Mở khung viết',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.edit_outlined,
                            color: colors.onPrimaryContainer,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (letters.length > 1)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'Chữ trước',
                        onPressed: working || index == 0
                            ? null
                            : () => setState(() => index--),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        tooltip: 'Chữ tiếp theo',
                        onPressed: working || index + 1 == letters.length
                            ? null
                            : () => setState(() => index++),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text('Bài viết của bạn', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (strokes.isEmpty)
          Text(
            'Nét viết sẽ hiện ở đây.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var position = 0; position < letters.length; position++)
                if (strokes[position] case final drawing?)
                  Tooltip(
                    message: 'Viết lại chữ ${letters[position]}',
                    child: Material(
                      color: colors.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: working
                            ? null
                            : () => openPad(position, letters[position]),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox.square(
                                key: ValueKey('writing-preview-$position'),
                                dimension: 64,
                                child: CustomPaint(
                                  painter: _InkPainter(drawing, colors),
                                ),
                              ),
                              Text(
                                letters[position],
                                style: theme.textTheme.labelMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
      ],
    );
  }
}

bool _isHangul(int code) =>
    (code >= 0x1100 && code <= 0x11ff) ||
    (code >= 0x3130 && code <= 0x318f) ||
    (code >= 0xa960 && code <= 0xa97f) ||
    (code >= 0xac00 && code <= 0xd7ff) ||
    (code >= 0xffa0 && code <= 0xffdc);
