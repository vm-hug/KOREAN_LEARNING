import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:platform_client/platform_client.dart';

const _materials = '$learningApi/admin/practice-materials';
const _kinds = {'STORY': 'Truyện', 'TOPIK': 'Đề TOPIK'};
const _skills = {
  'READING': 'Đọc hiểu',
  'VOCABULARY': 'Từ vựng',
  'GRAMMAR': 'Ngữ pháp',
};

class PracticeContentPage extends StatefulWidget {
  const PracticeContentPage({
    super.key,
    required this.api,
    required this.isAdmin,
  });
  final PlatformClient api;
  final bool isAdmin;

  @override
  State<PracticeContentPage> createState() => _PracticeContentPageState();
}

class _PracticeContentPageState extends State<PracticeContentPage> {
  String kind = 'STORY';
  int page = 0;
  bool busy = false;
  late Future<Json> data = load();

  Future<Json> load() =>
      widget.api.get(_materials, query: {'kind': kind, 'page': page});

  void refresh([int? next]) => setState(() {
    page = next ?? page;
    data = load();
  });

  Future<void> run(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await learningAction(context, action);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editor([Json? row]) => run(() async {
    final summary = row?['summary'] as Json?;
    final id = summary?['id'];
    final current = id == null ? null : await widget.api.get('$_materials/$id');
    if (!mounted) return;
    final changed = await showDialog<Object>(
      context: context,
      builder: (_) => _MaterialEditor(
        kind: kind,
        record: current,
        save: (draft) => id == null
            ? widget.api.post(_materials, draft)
            : widget.api.put('$_materials/$id', {
                ...draft,
                'version': row!['version'],
              }),
      ),
    );
    if (changed != null && mounted) refresh();
  });

  Future<void> preview(Json row) => run(() async {
    final summary = row['summary'] as Json;
    final record = await widget.api.get('$_materials/${summary['id']}');
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(summary['title'] as String),
        scrollable: true,
        content: SizedBox(
          width: 560,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(record['source'] as String),
              const SizedBox(height: 12),
              for (final paragraph in jsonItems(record['paragraphs']))
                for (final sentence in jsonItems(paragraph['sentences']))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${sentence['korean']}\n${sentence['vietnamese']}',
                    ),
                  ),
              for (final question in jsonItems(record['questions'])) ...[
                const Divider(),
                if (question['passage'] case final String passage
                    when passage.isNotEmpty)
                  Text(passage),
                Text(question['prompt'] as String),
                Text(
                  'Đáp án: ${(question['options'] as List)[question['correctIndex'] as int]}',
                ),
                Text(question['explanation'] as String),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  });

  Future<void> upload(Json row) => run(() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'WAV PCM',
          extensions: ['wav'],
          mimeTypes: ['audio/wav', 'audio/x-wav'],
        ),
      ],
    );
    if (file == null || !mounted) return;
    if (await file.length() > 8000000) {
      throw ClientFailure('Audio WAV tối đa 8 MB.');
    }
    final selected = (row['summary'] as Json)['id'];
    await widget.api.uploadWav(
      '$_materials/$selected/audio',
      await file.readAsBytes(),
      file.name,
      version: row['version'] as int,
    );
    if (mounted) refresh();
  });

  Future<void> stage(Json row, String status, String label) => run(() async {
    final selected = (row['summary'] as Json)['id'];
    if (!await confirmLearning(context, '$label nội dung này?')) return;
    await widget.api.patch('$_materials/$selected/status', {
      'version': row['version'],
      'status': status,
    });
    if (mounted) refresh();
  });

  Map<String, String> transitions(String status) => {
    if (status == 'DRAFT') 'IN_REVIEW': 'Gửi duyệt',
    if (widget.isAdmin && (status == 'DRAFT' || status == 'IN_REVIEW'))
      'PUBLISHED': 'Xuất bản',
    if (status == 'IN_REVIEW' || widget.isAdmin && status != 'DRAFT')
      'DRAFT': 'Đưa về nháp',
    if (status == 'DRAFT' || widget.isAdmin && status == 'PUBLISHED')
      'ARCHIVED': 'Lưu trữ',
  };

  @override
  Widget build(BuildContext context) => LearningContent(
    title: 'Truyện và đề TOPIK',
    actions: [
      FilledButton.icon(
        onPressed: busy ? null : () => editor(),
        icon: const Icon(Icons.add),
        label: Text('Tạo ${kind == 'STORY' ? 'truyện' : 'đề TOPIK'}'),
      ),
    ],
    children: [
      SegmentedButton<String>(
        segments: [
          for (final entry in _kinds.entries)
            ButtonSegment(value: entry.key, label: Text(entry.value)),
        ],
        selected: {kind},
        onSelectionChanged: busy
            ? null
            : (choice) {
                kind = choice.single;
                refresh(0);
              },
      ),
      const SizedBox(height: 12),
      LearningLoad(
        future: data,
        retry: refresh,
        builder: (result) => Column(
          children: [
            if (jsonItems(result['items']).isEmpty)
              const Text('Chưa có nội dung.'),
            for (final row in jsonItems(result['items']))
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        (row['summary'] as Json)['title'] as String,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SeoulPill(
                          publicationLabels[row['status']] ?? '',
                          status: row['status'] as String?,
                        ),
                      ),
                      Text(
                        [
                          learningLevels[(row['summary'] as Json)['level']],
                          if (kind == 'STORY')
                            row['audioAvailable'] == true
                                ? 'Có bản đọc'
                                : 'Chưa có bản đọc',
                        ].whereType<String>().join(' · '),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: busy ? null : () => preview(row),
                            child: const Text('Xem nội dung'),
                          ),
                          if (row['status'] == 'DRAFT') ...[
                            TextButton(
                              onPressed: busy ? null : () => editor(row),
                              child: const Text('Sửa bản nháp'),
                            ),
                            if (kind == 'STORY')
                              TextButton(
                                onPressed: busy ? null : () => upload(row),
                                child: const Text('Tải audio WAV'),
                              ),
                          ],
                          for (final transition in transitions(
                            row['status'] as String,
                          ).entries)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => stage(
                                      row,
                                      transition.key,
                                      transition.value,
                                    ),
                              child: Text(transition.value),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (page > 0 || (result['total'] as int) > 20)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Trang trước',
                    onPressed: page == 0 || busy
                        ? null
                        : () => refresh(page - 1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('Trang ${page + 1}'),
                  IconButton(
                    tooltip: 'Trang sau',
                    onPressed:
                        busy || (page + 1) * 20 >= (result['total'] as int)
                        ? null
                        : () => refresh(page + 1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
          ],
        ),
      ),
    ],
  );
}

class _MaterialEditor extends StatefulWidget {
  const _MaterialEditor({
    required this.kind,
    required this.record,
    required this.save,
  });
  final String kind;
  final Json? record;
  final Future<Json> Function(Json) save;

  @override
  State<_MaterialEditor> createState() => _MaterialEditorState();
}

class _MaterialEditorState extends State<_MaterialEditor> {
  late final summary =
      (widget.record?['material'] as Json?)?['summary'] as Json?;
  late final title = _field(summary?['title']);
  late final topic = _field(summary?['topic']);
  late final source = _field(widget.record?['source']);
  late final minutes = _field(summary?['minutes']?.toString() ?? '8');
  late String level = summary?['level'] as String? ?? 'BEGINNER';
  late String band = summary?['topikBand']?.toString() ?? '1';
  late final paragraphs = [
    for (final row in jsonItems(widget.record?['paragraphs']))
      _ParagraphFields(row),
    if (story && widget.record == null) _ParagraphFields(null),
  ];
  late final questions = [
    for (final row in jsonItems(widget.record?['questions']))
      _QuestionFields(row),
    if (widget.record == null) _QuestionFields(null),
  ];
  bool get story => widget.kind == 'STORY';

  @override
  void dispose() {
    for (final field in [title, topic, source, minutes]) {
      field.dispose();
    }
    for (final paragraph in paragraphs) {
      paragraph.dispose();
    }
    for (final question in questions) {
      question.dispose();
    }
    super.dispose();
  }

  Future<Json> save() {
    final duration = int.tryParse(minutes.text);
    if (!story && (duration == null || duration < 1 || duration > 120)) {
      throw ClientFailure('Thời lượng từ 1 đến 120 phút.');
    }
    return widget.save({
      'kind': widget.kind,
      'title': title.text.trim(),
      'topic': topic.text.trim(),
      'source': source.text.trim(),
      'level': level,
      if (!story) 'minutes': duration,
      if (!story) 'topikBand': int.parse(band),
      'paragraphs': [for (final paragraph in paragraphs) paragraph.value()],
      'questions': [for (final question in questions) question.value(story)],
    });
  }

  @override
  Widget build(BuildContext context) => LearningDialog(
    title: story ? 'Soạn truyện' : 'Soạn đề TOPIK',
    save: save,
    fields: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        learningInput('Tiêu đề', title, required: true, maxLength: 120),
        learningInput('Chủ đề', topic, required: true, maxLength: 80),
        learningInput(
          'Nguồn và quyền sử dụng nội dung',
          source,
          required: true,
          lines: 2,
          maxLength: 300,
        ),
        LearningChoice(
          label: 'Trình độ',
          options: learningLevels,
          value: level,
          change: (value) {
            if (value != null) setState(() => level = value);
          },
        ),
        if (!story) ...[
          LearningChoice(
            label: 'Cấp đề',
            options: const {'1': 'TOPIK I', '2': 'TOPIK II'},
            value: band,
            change: (value) {
              if (value != null) setState(() => band = value);
            },
          ),
          learningInput(
            'Thời lượng tính bằng phút',
            minutes,
            required: true,
            maxLength: 3,
          ),
        ],
        for (final item in paragraphs.indexed) ...[
          const Divider(height: 1),
          Text(
            'Đoạn ${item.$1 + 1}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          learningInput(
            'Câu tiếng Hàn, mỗi câu một dòng',
            item.$2.korean,
            required: true,
            lines: 3,
          ),
          learningInput(
            'Bản dịch tiếng Việt theo từng dòng',
            item.$2.vietnamese,
            required: true,
            lines: 3,
          ),
          learningInput(
            'Từ gợi ý, mỗi dòng theo mẫu 한글 | nghĩa Việt',
            item.$2.words,
            lines: 2,
          ),
        ],
        if (story)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: paragraphs.length >= 16
                    ? null
                    : () => setState(
                        () => paragraphs.add(_ParagraphFields(null)),
                      ),
                child: const Text('Thêm đoạn'),
              ),
              TextButton(
                onPressed: paragraphs.length <= 1
                    ? null
                    : () {
                        final removed = paragraphs.last;
                        setState(() => paragraphs.removeLast());
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => removed.dispose(),
                        );
                      },
                child: const Text('Bỏ đoạn cuối'),
              ),
            ],
          ),
        for (final item in questions.indexed) ...[
          const Divider(height: 1),
          Text(
            'Câu hỏi ${item.$1 + 1}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (!story)
            LearningChoice(
              label: 'Kỹ năng',
              options: _skills,
              value: item.$2.skill,
              change: (value) {
                if (value != null) setState(() => item.$2.skill = value);
              },
            ),
          if (!story)
            learningInput(
              'Đoạn văn hoặc câu dẫn',
              item.$2.passage,
              lines: 2,
              maxLength: 1800,
            ),
          learningInput(
            'Câu hỏi',
            item.$2.prompt,
            required: true,
            lines: 2,
            maxLength: 700,
          ),
          learningInput(
            '2 đến 4 lựa chọn, mỗi dòng một lựa chọn',
            item.$2.options,
            required: true,
            lines: 4,
          ),
          LearningChoice(
            label: 'Dòng chứa đáp án đúng',
            options: const {
              '0': 'Dòng 1',
              '1': 'Dòng 2',
              '2': 'Dòng 3',
              '3': 'Dòng 4',
            },
            value: '${item.$2.correct}',
            change: (value) {
              if (value != null) {
                setState(() => item.$2.correct = int.parse(value));
              }
            },
          ),
          learningInput(
            'Giải thích sau khi nộp',
            item.$2.explanation,
            required: true,
            lines: 2,
            maxLength: 800,
          ),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton(
              onPressed: questions.length >= 40
                  ? null
                  : () => setState(() => questions.add(_QuestionFields(null))),
              child: const Text('Thêm câu hỏi'),
            ),
            TextButton(
              onPressed: questions.length <= 1
                  ? null
                  : () {
                      final removed = questions.last;
                      setState(() => questions.removeLast());
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => removed.dispose(),
                      );
                    },
              child: const Text('Bỏ câu cuối'),
            ),
          ],
        ),
      ],
    ),
  );
}

