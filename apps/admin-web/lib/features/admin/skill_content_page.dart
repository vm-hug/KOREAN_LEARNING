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

enum SkillSection {
  grammar(
    '/skills/grammar',
    'Ngữ pháp',
    Icons.menu_book_outlined,
    'bài ngữ pháp',
  ),
  exercises(
    '/skills/exercises',
    'Bài tập',
    Icons.assignment_outlined,
    'bài tập',
  ),
  listening(
    '/skills/listening',
    'Nghe và chép chính tả',
    Icons.headphones_outlined,
    'bài nghe',
    exerciseKind: 'LISTENING',
  ),
  sentence(
    '/skills/sentence',
    'Sắp xếp câu',
    Icons.reorder,
    'bài xếp câu',
    exerciseKind: 'SENTENCE',
  );

  const SkillSection(
    this.path,
    this.label,
    this.icon,
    this.itemName, {
    this.exerciseKind,
  });

  final String path;
  final String label;
  final IconData icon;
  final String itemName;
  final String? exerciseKind;

  String get title => switch (this) {
    grammar => 'Bài ngữ pháp',
    exercises => 'Bài tập kỹ năng',
    _ => label,
  };
}

class SkillContentPage extends StatefulWidget {
  const SkillContentPage({
    super.key,
    required this.api,
    required this.isAdmin,
    required this.section,
  });
  final PlatformClient api;
  final bool isAdmin;
  final SkillSection section;
  @override
  State<SkillContentPage> createState() => _SkillContentPageState();
}

class _SkillContentPageState extends State<SkillContentPage> {
  (List<Json>, List<Json>)? data;
  bool loading = false;
  bool busy = false;
  String? failure;

