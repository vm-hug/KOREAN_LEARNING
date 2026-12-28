import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import '../assistant/assistant_ui.dart' show assistantRequestId;

class SkillsPage extends StatelessWidget {
  const SkillsPage({super.key});

  @override
  Widget build(BuildContext context) => LearningContent(
    title: 'Luyện kỹ năng',
    children: [
      for (final item in const [
        (
          '/skills/writing',
          'Luyện viết Hangul',
          'Tô theo mẫu và tải phiếu luyện viết PDF.',
          Icons.draw_outlined,
        ),
        (
          '/skills/listening',
          'Nghe và chép chính tả',
          'Nghe tiếng Hàn, nhập lại và xem phần khác biệt.',
          Icons.headphones,
        ),
        (
          '/skills/sentence',
          'Sắp xếp câu',
          'Xếp các thẻ thành câu tiếng Hàn hoàn chỉnh.',
          Icons.reorder,
        ),
        (
          '/skills/grammar',
          'Ngữ pháp',
          'Học cấu trúc, kính ngữ, cách chia và làm bài tập.',
          Icons.menu_book_outlined,
        ),
        (
          '/skills/stories',
          'Truyện tiếng Hàn',
          'Đọc từng đoạn, tra từ và làm câu hỏi đọc hiểu.',
          Icons.auto_stories_outlined,
        ),
        (
          '/skills/topik',
          'Luyện TOPIK',
          'Làm đề tính giờ và xem gợi ý ôn theo kết quả.',
          Icons.timer_outlined,
        ),
        (
          '/skills/weekly',
          'Kiểm tra tuần',
          'Làm đề từ các từ bạn đã ôn và xem lại lỗi.',
          Icons.fact_check_outlined,
        ),
      ])
        Card(
          child: ListTile(
            leading: Icon(item.$4),
            title: Text(item.$2),
            subtitle: Text(item.$3),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(item.$1),
          ),
        ),
    ],
  );
}

class SkillCatalogPage extends StatefulWidget {
  const SkillCatalogPage({super.key, required this.api, required this.kind});
  final PlatformClient api;
  final String kind;
  @override
  State<SkillCatalogPage> createState() => _SkillCatalogPageState();
}

class _SkillCatalogPageState extends State<SkillCatalogPage> {
  String? level;
  late Future<List<Json>> data = load();
  bool get grammar => widget.kind == 'grammar';
  bool get listening => widget.kind == 'listening';

  Future<List<Json>> load() => widget.api.getList(
    grammar ? '$learningApi/grammar/lessons' : '$learningApi/exercises',
    query: {
      if (!grammar) 'skill': listening ? 'LISTENING' : 'SENTENCE',
      if (level != null) 'level': level,
    },
  );

  void refresh() {
    setState(() {
      data = load();
    });
  }

