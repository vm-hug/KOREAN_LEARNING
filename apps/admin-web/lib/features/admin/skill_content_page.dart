import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:platform_client/platform_client.dart';

const _grammar = '$learningApi/admin/grammar';
const _exercises = '$learningApi/admin/exercises';
const _types = {
  'SENTENCE': 'Xếp câu',
  'LISTENING': 'Nghe chép',
  'GRAMMAR': 'Bài tập ngữ pháp',
};

class SkillContentPage extends StatefulWidget {
  const SkillContentPage({super.key, required this.api, required this.isAdmin});
  final PlatformClient api;
  final bool isAdmin;
  @override
  State<SkillContentPage> createState() => _SkillContentPageState();
}

class _SkillContentPageState extends State<SkillContentPage> {
  late Future<(List<Json>, List<Json>)> data = load();
  bool exerciseTab = false;
  bool busy = false;
  String? failure;

  Future<(List<Json>, List<Json>)> load() =>
      (widget.api.getList(_grammar), widget.api.getList(_exercises)).wait;
  void refresh() => setState(() => data = load());

  Future<void> save(String base, Json? record, Json draft) async {
    if (record == null) {
      await widget.api.post(base, draft);
    } else {
      await widget.api.put('$base/${record['id']}', {
        ...draft,
        'version': record['version'],
      });
    }
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      failure = null;
    });
    try {
      await action();
      if (mounted) refresh();
    } catch (error) {
      if (mounted) setState(() => failure = apiMessage(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> lessonForm([Json? lesson]) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => _LessonEditor(
        lesson: lesson,
        onSave: (draft) => save(_grammar, lesson, draft),
      ),
    );
    if (result == true && mounted) refresh();
  }

  Future<void> exerciseForm(List<Json> lessons, [Json? row]) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => _ExerciseEditor(
        lessons: lessons,
        row: row,
        onSave: (draft) => save(_exercises, row?['exercise'] as Json?, draft),
      ),
    );
    if (result == true && mounted) refresh();
  }

  Future<void> audio(Json exercise) async {
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'WAV PCM',
            extensions: ['wav'],
            mimeTypes: ['audio/wav', 'audio/x-wav'],
          ),
        ],
      );
      if (file == null || !mounted) return;
      if (await file.length() > 3000000) {
        throw ClientFailure('Audio WAV tối đa 3 MB.');
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      await run(() async {
        await widget.api.uploadWav(
          '$_exercises/${exercise['id']}/audio',
          bytes,
          file.name,
          version: exercise['version'] as int,
        );
      });
    } catch (error) {
      if (mounted) setState(() => failure = apiMessage(error));
    }
  }

  Map<String, String> transitions(String status) {
    return {
      if (status == 'DRAFT') 'IN_REVIEW': 'Gửi duyệt',
      if (widget.isAdmin && (status == 'DRAFT' || status == 'IN_REVIEW'))
        'PUBLISHED': 'Xuất bản',
      if (status == 'IN_REVIEW' || widget.isAdmin && status != 'DRAFT')
        'DRAFT': 'Đưa về nháp',
      if (widget.isAdmin && status == 'PUBLISHED' || status == 'DRAFT')
        'ARCHIVED': 'Lưu trữ',
    };
  }

  Widget actions(
    String path,
    Json row,
    String status, {
    required VoidCallback edit,
    VoidCallback? upload,
    VoidCallback? synthesize,
  }) => Wrap(
    spacing: 6,
    children: [
      if (status == 'DRAFT')
        TextButton(onPressed: busy ? null : edit, child: const Text('Sửa')),
      if (status == 'DRAFT' && upload != null)
        TextButton(
          onPressed: busy ? null : upload,
          child: const Text('Tải WAV'),
        ),
      if (status == 'DRAFT' && synthesize != null)
        TextButton(
          onPressed: busy ? null : synthesize,
          child: const Text('Tạo giọng Hàn'),
        ),
      for (final entry in transitions(status).entries)
        TextButton(
          onPressed: busy
              ? null
              : () => run(() async {
                  await widget.api.patch('$path/${row['id']}/status', {
                    'status': entry.key,
                    'version': row['version'],
                  });
                }),
          child: Text(entry.value),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: data,
    retry: refresh,
    builder: (value) {
      final (lessons, exercises) = value;
      return LearningContent(
        title: 'Học liệu kỹ năng',
        actions: [
          FilledButton.icon(
            icon: const Icon(Icons.add),
            onPressed: busy
                ? null
                : () => exerciseTab ? exerciseForm(lessons) : lessonForm(),
            label: Text(exerciseTab ? 'Tạo bài tập' : 'Tạo bài ngữ pháp'),
          ),
          TextButton(
            onPressed: busy ? null : refresh,
            child: const Text('Làm mới'),
          ),
        ],
        children: [
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Ngữ pháp'),
                selected: !exerciseTab,
                onSelected: (_) => setState(() => exerciseTab = false),
              ),
              ChoiceChip(
                label: const Text('Bài tập'),
                selected: exerciseTab,
                onSelected: (_) => setState(() => exerciseTab = true),
              ),
            ],
          ),
          if (failure != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                failure!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (busy) const LinearProgressIndicator(),
          if (!exerciseTab)
            for (final lesson in lessons)
              Card(
                child: ListTile(
                  title: Text(lesson['title'] as String),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(learningLevels[lesson['level']] ?? ''),
                          SeoulPill(
                            publicationLabels[lesson['status']] ?? '',
                            status: lesson['status'] as String?,
                          ),
                        ],
                      ),
                      actions(
                        _grammar,
                        lesson,
                        lesson['status'] as String,
                        edit: () => lessonForm(lesson),
                      ),
                    ],
                  ),
                ),
              )
          else
            for (final row in exercises)
              Builder(
                builder: (context) {
                  final exercise = row['exercise'] as Json;
                  final listening = exercise['skill'] == 'LISTENING';
                  return Card(
                    child: ListTile(
                      title: Text(exercise['prompt'] as String),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SeoulPill(
                            publicationLabels[row['status']] ?? '',
                            status: row['status'] as String?,
                          ),
                          Text(
                            [
                              _types[exercise['skill']],
                              learningLevels[exercise['level']],
                              if (listening)
                                exercise['audioAvailable'] == true
                                    ? 'Có audio'
                                    : 'Thiếu audio',
                            ].join(' · '),
                          ),
                          actions(
                            _exercises,
                            exercise,
                            row['status'] as String,
                            edit: () => exerciseForm(lessons, row),
                            upload: listening ? () => audio(exercise) : null,
                            synthesize: row['canSynthesize'] == true
                                ? () async {
                                    if (!await confirmLearning(
                                          context,
                                          'Gửi đáp án mẫu tới Google Cloud để tạo giọng Hàn?',
                                        ) ||
                                        !mounted) {
                                      return;
                                    }
                                    await run(() async {
                                      final id = exercise['id'];
                                      final version = exercise['version'];
                                      await widget.api.post(
                                        '$_exercises/$id/audio/synthesize?version=$version',
                                      );
                                    });
                                  }
                                : null,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
        ],
      );
    },
  );
}

