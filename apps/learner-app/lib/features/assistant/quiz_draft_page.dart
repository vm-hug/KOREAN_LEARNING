import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import '../../app/learning_navigation.dart';
import 'assistant_ui.dart';

const _drafts = '$learningApi/ai/quiz-drafts';

class QuizDraftPage extends StatefulWidget {
  const QuizDraftPage({required this.api, super.key});

  final PlatformClient api;

  @override
  State<QuizDraftPage> createState() => _QuizDraftPageState();
}

class _QuizDraftPageState extends State<QuizDraftPage> {
  late Future<(Json, Json, Json)> data = load();
  late Future<Json> saved = loadSaved();
  String? deck;
  int count = 2;
  int page = 0;
  bool busy = false;
  String? error;

  Future<(Json, Json, Json)> load() => (
    widget.api.get('$learningApi/decks', query: {'size': 100}),
    widget.api.get('$learningApi/catalog/decks', query: {'size': 100}),
    widget.api.get('$learningApi/ai/usage'),
  ).wait;

  Future<Json> loadSaved() => widget.api.get(_drafts, query: {'page': page});

  Future<void> open(String id) async {
    await context.push('/quiz-drafts/$id');
    if (mounted) {
      setState(() {
        saved = loadSaved();
      });
    }
  }

  Future<void> generate(Json quota) async {
    final deckId = deck;
    if (busy || deckId == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final consent = await consentToAi(
        context,
        quota,
        action: 'Tạo câu hỏi nháp',
        sendingImage: false,
      );
      if (!mounted || quota['external'] == true && !consent) return;
      final result = await widget.api.postWithLongTimeout('$_drafts/practice', {
        'deckId': deckId,
        'count': count,
        'consent': consent,
      });
      if (mounted) {
        setState(() {
          data = load();
        });
        await open(result['id'] as String);
      }
    } catch (failure) {
      if (mounted) setState(() => error = assistantError(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LearningContent(
    title: 'Tạo câu hỏi nháp',
    children: [
      LearningLoad(
        future: data,
        retry: () => setState(() {
          data = load();
        }),
        builder: (loaded) {
          final (mine, catalog, quota) = loaded;
          final options = <String, String>{
            for (final collection in [mine, catalog])
              for (final item in jsonItems(collection['items']))
                if (item['canStudy'] == true && (item['cardCount'] as int) > 0)
                  item['id'] as String: item['title'] as String,
          };
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AssistantQuota(usage: quota),
              const SizedBox(height: 12),
              LearningChoice(
                label: 'Bộ thẻ',
                options: options,
                value: deck,
                empty: 'Chọn một bộ thẻ',
                change: (value) {
                  if (!busy) setState(() => deck = value);
                },
              ),
              const SizedBox(height: 8),
              LearningChoice(
                label: 'Số câu',
                options: {for (var n = 1; n <= 5; n++) '$n': '$n câu'},
                value: '$count',
                change: (value) {
                  if (!busy && value != null) {
                    setState(() => count = int.parse(value));
                  }
                },
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  icon: const Icon(Icons.quiz_outlined),
                  label: Text(busy ? 'Đang tạo…' : 'Tạo đề nháp'),
                  onPressed:
                      busy ||
                          !options.containsKey(deck) ||
                          quota['provider'] == 'off'
                      ? null
                      : () => generate(quota),
                ),
              ),
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 24),
      Text('Đề đã lưu', style: Theme.of(context).textTheme.titleLarge),
      LearningLoad(
        future: saved,
        retry: () => setState(() {
          saved = loadSaved();
        }),
        builder: (data) {
          final items = jsonItems(data['items']);
          return Column(
            children: [
              if (items.isEmpty)
                const ListTile(title: Text('Chưa có đề đã lưu.')),
              for (final item in items)
                Card(
                  child: ListTile(
                    title: Text(item['title'] as String),
                    subtitle: Text("${item['count']} câu"),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => open(item['id'] as String),
                  ),
                ),
              if ((data['total'] as int) > (data['size'] as int))
                learningPager(page, data['total'], data['size'], (next) {
                  setState(() {
                    page = next;
                    saved = loadSaved();
                  });
                }),
            ],
          );
        },
      ),
    ],
  );
}

class QuizDraftPracticePage extends StatefulWidget {
  const QuizDraftPracticePage({required this.api, required this.id, super.key});

  final PlatformClient api;
  final String id;

  @override
  State<QuizDraftPracticePage> createState() => _QuizDraftPracticePageState();
}

class _QuizDraftPracticePageState extends State<QuizDraftPracticePage> {
  String get path => '$_drafts/${widget.id}';
  late Future<Json> data = widget.api.get(path);
  final answers = <int, int>{};
  Json? report;
  bool saved = false;
  bool busy = false;
  String? error;

  Future<void> save() => run(() async {
    await widget.api.put('$path/saved', {});
    if (!mounted) return;
    setState(() => saved = true);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Đã lưu vào Đề đã lưu.')));
  });

  Future<void> submit(int count) => run(() async {
    final result = await widget.api.post('$path/submit', {
      'answers': [for (var i = 0; i < count; i++) answers[i]!],
    });
    if (mounted) setState(() => report = result);
  });

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (failure) {
      if (mounted) setState(() => error = assistantError(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/quiz-drafts');
    }
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: data,
    retry: () => setState(() {
      data = widget.api.get(path);
    }),
    builder: (draft) {
      final questions = jsonItems(draft['questions']);
      final graded = report != null;
      final marks = jsonItems(report?['marks']);
      final isSaved = saved || draft['saved'] == true;
      return LearningContent(
        title: draft['title'] as String,
        actions: [
          if (showDetailBackAction(context))
            TextButton.icon(
              icon: const Icon(Icons.arrow_back),
              label: const Text('Tạo đề nháp'),
              onPressed: busy ? null : back,
            ),
          OutlinedButton.icon(
            icon: Icon(isSaved ? Icons.bookmark : Icons.bookmark_add_outlined),
            onPressed: isSaved || busy ? null : save,
            label: Text(isSaved ? 'Đã lưu đề' : 'Lưu đề nháp'),
          ),
        ],
        children: [
          if (busy) const LinearProgressIndicator(),
          Text(
            graded
                ? "Kết quả ${report!['score']}/${report!['total']} câu đúng"
                : 'Đã chọn ${answers.length}/${questions.length} câu',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final (index, question) in questions.indexed)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Câu ${index + 1}. ${question['prompt']}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    RadioGroup<int>(
                      groupValue: answers[index],
                      onChanged: (value) {
                        if (!busy && !graded && value != null) {
                          setState(() => answers[index] = value);
                        }
                      },
                      child: Column(
                        children: [
                          for (final (option, label)
                              in (question['options'] as List).indexed)
                            RadioListTile<int>(
                              value: option,
                              enabled: !busy && !graded,
                              title: Text(label as String),
                              secondary:
                                  graded &&
                                      marks[index]['correctIndex'] == option
                                  ? const Icon(
                                      Icons.check_circle_outline,
                                      semanticLabel: 'Đáp án đúng',
                                    )
                                  : null,
                            ),
                        ],
                      ),
                    ),
                    if (graded) Text(marks[index]['explanationVi'] as String),
                  ],
                ),
              ),
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: graded
                ? OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            answers.clear();
                            report = null;
                            error = null;
                          }),
                    child: const Text('Làm lại đề'),
                  )
                : FilledButton(
                    onPressed: busy || answers.length != questions.length
                        ? null
                        : () => submit(questions.length),
                    child: const Text('Nộp bài'),
                  ),
          ),
        ],
      );
    },
  );
}