  @override
  Widget build(BuildContext context) => LearningContent(
    title: grammar
        ? 'Ngữ pháp'
        : listening
        ? 'Nghe và chép chính tả'
        : 'Sắp xếp câu',
    children: [
      DropdownButtonFormField<String>(
        initialValue: level ?? '',
        decoration: const InputDecoration(labelText: 'Trình độ'),
        items: [
          const DropdownMenuItem(value: '', child: Text('Tất cả')),
          for (final entry in learningLevels.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value)),
        ],
        onChanged: (value) => setState(() {
          level = value == '' ? null : value;
          data = load();
        }),
      ),
      const SizedBox(height: 12),
      LearningLoad(
        future: data,
        retry: refresh,
        builder: (rows) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (rows.isEmpty) const Text('Chưa có bài tập ở trình độ này.'),
            for (final row in rows)
              Card(
                child: ListTile(
                  title: Text(
                    (grammar ? row['title'] : row['prompt']) as String,
                  ),
                  subtitle: Text(
                    [
                      learningLevels[row['level']] ?? '',
                      if (grammar) row['topic'] as String,
                      if (row['completedAt'] != null) 'Đã hoàn thành',
                      if (listening && row['audioAvailable'] != true)
                        'Audio chưa khả dụng',
                    ].join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await context.push(
                      grammar
                          ? '/skills/grammar/${row['id']}'
                          : '/skills/exercises/${row['id']}',
                    );
                    if (mounted && grammar) refresh();
                  },
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class GrammarLessonPage extends StatefulWidget {
  const GrammarLessonPage({super.key, required this.api, required this.id});
  final PlatformClient api;
  final String id;
  @override
  State<GrammarLessonPage> createState() => _GrammarLessonPageState();
}

class _GrammarLessonPageState extends State<GrammarLessonPage> {
  late Future<Json> data = load();
  bool busy = false;
  String? error;
  String get path => '$learningApi/grammar/lessons/${widget.id}';
  Future<Json> load() => widget.api.get(path);

  Future<void> complete(Json row) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final lesson = await widget.api.post('$path/complete');
      if (mounted) {
        setState(() {
          data = Future.value({...row, 'lesson': lesson});
        });
      }
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: data,
    retry: () => setState(() {
      data = load();
    }),
    builder: (row) {
      final lesson = row['lesson'] as Json;
      return LearningContent(
        title: lesson['title'] as String,
        children: [
          Text('${learningLevels[lesson['level']]} · ${lesson['topic']}'),
          const SizedBox(height: 12),
          SelectableText(lesson['explanationVi'] as String),
          const SizedBox(height: 16),
          Text('Ví dụ', style: Theme.of(context).textTheme.titleLarge),
          for (final example in jsonItems(lesson['examples']))
            Card(
              child: ListTile(
                title: Text(example['korean'] as String),
                subtitle: Text(example['vietnamese'] as String),
              ),
            ),
          const SizedBox(height: 12),
          if ((lesson['relatedWords'] as List?) case final related?
              when related.isNotEmpty) ...[
            Text(
              'Tra từ liên quan',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final word in related.cast<String>())
                  ActionChip(
                    label: Text(word),
                    onPressed: () => context.push(
                      Uri(
                        path: '/dictionary',
                        queryParameters: {'q': word},
                      ).toString(),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Text('Bài tập', style: Theme.of(context).textTheme.titleLarge),
          for (final exercise in jsonItems(row['exercises']))
            ListTile(
              title: Text(exercise['prompt'] as String),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/skills/exercises/${exercise['id']}'),
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: busy || lesson['completedAt'] != null
                  ? null
                  : () => complete(row),
              child: Text(
                lesson['completedAt'] != null
                    ? 'Đã hoàn thành'
                    : 'Đánh dấu hoàn thành',
              ),
            ),
          ),
        ],
      );
    },
  );
}

class SkillExercisePage extends StatefulWidget {
  const SkillExercisePage({super.key, required this.api, required this.id});
  final PlatformClient api;
  final String id;
  @override
  State<SkillExercisePage> createState() => _SkillExercisePageState();
}

class _SkillExercisePageState extends State<SkillExercisePage> {
  final input = TextEditingController();
  final player = AudioPlayer();
  late final StreamSubscription<void> completion;
  late Future<Json> content = load();
  final selected = <String>[];
  final undo = <List<String>>[];
  Json? feedback;
  String? error;
  String eventId = assistantRequestId();
  bool busy = false;
  bool playing = false;
  bool listened = false;
  double speed = 1;

  @override
  void initState() {
    super.initState();
    completion = player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          playing = false;
          listened = true;
        });
      }
    });
  }

  @override
  void dispose() {
    unawaited(completion.cancel());
    unawaited(player.dispose());
    input.dispose();
    super.dispose();
  }

  String get path => '$learningApi/exercises/${widget.id}';
  Future<Json> load() => widget.api.get(path);

  Future<void> play(int version) async {
    setState(() {
      playing = true;
      error = null;
    });
    try {
      final data = await widget.api.getBytes(
        '$path/audio',
        query: {'version': version},
      );
      if (!mounted) return;
      await player.play(BytesSource(data, mimeType: 'audio/wav'));
      await player.setPlaybackRate(speed);
    } catch (failure) {
      if (mounted) {
        setState(() {
          playing = false;
          error = failure is ClientFailure
              ? failure.message
              : 'Trình duyệt hoặc thiết bị chưa phát được audio. Hãy thử lại.';
        });
      }
    }
  }

  void changed() {
    eventId = assistantRequestId();
    feedback = null;
    error = null;
  }

  void editOrder(VoidCallback change) => setState(() {
    undo.add(List.of(selected));
    change();
    changed();
  });

  void reorder(String dragged, String before) {
    editOrder(() {
      selected.remove(dragged);
      selected.insert(selected.indexOf(before), dragged);
    });
  }

  Future<void> submit(Json exercise, bool sentence) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.api.post('$path/attempts', {
        'eventId': eventId,
        'version': exercise['version'],
        if (sentence)
          'tokenIds': List<String>.of(selected)
        else
          'text': input.text,
      });
      if (mounted) setState(() => feedback = result);
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: content,
    retry: () => setState(() => content = load()),
    builder: (exercise) {
      final sentence = exercise['skill'] == 'SENTENCE';
      final listening = exercise['skill'] == 'LISTENING';
      final tokens = {
        for (final token in jsonItems(exercise['tokens']))
          token['id'] as String: token['text'] as String,
      };
      final sent = feedback != null;
      final ready = sentence
          ? selected.length == tokens.length
          : input.text.trim().isNotEmpty;
      return LearningContent(
        maxWidth: 680,
        title: sentence
            ? 'Xếp câu'
            : listening
            ? 'Nghe chép'
            : 'Bài tập ngữ pháp',
        children: [
          Text(
            exercise['prompt'] as String,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 14),
          if (listening)
            if (exercise['audioAvailable'] == true)
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: playing
                        ? null
                        : () => play(exercise['version'] as int),
                    icon: const Icon(Icons.volume_up_outlined),
                    label: Text(
                      playing
                          ? 'Đang phát…'
                          : listened
                          ? 'Nghe lại'
                          : 'Nghe',
                    ),
                  ),
                  DropdownButton<double>(
                    value: speed,
                    hint: const Text('Tốc độ'),
                    items: [
                      for (final rate in [.75, 1.0, 1.25])
                        DropdownMenuItem(value: rate, child: Text('$rate×')),
                    ],
                    onChanged: playing
                        ? null
                        : (rate) => setState(() => speed = rate ?? 1),
                  ),
                ],
              )
            else
              const Text(
                'Audio tiếng Hàn chưa khả dụng. Chọn bài khác để tiếp tục.',
              ),
          if (exercise['audioCredit'] case final String credit)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(credit, style: Theme.of(context).textTheme.bodySmall),
            ),
          if (sentence) ...[
            Text(
              selected.isEmpty
                  ? 'Chạm thẻ bên dưới theo thứ tự bạn chọn.'
                  : 'Câu của bạn',
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final id in selected)
                  DragTarget<String>(
                    onWillAcceptWithDetails: (item) => !busy && item.data != id,
                    onAcceptWithDetails: (item) => reorder(item.data, id),
                    builder: (context, candidates, rejected) =>
                        LongPressDraggable<String>(
                          data: id,
                          maxSimultaneousDrags: busy ? 0 : 1,
                          feedback: Material(
                            elevation: 3,
                            child: Chip(label: Text(tokens[id]!)),
                          ),
                          child: InputChip(
                            key: ValueKey('selected-$id'),
                            label: Text(tokens[id]!),
                            selected: candidates.isNotEmpty,
                            onDeleted: busy
                                ? null
                                : () => editOrder(() => selected.remove(id)),
                          ),
                        ),
                  ),
              ],
            ),
            const Divider(height: 28),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in tokens.entries)
                  if (!selected.contains(entry.key))
                    ActionChip(
                      key: ValueKey(entry.key),
                      label: Text(entry.value),
                      onPressed: busy
                          ? null
                          : () => editOrder(() => selected.add(entry.key)),
                    ),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: undo.isEmpty || busy
                      ? null
                      : () => setState(() {
                          selected
                            ..clear()
                            ..addAll(undo.removeLast());
                          changed();
                        }),
                  child: const Text('Hoàn tác'),
                ),
                TextButton(
                  onPressed: selected.isEmpty || busy
                      ? null
                      : () => editOrder(selected.clear),
                  child: const Text('Đặt lại'),
                ),
              ],
            ),
          ] else
            TextField(
              controller: input,
              enabled: !busy,
              maxLength: 250,
              onChanged: (_) => setState(changed),
              decoration: const InputDecoration(labelText: 'Nhập chữ Hàn'),
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: busy || sent || !ready || (listening && !listened)
                  ? null
                  : () => submit(exercise, sentence),
              child: Text(busy ? 'Đang chấm…' : 'Nộp câu trả lời'),
            ),
          ),
          if (feedback case final result?)
            Card(
              child: ListTile(
                leading: Icon(
                  result['correct'] == true
                      ? Icons.check_circle_outline
                      : Icons.error_outline,
                ),
                title: Text(
                  result['correct'] == true ? 'Chính xác' : 'Chưa chính xác',
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Đáp án · ${result['expected']}'),
                    if (!sentence && result['correct'] != true)
                      Text(
                        'Khác từ vị trí ${(result['differenceAt'] as int) + 1} khi bỏ qua khoảng trắng và dấu câu.',
                      ),
                    Text(result['explanation'] as String),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