class _LessonEditor extends StatefulWidget {
  const _LessonEditor({this.lesson, required this.onSave});
  final Json? lesson;
  final Future<void> Function(Json) onSave;
  @override
  State<_LessonEditor> createState() => _LessonEditorState();
}

class _LessonEditorState extends State<_LessonEditor> {
  late final title = TextEditingController(
    text: widget.lesson?['title'] as String?,
  );
  late final topic = TextEditingController(
    text: widget.lesson?['topic'] as String?,
  );
  late final explanation = TextEditingController(
    text: widget.lesson?['explanationVi'] as String?,
  );
  late final examples = TextEditingController(
    text: jsonItems(
      widget.lesson?['examples'],
    ).map((item) => "${item['korean']} | ${item['vietnamese']}").join('\n'),
  );
  late final related = TextEditingController(
    text: (widget.lesson?['relatedWords'] as List?)?.join('\n'),
  );
  late String level = widget.lesson?['level'] as String? ?? 'BEGINNER';

  @override
  void dispose() {
    for (final controller in [title, topic, explanation, examples, related]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LearningDialog(
    title: widget.lesson == null ? 'Tạo bài ngữ pháp' : 'Sửa bài ngữ pháp',
    fields: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _field(title, 'Tiêu đề', limit: 120),
        _field(topic, 'Chủ đề', limit: 80),
        _level(level, (value) => level = value),
        _field(explanation, 'Giải thích tiếng Việt', lines: 4, limit: 5000),
        _field(examples, 'Ví dụ · Một cặp Hàn | Việt mỗi dòng', lines: 4),
        _field(
          related,
          'Từ Hàn để tra trong kho từ · Mỗi từ một dòng',
          lines: 3,
        ),
      ],
    ),
    save: () async {
      final pairs = _lines(
        examples.text,
      ).map((item) => item.split('|').map((x) => x.trim()).toList()).toList();
      if (pairs.isEmpty ||
          pairs.any(
            (pair) => pair.length != 2 || pair.any((text) => text.isEmpty),
          )) {
        throw ClientFailure('Thêm ví dụ theo mẫu 학교에 가요. | Tôi đi đến trường.');
      }
      await widget.onSave({
        'title': title.text.trim(),
        'level': level,
        'topic': topic.text.trim(),
        'explanationVi': explanation.text.trim(),
        'relatedWords': _lines(related.text),
        'examples': [
          for (final pair in pairs) {'korean': pair[0], 'vietnamese': pair[1]},
        ],
      });
      return true;
    },
  );
}

