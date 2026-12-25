import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:platform_client/platform_client.dart';
import 'package:share_plus/share_plus.dart';

import '../assistant/assistant_ui.dart' show assistantRequestId;

const _writing = '$learningApi/writing';

class WritingPage extends StatefulWidget {
  const WritingPage({super.key, required this.api});
  final PlatformClient api;
  @override
  State<WritingPage> createState() => _WritingPageState();
}

class _WritingPageState extends State<WritingPage> {
  final text = TextEditingController();
  final strokes = <int, List<List<Offset>>>{};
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
  List<List<Offset>> get currentStrokes => strokes[index] ?? const [];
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

  void changeStroke(VoidCallback mutate) {
    setState(() {
      mutate();
      if (saved) eventId = assistantRequestId();
      saved = false;
    });
  }

  void draw(Offset absolute, Size size, {required bool start}) {
    if (busy || size.isEmpty) return;
    final point = Offset(
      (absolute.dx / size.width).clamp(0.0, 1.0),
      (absolute.dy / size.height).clamp(0.0, 1.0),
    );
    changeStroke(() {
      final lines = strokes.putIfAbsent(index, () => []);
      if (start || lines.isEmpty) {
        lines.add([point]);
      } else if (lines.last.length < 1500) {
        lines.last.add(point);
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
          Text(
            'Chữ ${index + 1}/${letters.length} · ${letters[index]}',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Tô theo đường viền. Tiến độ được ghi khi bạn hoàn thành tất cả các chữ.',
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 320,
              child: AspectRatio(
                aspectRatio: 1,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final size = Size(box.maxWidth, box.maxHeight);
                    return Semantics(
                      label: 'Ô viết chữ ${letters[index]}',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanDown: (event) =>
                            draw(event.localPosition, size, start: true),
                        onPanUpdate: (event) =>
                            draw(event.localPosition, size, start: false),
                        child: CustomPaint(
                          painter: _WritingPainter(
                            letters[index],
                            currentStrokes.map(List<Offset>.of).toList(),
                            theme.colorScheme,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 8,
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
              TextButton(
                onPressed: working || currentStrokes.isEmpty
                    ? null
                    : () => changeStroke(() => strokes[index]!.removeLast()),
                child: const Text('Hoàn tác nét'),
              ),
              TextButton(
                onPressed: working || currentStrokes.isEmpty
                    ? null
                    : () => changeStroke(() => strokes.remove(index)),
                child: const Text('Xóa nét'),
              ),
            ],
          ),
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
}

bool _isHangul(int code) =>
    (code >= 0x1100 && code <= 0x11ff) ||
    (code >= 0x3130 && code <= 0x318f) ||
    (code >= 0xa960 && code <= 0xa97f) ||
    (code >= 0xac00 && code <= 0xd7ff) ||
    (code >= 0xffa0 && code <= 0xffdc);

class _WritingPainter extends CustomPainter {
  const _WritingPainter(this.letter, this.strokes, this.colors);
  final String letter;
  final List<List<Offset>> strokes;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = colors.surfaceContainerLow);
    final grid = Paint()
      ..color = colors.outlineVariant
      ..style = PaintingStyle.stroke;
    canvas.drawRect(bounds.deflate(0.5), grid);
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      grid,
    );
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      grid,
    );

    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = colors.onSurfaceVariant;
    final painter = TextPainter(
      text: TextSpan(
        text: letter,
        style: TextStyle(
          fontSize: size.shortestSide * .66,
          foreground: outline,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.saveLayer(bounds, Paint());
    painter.paint(
      canvas,
      Offset(
        (size.width - painter.width) / 2,
        (size.height - painter.height) / 2,
      ),
    );
    final dots = <Offset>[
      for (double y = 1; y < size.height; y += 4)
        for (double x = 1; x < size.width; x += 4) Offset(x, y),
    ];
    canvas.saveLayer(bounds, Paint()..blendMode = BlendMode.dstIn);
    canvas.drawPoints(
      ui.PointMode.points,
      dots,
      Paint()
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    canvas.restore();
    painter.dispose();

    final ink = Paint()
      ..color = colors.primary
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final line in strokes) {
      canvas.drawPoints(ui.PointMode.polygon, [
        for (final point in line)
          Offset(point.dx * size.width, point.dy * size.height),
      ], ink);
      if (line.length == 1) {
        canvas.drawCircle(
          Offset(line.first.dx * size.width, line.first.dy * size.height),
          2.25,
          ink,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_WritingPainter oldDelegate) =>
      oldDelegate.letter != letter || oldDelegate.strokes != strokes;
}
