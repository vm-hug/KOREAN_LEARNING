import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import '../../app/learning_navigation.dart';
import '../assistant/assistant_ui.dart' show chooseImportTarget;

const _skillNames = {
  'READING': 'Đọc hiểu',
  'VOCABULARY': 'Từ vựng',
  'GRAMMAR': 'Ngữ pháp',
};

const _topikBands = {'1': 'TOPIK I', '2': 'TOPIK II'};
String _band(Object? value) => _topikBands['$value'] ?? 'TOPIK';

class PracticeCatalogPage extends StatefulWidget {
  const PracticeCatalogPage({
    super.key,
    required this.api,
    required this.story,
  });
  final PlatformClient api;
  final bool story;

  @override
  State<PracticeCatalogPage> createState() => _PracticeCatalogPageState();
}

class _PracticeCatalogPageState extends State<PracticeCatalogPage> {
  int page = 0;
  String? filter;
  late Future<Json> data = load();
  String get path => widget.story ? '/skills/stories' : '/skills/topik';

  Future<Json> load() => widget.api.get(
    widget.story ? '$learningApi/stories' : '$learningApi/topik/exams',
    query: {
      'page': page,
      if (filter != null) (widget.story ? 'level' : 'band'): filter,
    },
  );

  void refresh([int? next]) => setState(() {
    page = next ?? page;
    data = load();
  });