class _ExerciseEditor extends StatefulWidget {
  const _ExerciseEditor({
    required this.lessons,
    this.row,
    required this.onSave,
  });
  final List<Json> lessons;
  final Future<void> Function(Json) onSave;
  final Json? row;
  @override
  State<_ExerciseEditor> createState() => _ExerciseEditorState();
}

class _ExerciseEditorState extends State<_ExerciseEditor> {
  Json? get current => widget.row?['exercise'] as Json?;
  late String kind = current?['skill'] as String? ?? 'SENTENCE';
  late String level = current?['level'] as String? ?? 'BEGINNER';
  late String? lesson = current?['lessonId'] as String?;
  late final prompt = TextEditingController(
    text: current?['prompt'] as String?,
  );
  late final explanation = TextEditingController(
    text: widget.row?['explanation'] as String?,
  );
  late final tokens = TextEditingController(
    text: jsonItems(
      current?['tokens'],
    ).map((token) => token['text']).join(' | '),
  );
  late final answers = TextEditingController(
    text: (widget.row?['acceptedTexts'] as List?)?.join('\n'),
  );
  late final orders = TextEditingController(
    text: (widget.row?['acceptedOrders'] as List?)
        ?.map((row) {
          final ids = jsonItems(
            current?['tokens'],
          ).map((token) => token['id']).toList();
          return (row as List).map((id) => ids.indexOf(id) + 1).join(' ');
        })
        .join('\n'),
  );

  @override
  void dispose() {
    for (final controller in [prompt, explanation, tokens, answers, orders]) {
      controller.dispose();
    }
    super.dispose();
  }