TextEditingController _field(Object? value) =>
    TextEditingController(text: value as String? ?? '');
List<String> _lines(TextEditingController field) =>
    field.text.trim().split('\n').map((line) => line.trim()).toList();

class _ParagraphFields {
  _ParagraphFields(Json? row)
    : korean = _field(
        jsonItems(row?['sentences']).map((item) => item['korean']).join('\n'),
      ),
      vietnamese = _field(
        jsonItems(
          row?['sentences'],
        ).map((item) => item['vietnamese']).join('\n'),
      ),
      words = _field(
        jsonItems(
          row?['words'],
        ).map((item) => '${item['korean']} | ${item['vietnamese']}').join('\n'),
      );

  final TextEditingController korean, vietnamese, words;

  Json value() {
    final ko = _lines(korean);
    final vi = _lines(vietnamese);
    if (ko.length != vi.length ||
        ko.length > 10 ||
        [...ko, ...vi].any((line) => line.isEmpty)) {
      throw ClientFailure(
        'Mỗi đoạn cần số dòng tiếng Hàn và tiếng Việt bằng nhau, tối đa 10 câu.',
      );
    }
    final pairs = [
      for (final line in _lines(words).where((line) => line.isNotEmpty))
        line.split('|').map((part) => part.trim()).toList(),
    ];
    if (pairs.length > 12 ||
        pairs.any(
          (pair) => pair.length != 2 || pair.any((part) => part.isEmpty),
        )) {
      throw ClientFailure(
        'Mỗi dòng từ vựng cần có từ tiếng Hàn và nghĩa, cách nhau bằng dấu |.',
      );
    }
    return {
      'sentences': [
        for (final sentence in ko.indexed)
          {'korean': sentence.$2, 'vietnamese': vi[sentence.$1]},
      ],
      'words': [
        for (final pair in pairs) {'korean': pair[0], 'vietnamese': pair[1]},
      ],
    };
  }