  @override
  Widget build(BuildContext context) => LearningContent(
    title: widget.story ? 'Truyện tiếng Hàn' : 'Luyện TOPIK',
    children: [
      LearningChoice(
        label: widget.story ? 'Trình độ' : 'Cấp đề',
        options: widget.story ? learningLevels : _topikBands,
        value: filter,
        empty: 'Tất cả',
        change: (value) {
          filter = value;
          refresh(0);
        },
      ),
      const SizedBox(height: 12),
      if (!widget.story)
        Wrap(
          spacing: 8,
          children: [
            for (final band in _topikBands.entries)
              OutlinedButton.icon(
                icon: const Icon(Icons.translate),
                label: Text('Từ vựng ${band.value}'),
                onPressed: () => context.push(
                  '/dictionary?category=${band.key == '1' ? 'topik-i' : 'topik-ii'}',
                ),
              ),
          ],
        ),
      LearningLoad(
        future: data,
        retry: refresh,
        builder: (result) => Column(
          children: [
            if (jsonItems(result['items']).isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Chưa có bài phù hợp.'),
              ),
            for (final item in jsonItems(result['items']))
              Card(
                child: ListTile(
                  title: Text(item['title'] as String),
                  subtitle: Text(
                    widget.story
                        ? '${learningLevels[item['level']]} · ${item['topic']} · ${item['paragraphsRead']}/${item['paragraphCount']} đoạn'
                        : '${_band(item['topikBand'])} · ${item['questionCount']} câu · ${item['minutes']} phút',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await context.push('$path/${item['id']}');
                    if (mounted) refresh();
                  },
                ),
              ),
            if (page > 0 || (result['total'] as int) > 20)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Trang trước',
                    onPressed: page == 0 ? null : () => refresh(page - 1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('Trang ${page + 1}'),
                  IconButton(
                    tooltip: 'Trang sau',
                    onPressed: (page + 1) * 20 >= (result['total'] as int)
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

class StoryPage extends StatefulWidget {
  const StoryPage({super.key, required this.api, required this.id});
  final PlatformClient api;
  final String id;

  @override
  State<StoryPage> createState() => _StoryPageState();
}

class _StoryPageState extends State<StoryPage> {
  final player = AudioPlayer();
  StreamSubscription<void>? ended;
  late Future<Json> data = widget.api.get(path);
  bool busy = false;
  bool playing = false;
  bool loadingAudio = false;
  int? read;
  String get path => '$learningApi/stories/${widget.id}';

  @override
  void initState() {
    super.initState();
    ended = player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => playing = false);
    });
  }

  @override
  void dispose() {
    unawaited(ended?.cancel());
    unawaited(player.dispose());
    super.dispose();
  }

  Future<void> play(Json story) async {
    setState(() => loadingAudio = true);
    try {
      await learningAction(context, () async {
        if (playing) {
          await player.stop();
          if (mounted) setState(() => playing = false);
          return;
        }
        final bytes = await widget.api.getBytes(
          '$path/audio',
          query: {'version': story['version']},
        );
        if (!mounted) return;
        await player.play(BytesSource(bytes, mimeType: 'audio/wav'));
        if (mounted) setState(() => playing = true);
      });
    } finally {
      if (mounted) setState(() => loadingAudio = false);
    }
  }

  Future<void> markRead(Json story, int count) async {
    setState(() => busy = true);
    try {
      await learningAction(context, () async {
        final result = await widget.api.put('$path/progress', {
          'version': story['version'],
          'paragraphsRead': count,
        });
        if (mounted) setState(() => read = result['paragraphsRead'] as int);
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> wordActions(
    Json story,
    int paragraph,
    int position,
    Json word,
  ) async {
    final korean = word['korean'] as String;
    final action = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(korean),
        content: Text(word['vietnamese'] as String),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, 'lookUp'),
            child: const Text('Tra từ điển'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, 'save'),
            child: const Text('Lưu từ'),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'lookUp') {
      context.push(
        Uri(path: '/dictionary', queryParameters: {'q': korean}).toString(),
      );
      return;
    }
    final target = await chooseImportTarget(
      context,
      widget.api,
      1,
      allowNew: false,
    );
    if (!mounted || target == null) return;
    await learningAction(context, () async {
      await widget.api.post('$path/words', {
        'version': story['version'],
        'paragraph': paragraph,
        'word': position,
        ...target,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Đã lưu $korean.')));
    });
  }

  Future<void> startQuestions() async {
    setState(() => busy = true);
    try {
      await learningAction(context, () async {
        final result = await widget.api.post('$path/attempts');
        if (mounted) await context.push('/skills/practice/${result['id']}');
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: data,
    retry: () => setState(() {
      read = null;
      data = widget.api.get(path);
    }),
    builder: (story) {
      final summary = story['summary'] as Json;
      final paragraphs = jsonItems(story['paragraphs']);
      final completed = read ?? summary['paragraphsRead'] as int;
      return LearningContent(
        title: summary['title'] as String,
        actions: [
          if (showDetailBackAction(context))
            OutlinedButton(
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go('/skills/stories'),
              child: const Text('Danh sách truyện'),
            ),
          if (story['audioAvailable'] == true)
            OutlinedButton.icon(
              onPressed: loadingAudio ? null : () => play(story),
              icon: Icon(
                playing
                    ? Icons.stop_circle_outlined
                    : Icons.play_circle_outline,
              ),
              label: Text(playing ? 'Dừng nghe' : 'Nghe truyện'),
            ),
        ],
        children: [
          Text(
            '${learningLevels[summary['level']]} · ${summary['topic']} · Đã đọc $completed/${paragraphs.length} đoạn',
          ),
          if (story['audioAvailable'] != true)
            const Text('Truyện này chưa có bản đọc.'),
          const SizedBox(height: 12),
          for (final paragraph in paragraphs.indexed)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Đoạn ${paragraph.$1 + 1}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final sentence in jsonItems(paragraph.$2['sentences']))
                      ExpansionTile(
                        title: Text(
                          sentence['korean'] as String,
                          style: const TextStyle(
                            fontFamily: seoulStoryFont,
                            fontSize: 21,
                            height: 1.55,
                          ),
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          16,
                        ),
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(sentence['vietnamese'] as String),
                          ),
                        ],
                      ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final word in jsonItems(
                          paragraph.$2['words'],
                        ).indexed)
                          ActionChip(
                            label: Text(word.$2['korean'] as String),
                            onPressed: () => wordActions(
                              story,
                              paragraph.$1,
                              word.$1,
                              word.$2,
                            ),
                          ),
                      ],
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: busy || completed > paragraph.$1
                            ? null
                            : () => markRead(story, paragraph.$1 + 1),
                        child: Text(
                          completed > paragraph.$1
                              ? 'Đã đọc'
                              : 'Đánh dấu đã đọc đến đây',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy ? null : startQuestions,
            child: Text('Làm ${summary['questionCount']} câu đọc hiểu'),
          ),
          const SizedBox(height: 8),
          Text(story['source'] as String),
        ],
      );
    },
  );
}

class TopikExamPage extends StatefulWidget {
  const TopikExamPage({super.key, required this.api, required this.id});
  final PlatformClient api;
  final String id;

  @override
  State<TopikExamPage> createState() => _TopikExamPageState();
}

class _TopikExamPageState extends State<TopikExamPage> {
  late Future<Json> data = widget.api.get(path);
  bool busy = false;
  String get path => '$learningApi/topik/exams/${widget.id}';

  void refresh() => setState(() => data = widget.api.get(path));

  Future<void> start() async {
    setState(() => busy = true);
    try {
      await learningAction(context, () async {
        final attempt = await widget.api.post('$path/attempts');
        if (!mounted) return;
        await context.push('/skills/practice/${attempt['id']}');
        if (mounted) refresh();
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: data,
    retry: refresh,
    builder: (exam) {
      final summary = exam['summary'] as Json;
      final history = jsonItems(exam['history']);
      final active = history.any((row) => row['submittedAt'] == null);
      return LearningContent(
        title: summary['title'] as String,
        actions: [
          if (showDetailBackAction(context))
            OutlinedButton(
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go('/skills/topik'),
              child: const Text('Danh sách đề'),
            ),
          FilledButton(
            onPressed: busy ? null : start,
            child: Text(active ? 'Tiếp tục làm bài' : 'Bắt đầu làm bài'),
          ),
        ],
        children: [
          Text(
            '${_band(summary['topikBand'])} · ${summary['questionCount']} câu · ${summary['minutes']} phút',
          ),
          Text(exam['source'] as String),
          const SizedBox(height: 16),
          for (final row in history)
            Card(
              child: ListTile(
                title: Text(
                  row['score'] == null
                      ? 'Lượt làm đang mở'
                      : 'Kết quả ${row['score']}/${row['total']}',
                ),
                subtitle: Text(
                  MaterialLocalizations.of(context).formatMediumDate(
                    DateTime.parse(row['startedAt'] as String).toLocal(),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await context.push('/skills/practice/${row['id']}');
                  if (mounted) refresh();
                },
              ),
            ),
        ],
      );
    },
  );
}

class PracticeAttemptPage extends StatefulWidget {
  const PracticeAttemptPage({super.key, required this.api, required this.id});
  final PlatformClient api;
  final String id;

  @override
  State<PracticeAttemptPage> createState() => _PracticeAttemptPageState();
}

class _PracticeAttemptPageState extends State<PracticeAttemptPage> {
  Json? attempt;
  String? error;
  bool busy = false;
  int? remaining;
  final elapsed = Stopwatch();
  Timer? ticker;
  String get path => '$learningApi/practice-attempts/${widget.id}';

  @override
  void initState() {
    super.initState();
    unawaited(change(() => widget.api.get(path)));
  }

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  Future<void> change(Future<Json> Function() request) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final response = await request();
      if (!mounted) return;
      final seconds = response['remainingSeconds'] as int?;
      setState(() {
        attempt = response;
        remaining = seconds;
      });
      ticker?.cancel();
      if (seconds != null && response['submittedAt'] == null) {
        elapsed
          ..reset()
          ..start();
        ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
          final left = seconds - elapsed.elapsed.inSeconds;
          setState(() => remaining = left.clamp(0, seconds));
          if (left <= 0 && !busy) {
            timer.cancel();
            unawaited(change(() => widget.api.get(path)));
          }
        });
      }
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
        attempt?['kind'] == 'STORY' ? '/skills/stories' : '/skills/topik',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = attempt;
    if (row == null) {
      return LearningContent(
        title: 'Làm bài',
        children: [
          if (error == null) const Center(child: CircularProgressIndicator()),
          if (error != null) ...[
            Text(error!),
            OutlinedButton(
              onPressed: () => change(() => widget.api.get(path)),
              child: const Text('Tải lại'),
            ),
          ],
        ],
      );
    }
    final report = row['report'] as Json?;
    final answers = row['answers'] as Json;
    final questions = jsonItems(row['questions']);
    final disabled = busy || remaining == 0 || report != null;
    return LearningContent(
      title: row['title'] as String,
      maxWidth: 680,
      actions: [
        if (showDetailBackAction(context))
          OutlinedButton(onPressed: goBack, child: const Text('Quay lại')),
        if (remaining case final seconds? when report == null)
          Chip(
            avatar: const Icon(Icons.timer_outlined),
            label: Text(
              '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
            ),
          ),
      ],
      children: [
        if (report != null) ...[
          Text(
            'Kết quả ${report['score']}/${report['total']}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          for (final skill in jsonItems(report['skills']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${_skillNames[skill['skill']]} · ${skill['score']}/${skill['total']}',
              ),
              trailing: skill['score'] == skill['total']
                  ? null
                  : TextButton(
                      onPressed: () => context.push(switch (skill['skill']) {
                        'GRAMMAR' => '/skills/grammar',
                        'VOCABULARY' => '/skills/topik',
                        _ => '/skills/stories',
                      }),
                      child: const Text('Ôn thêm'),
                    ),
            ),
        ] else
          Text('Đã trả lời ${answers.length}/${questions.length} câu'),
        if (error != null) ...[
          Text(error!),
          TextButton(
            onPressed: busy ? null : () => change(() => widget.api.get(path)),
            child: const Text('Tải lại'),
          ),
        ],
        for (final item in questions.indexed)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Câu ${item.$1 + 1} · ${_skillNames[item.$2['skill']]}'),
                  if (item.$2['passage'] case final String passage
                      when passage.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: SelectableText(passage),
                    ),
                  Text(
                    item.$2['prompt'] as String,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final choice
                      in (item.$2['options'] as List).cast<String>().indexed)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(choice.$2),
                      selected: answers['${item.$1}'] == choice.$1,
                      leading: Icon(
                        answers['${item.$1}'] == choice.$1
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                      ),
                      onTap: disabled
                          ? null
                          : () => change(
                              () => widget.api.put('$path/answer', {
                                'question': item.$1,
                                'option': choice.$1,
                              }),
                            ),
                    ),
                  if (report != null) ...[
                    const Divider(),
                    Text(
                      'Đáp án: ${(item.$2['options'] as List)[jsonItems(report['feedback'])[item.$1]['correctIndex'] as int]}',
                    ),
                    Text(
                      jsonItems(report['feedback'])[item.$1]['explanation']
                          as String,
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (report == null)
          FilledButton(
            onPressed: disabled
                ? null
                : () async {
                    if (answers.length < questions.length &&
                        !await confirmLearning(
                          context,
                          'Nộp bài khi còn câu chưa trả lời?',
                        )) {
                      return;
                    }
                    if (mounted) {
                      await change(() => widget.api.post('$path/submit'));
                    }
                  },
            child: const Text('Nộp bài'),
          ),
      ],
    );
  }
}