  Json collect() {
    final pieces = kind == 'SENTENCE'
        ? tokens.text.split('|').map((word) => word.trim()).toList()
        : <String>[];
    final tokenIds = List.generate(pieces.length, (index) => 't${index + 1}');
    final ordered = <List<String>>[];
    if (kind == 'SENTENCE') {
      if (pieces.length < 2 || pieces.any((item) => item.isEmpty)) {
        throw ClientFailure('Nhập ít nhất hai thẻ, cách nhau bằng dấu |.');
      }
      for (final order in _lines(orders.text)) {
        final indices = order
            .split(RegExp(r'[ ,]+'))
            .map(int.tryParse)
            .toList();
        if (indices.length != pieces.length ||
            indices.any((i) => i == null || i < 1 || i > pieces.length) ||
            indices.toSet().length != pieces.length) {
          throw ClientFailure(
            'Mỗi thứ tự phải chứa đủ vị trí của các thẻ, ví dụ 1 2 3.',
          );
        }
        ordered.add(indices.map((i) => tokenIds[i! - 1]).toList());
      }
      if (ordered.isEmpty) {
        throw ClientFailure('Thêm ít nhất một thứ tự được chấp nhận.');
      }
    } else if (_lines(answers.text).isEmpty) {
      throw ClientFailure('Thêm ít nhất một đáp án tiếng Hàn.');
    }
    if (kind == 'GRAMMAR' && lesson == null) {
      throw ClientFailure('Chọn bài ngữ pháp liên kết.');
    }
    return {
      'skill': kind,
      'level': level,
      'lessonId': kind == 'GRAMMAR' ? lesson : null,
      'prompt': prompt.text.trim(),
      'explanation': explanation.text.trim(),
      'tokens': [
        for (final (index, word) in pieces.indexed)
          {'id': tokenIds[index], 'text': word},
      ],
      'acceptedOrders': ordered,
      'acceptedTexts': kind == 'SENTENCE' ? [] : _lines(answers.text),
    };
  }

  @override
  Widget build(BuildContext context) => LearningDialog(
    title: widget.row == null ? 'Tạo bài tập' : 'Sửa bài tập',
    fields: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<String>(
          initialValue: kind,
          decoration: const InputDecoration(labelText: 'Kỹ năng'),
          items: [
            for (final entry in _types.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: current != null
              ? null
              : (value) => setState(() => kind = value ?? kind),
        ),
        if (kind == 'GRAMMAR')
          DropdownButtonFormField<String>(
            initialValue: lesson,
            decoration: const InputDecoration(labelText: 'Bài ngữ pháp'),
            items: [
              for (final row in widget.lessons)
                DropdownMenuItem(
                  value: row['id'] as String,
                  child: Text(row['title'] as String),
                ),
            ],
            onChanged: current != null
                ? null
                : (value) => setState(() {
                    lesson = value;
                    level =
                        widget.lessons.firstWhere(
                              (row) => row['id'] == value,
                            )['level']
                            as String;
                  }),
          )
        else
          _level(level, (value) => level = value),
        _field(prompt, 'Câu hỏi hoặc hướng dẫn', limit: 400),
        _field(explanation, 'Giải thích sau khi chấm', lines: 3, limit: 1200),
        if (kind == 'SENTENCE') ...[
          _field(tokens, 'Thẻ xếp câu · Cách nhau bằng |', lines: 2),
          _field(
            orders,
            'Thứ tự chấp nhận · Mỗi dòng một dãy, ví dụ 1 2 3',
            lines: 3,
          ),
        ] else
          _field(answers, 'Đáp án tiếng Hàn · Mỗi biến thể một dòng', lines: 3),
        if (kind == 'LISTENING')
          const Text(
            'Sau khi lưu nháp, tải lên bản ghi WAV PCM tiếng Hàn có quyền sử dụng.',
          ),
      ],
    ),
    save: () async {
      await widget.onSave(collect());
      return true;
    },
  );
}

Widget _field(
  TextEditingController input,
  String label, {
  int? limit,
  int lines = 1,
}) => Padding(
  padding: const EdgeInsets.only(top: 8),
  child: TextField(
    controller: input,
    maxLength: limit,
    minLines: lines,
    maxLines: lines,
    decoration: InputDecoration(
      labelText: label,
      alignLabelWithHint: lines > 1,
    ),
  ),
);

Widget _level(String level, ValueChanged<String> update) =>
    DropdownButtonFormField<String>(
      initialValue: level,
      decoration: const InputDecoration(labelText: 'Trình độ'),
      items: [
        for (final entry in learningLevels.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value)),
      ],
      onChanged: (value) {
        if (value != null) update(value);
      },
    );

List<String> _lines(String value) => value
    .split('\n')
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty)
    .toList();
