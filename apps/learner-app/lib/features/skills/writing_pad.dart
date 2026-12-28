part of 'writing_page.dart';

enum _InkColor {
  blue('Mực xanh dương'),
  graphite('Mực than'),
  green('Mực xanh lá'),
  pink('Mực hồng');

  const _InkColor(this.label);
  final String label;

  Color resolve(ColorScheme colors) {
    final dark = colors.brightness == Brightness.dark;
    return switch (this) {
      blue => colors.primary,
      graphite => colors.onSurface,
      green => dark ? const Color(0xFF65E7B8) : const Color(0xFF08765B),
      pink => dark ? const Color(0xFFFF9DBB) : const Color(0xFFB62455),
    };
  }
}

enum _PenWidth {
  fine(.013),
  broad(.027);

  const _PenWidth(this.ratio);
  final double ratio;
}

class _InkStroke {
  _InkStroke(this.ink, this.width, Offset first) : points = [first];

  final _InkColor ink;
  final _PenWidth width;
  final List<Offset> points;
}

class _WritingDraft {
  _WritingDraft(this.strokes, this.ink, this.pen);

  final List<_InkStroke> strokes;
  _InkColor ink;
  _PenWidth pen;
}

class _WritingPad extends StatefulWidget {
  const _WritingPad({required this.letter, required this.draft});

  final String letter;
  final _WritingDraft draft;

  @override
  State<_WritingPad> createState() => _WritingPadState();
}

class _WritingPadState extends State<_WritingPad> {
  int? pointer;
  _WritingDraft get draft => widget.draft;

  Offset normalize(Offset point, double side) => Offset(
    (point.dx / side).clamp(0.0, 1.0),
    (point.dy / side).clamp(0.0, 1.0),
  );

  void start(PointerDownEvent event, double side) {
    if (pointer != null || event.buttons & kPrimaryButton == 0) return;
    setState(() {
      pointer = event.pointer;
      draft.strokes.add(
        _InkStroke(draft.ink, draft.pen, normalize(event.localPosition, side)),
      );
    });
  }

  void move(PointerMoveEvent event, double side) {
    if (pointer != event.pointer) return;
    final points = draft.strokes.last.points;
    final next = normalize(event.localPosition, side);
    if (points.length >= 1500 || next == points.last) return;
    setState(() => points.add(next));
  }

  void finish(PointerEvent event) {
    if (pointer == event.pointer) setState(() => pointer = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canEdit = draft.strokes.isNotEmpty && pointer == null;
    return Dialog(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      constraints: const BoxConstraints(maxWidth: 496),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final side = math.min(
            math.min(352.0, bounds.maxWidth - 32),
            math.max(152.0, bounds.maxHeight - 218),
          );
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Viết chữ ${widget.letter}',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng và giữ nét',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Center(child: paper(theme, side)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 18,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Màu mực', style: theme.textTheme.labelMedium),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final color in _InkColor.values)
                              Tooltip(
                                message: color.label,
                                child: IconButton(
                                  isSelected: draft.ink == color,
                                  onPressed: () =>
                                      setState(() => draft.ink = color),
                                  icon: Icon(
                                    Icons.circle,
                                    color: color.resolve(colors),
                                  ),
                                  selectedIcon: Icon(
                                    Icons.check_circle,
                                    color: color.resolve(colors),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Cỡ bút', style: theme.textTheme.labelMedium),
                        const SizedBox(height: 3),
                        SegmentedButton<_PenWidth>(
                          segments: const [
                            ButtonSegment(
                              value: _PenWidth.fine,
                              label: Text('Nhỏ'),
                            ),
                            ButtonSegment(
                              value: _PenWidth.broad,
                              label: Text('To'),
                            ),
                          ],
                          selected: {draft.pen},
                          showSelectedIcon: false,
                          onSelectionChanged: (value) =>
                              setState(() => draft.pen = value.single),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Hoàn tác nét',
                      onPressed: canEdit
                          ? () => setState(draft.strokes.removeLast)
                          : null,
                      icon: const Icon(Icons.undo),
                    ),
                    IconButton(
                      tooltip: 'Xóa hết nét',
                      onPressed: canEdit
                          ? () => setState(draft.strokes.clear)
                          : null,
                      icon: const Icon(Icons.delete_sweep_outlined),
                    ),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.check),
                      label: const Text('Xong'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget paper(ThemeData theme, double side) {
    final colors = theme.colorScheme;
    return Semantics(
      label: 'Ô viết chữ ${widget.letter}',
      child: SizedBox.square(
        dimension: side,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: MouseRegion(
            cursor: SystemMouseCursors.precise,
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              // The sheet owns the drag even when the dialog needs to scroll.
              gestures: {
                EagerGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      EagerGestureRecognizer
                    >(EagerGestureRecognizer.new, (_) {}),
              },
              child: Listener(
                key: const ValueKey('writing-canvas'),
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) => start(event, side),
                onPointerMove: (event) => move(event, side),
                onPointerUp: finish,
                onPointerCancel: finish,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: CustomPaint(
                        painter: _WritingGuide(
                          widget.letter,
                          colors,
                          theme.textTheme.headlineLarge!,
                        ),
                      ),
                    ),
                    RepaintBoundary(
                      child: CustomPaint(
                        painter: _InkPainter(List.of(draft.strokes), colors),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WritingGuide extends CustomPainter {
  const _WritingGuide(this.letter, this.colors, this.style);

  final String letter;
  final ColorScheme colors;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = colors.surfaceContainerLow);
    final grid = Paint()
      ..color = colors.outlineVariant
      ..style = PaintingStyle.stroke;
    canvas.drawRect(bounds.deflate(.5), grid);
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
      ..strokeWidth = 1.6
      ..color = colors.onSurfaceVariant.withValues(alpha: .55);
    final painter = TextPainter(
      text: TextSpan(
        text: letter,
        style: style.copyWith(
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
    canvas.saveLayer(bounds, Paint()..blendMode = BlendMode.dstIn);
    canvas.drawPoints(
      ui.PointMode.points,
      [
        for (double y = 1; y < size.height; y += 4)
          for (double x = 1; x < size.width; x += 4) Offset(x, y),
      ],
      Paint()
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    canvas.restore();
    painter.dispose();
  }

  @override
  bool shouldRepaint(_WritingGuide oldDelegate) =>
      oldDelegate.letter != letter ||
      oldDelegate.colors != colors ||
      oldDelegate.style != style;
}

class _InkPainter extends CustomPainter {
  const _InkPainter(this.strokes, this.colors);

  final List<_InkStroke> strokes;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    Offset scale(Offset point) =>
        Offset(point.dx * size.width, point.dy * size.height);
    final ink = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final stroke in strokes) {
      final first = scale(stroke.points.first);
      ink
        ..color = stroke.ink.resolve(colors)
        ..strokeWidth = math.max(1, stroke.width.ratio * size.shortestSide);
      if (stroke.points.length == 1) {
        ink.style = PaintingStyle.fill;
        canvas.drawCircle(first, ink.strokeWidth / 2, ink);
      } else {
        final path = Path()..moveTo(first.dx, first.dy);
        for (final normalized in stroke.points.skip(1)) {
          final point = scale(normalized);
          path.lineTo(point.dx, point.dy);
        }
        ink.style = PaintingStyle.stroke;
        canvas.drawPath(path, ink);
      }
    }
  }

  @override
  bool shouldRepaint(_InkPainter oldDelegate) =>
      oldDelegate.strokes != strokes || oldDelegate.colors != colors;
}