  void dispose() {
    korean.dispose();
    vietnamese.dispose();
    words.dispose();
  }
}

class _QuestionFields {
  _QuestionFields(Json? row)
    : prompt = _field(row?['prompt']),
      passage = _field(row?['passage']),
      options = _field((row?['options'] as List? ?? []).join('\n')),
      explanation = _field(row?['explanation']),
      correct = row?['correctIndex'] as int? ?? 0,
      skill = row?['skill'] as String? ?? 'READING';

  final TextEditingController prompt, passage, options, explanation;
  int correct;
  String skill;

  Json value(bool story) {
    final choices = _lines(options);
    if (choices.length < 2 ||
        choices.length > 4 ||
        correct >= choices.length ||
        choices.any((line) => line.isEmpty)) {
      throw ClientFailure(
        'Mỗi câu cần 2 đến 4 lựa chọn và một đáp án đúng nằm trong danh sách.',
      );
    }
    return {
      'skill': story ? 'READING' : skill,
      'prompt': prompt.text.trim(),
      if (passage.text.trim().isNotEmpty) 'passage': passage.text.trim(),
      'options': choices,
      'correctIndex': correct,
      'explanation': explanation.text.trim(),
    };
  }

  void dispose() {
    prompt.dispose();
    passage.dispose();
    options.dispose();
    explanation.dispose();
  }
}