  bool get showExercises => widget.section != SkillSection.grammar;
  bool get working => loading || busy;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    setState(() {
      loading = true;
      failure = null;
    });
    try {
      final kind = widget.section.exerciseKind;
      final (lessons, exercises) = await (
        kind == null ? widget.api.getList(_grammar) : Future.value(<Json>[]),
        showExercises ? widget.api.getList(_exercises) : Future.value(<Json>[]),
      ).wait;
      if (mounted) {
        final visible = kind == null
            ? exercises
            : exercises
                  .where((row) => (row['exercise'] as Json)['skill'] == kind)
                  .toList();
        setState(() => data = (lessons, visible));
      }
    } catch (error) {
      if (mounted) setState(() => failure = apiMessage(error));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<Json> save(String base, Json? record, Json draft) => record == null
      ? widget.api.post(base, draft)
      : widget.api.put('$base/${record['id']}', {
          ...draft,
          'version': record['version'],
        });

  void applySavedRow(String base, Json updated) {
    final (lessons, exercises) = data!;
    final grammar = base == _grammar;
    final rows = [...(grammar ? lessons : exercises)];
    Object? id(Json row) =>
        grammar ? row['id'] : (row['exercise'] as Json)['id'];
    final index = rows.indexWhere((row) => id(row) == id(updated));
    if (index < 0) {
      rows.insert(0, updated);
    } else {
      rows[index] = updated;
    }
    setState(() {
      data = grammar ? (rows, exercises) : (lessons, rows);
      failure = null;
    });
  }

  Future<void> run(String base, Future<Json> Function() action) async {
    if (working) return;
    setState(() {
      busy = true;
      failure = null;
    });
    try {
      final updated = await action();
      if (mounted) applySavedRow(base, updated);
    } on ClientFailure catch (error) {
      if (!mounted) return;
      if (error.code == 'SKILL_CHANGED') {
        await refresh();
        if (mounted && failure == null) {
          setState(() {
            failure =
                'Nội dung vừa thay đổi. Danh sách đã cập nhật, hãy xem lại mục trước khi thử tiếp.';
          });
        }
      } else {
        setState(() => failure = error.message);
      }
    } catch (error) {
      if (mounted) setState(() => failure = apiMessage(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> lessonForm([Json? lesson]) async {
    final result = await showDialog<Json>(
      context: context,
      builder: (_) => _LessonEditor(
        lesson: lesson,
        onSave: (draft) => save(_grammar, lesson, draft),
      ),
    );
    if (result != null && mounted) applySavedRow(_grammar, result);
  }

  Future<void> exerciseForm(List<Json> lessons, [Json? row]) async {
    final result = await showDialog<Json>(
      context: context,
      builder: (_) => _ExerciseEditor(
        section: widget.section,
        lessons: lessons,
        row: row,
        onSave: (draft) => save(_exercises, row?['exercise'] as Json?, draft),
      ),
    );
    if (result != null && mounted) applySavedRow(_exercises, result);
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
      await run(
        _exercises,
        () => widget.api.uploadWav(
          '$_exercises/${exercise['id']}/audio',
          bytes,
          file.name,
          version: exercise['version'] as int,
        ),
      );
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
    bool readyToPublish = true,
    VoidCallback? upload,
    VoidCallback? synthesize,
  }) => Wrap(
    spacing: 6,
    children: [
      if (status == 'DRAFT')
        TextButton(onPressed: working ? null : edit, child: const Text('Sửa')),
      if (status == 'DRAFT' && upload != null)
        TextButton(
          onPressed: working ? null : upload,
          child: const Text('Tải WAV'),
        ),
      if (status == 'DRAFT' && synthesize != null)
        TextButton(
          onPressed: working ? null : synthesize,
          child: const Text('Tạo giọng Hàn'),
        ),
      for (final entry in transitions(status).entries)
        TextButton(
          onPressed: working || (entry.key == 'PUBLISHED' && !readyToPublish)
              ? null
              : () => run(
                  path,
                  () => widget.api.patch('$path/${row['id']}/status', {
                    'status': entry.key,
                    'version': row['version'],
                  }),
                ),
          child: Text(entry.value),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final (lessons, exercises) = data ?? (const <Json>[], const <Json>[]);
    final section = widget.section;
    final createLabel = 'Tạo ${section.itemName}';
    return LearningContent(
      title: section.title,
      actions: [
        FilledButton.icon(
          icon: const Icon(Icons.add),
          onPressed: working || data == null
              ? null
              : () => showExercises ? exerciseForm(lessons) : lessonForm(),
          label: Text(createLabel),
        ),
        TextButton(
          onPressed: working ? null : refresh,
          child: const Text('Làm mới'),
        ),
      ],
      children: [
        if (failure != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              failure!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (working) const LinearProgressIndicator(),
        if (data != null && (showExercises ? exercises : lessons).isEmpty)
          Text('Chưa có ${section.itemName}. Chọn $createLabel để thêm.'),
        if (!showExercises)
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
                final hasAudio = exercise['audioAvailable'] == true;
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
                            if (section.exerciseKind == null)
                              _types[exercise['skill']],
                            learningLevels[exercise['level']],
                            if (listening)
                              hasAudio ? 'Có audio' : 'Cần audio để xuất bản',
                          ].join(' · '),
                        ),
                        actions(
                          _exercises,
                          exercise,
                          row['status'] as String,
                          edit: () => exerciseForm(lessons, row),
                          readyToPublish: !listening || hasAudio,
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
                                  final id = exercise['id'];
                                  final version = exercise['version'];
                                  await run(
                                    _exercises,
                                    () => widget.api.post(
                                      '$_exercises/$id/audio/synthesize?version=$version',
                                    ),
                                  );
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
  }
}

class _LessonEditor extends StatefulWidget {
  const _LessonEditor({this.lesson, required this.onSave});
  final Json? lesson;
  final Future<Json> Function(Json) onSave;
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _fieldGap,
      children: [
        _field(title, 'Tiêu đề', limit: 120),
        _fieldPair(
          context,
          _field(topic, 'Chủ đề', limit: 80),
          _level(level, (value) => level = value),
        ),
        _field(explanation, 'Giải thích tiếng Việt', lines: 4, limit: 5000),
        _field(
          examples,
          'Ví dụ Hàn – Việt',
          lines: 4,
          help: 'Mỗi dòng một cặp, cách nhau bằng dấu |.',
        ),
        _field(
          related,
          'Từ liên quan',
          lines: 3,
          help: 'Mỗi từ tiếng Hàn một dòng.',
          required: false,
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
      return widget.onSave({
        'title': title.text.trim(),
        'level': level,
        'topic': topic.text.trim(),
        'explanationVi': explanation.text.trim(),
        'relatedWords': _lines(related.text),
        'examples': [
          for (final pair in pairs) {'korean': pair[0], 'vietnamese': pair[1]},
        ],
      });
    },
  );
}

class _ExerciseEditor extends StatefulWidget {
  const _ExerciseEditor({
    required this.section,
    required this.lessons,
    this.row,
    required this.onSave,
  });
  final SkillSection section;
  final List<Json> lessons;
  final Future<Json> Function(Json) onSave;
  final Json? row;
  @override
  State<_ExerciseEditor> createState() => _ExerciseEditorState();
}

class _ExerciseEditorState extends State<_ExerciseEditor> {
  Json? get current => widget.row?['exercise'] as Json?;
  late String kind =
      current?['skill'] as String? ?? widget.section.exerciseKind ?? 'SENTENCE';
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
    title: '${widget.row == null ? 'Tạo' : 'Sửa'} ${widget.section.itemName}',
    fields: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _fieldGap,
      children: [
        if (widget.section.exerciseKind != null)
          _level(level, (value) => level = value)
        else
          _fieldPair(
            context,
            DropdownButtonFormField<String>(
              initialValue: kind,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Loại bài tập'),
              items: [
                for (final entry in _types.entries)
                  DropdownMenuItem(
                    value: entry.key,
                    child: Text(entry.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: current != null
                  ? null
                  : (value) => setState(() => kind = value ?? kind),
            ),
            kind == 'GRAMMAR'
                ? _lessonChoice()
                : _level(level, (value) => level = value),
          ),
        _field(prompt, 'Câu hỏi hoặc hướng dẫn', limit: 400),
        _field(explanation, 'Giải thích sau khi chấm', lines: 3, limit: 1200),
        if (kind == 'SENTENCE') ...[
          _field(
            tokens,
            'Thẻ xếp câu',
            lines: 2,
            help: 'Ngăn cách các thẻ bằng dấu |.',
          ),
          _field(
            orders,
            'Thứ tự chấp nhận',
            lines: 3,
            help: 'Mỗi dòng một dãy, ví dụ 1 2 3.',
          ),
        ] else
          _field(
            answers,
            'Đáp án tiếng Hàn',
            lines: 3,
            help: 'Mỗi biến thể một dòng.',
          ),
        if (kind == 'LISTENING')
          const Text(
            'Lưu bản nháp rồi chọn Tải WAV ở danh sách để thêm bản ghi tiếng Hàn.',
          ),
      ],
    ),
    save: () => widget.onSave(collect()),
  );

  Widget _lessonChoice() {
    final selected = lesson;
    return DropdownButtonFormField<String>(
      key: const ValueKey('linked-grammar'),
      initialValue: selected,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Bài ngữ pháp'),
      items: [
        if (selected != null &&
            !widget.lessons.any((row) => row['id'] == selected))
          DropdownMenuItem(
            value: selected,
            child: const Text('Bài đã liên kết'),
          ),
        for (final row in widget.lessons)
          DropdownMenuItem(
            value: row['id'] as String,
            child: Text(
              row['title'] as String,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: current != null
          ? null
          : (value) {
              if (value == null) return;
              final selected = widget.lessons.firstWhere(
                (row) => row['id'] == value,
              );
              setState(() {
                lesson = value;
                level = selected['level'] as String;
              });
            },
    );
  }
}

const _fieldGap = 18.0;

Widget _fieldPair(BuildContext context, Widget first, Widget second) =>
    MediaQuery.sizeOf(context).width >= 600
    ? Row(
        spacing: _fieldGap,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          Expanded(child: second),
        ],
      )
    : Column(
        spacing: _fieldGap,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, second],
      );

Widget _field(
  TextEditingController input,
  String label, {
  int? limit,
  int lines = 1,
  String? help,
  bool required = true,
}) => TextFormField(
  controller: input,
  maxLength: limit,
  minLines: lines,
  maxLines: lines,
  decoration: InputDecoration(
    labelText: label,
    helperText: help,
    helperMaxLines: 2,
    counterText: '',
    alignLabelWithHint: lines > 1,
  ),
  validator: required
      ? (value) => value == null || value.trim().isEmpty ? 'Nhập $label' : null
      : null,
);

Widget _level(String level, ValueChanged<String> update) =>
    DropdownButtonFormField<String>(
      key: const ValueKey('skill-level'),
      initialValue: level,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Trình độ'),
      items: [
        for (final entry in learningLevels.entries)
          DropdownMenuItem(
            value: entry.key,
            child: Text(entry.value, overflow: TextOverflow.ellipsis),
          ),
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
