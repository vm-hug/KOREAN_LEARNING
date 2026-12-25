import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

const _quiz = '$learningApi/quizzes';
const _attempt = '$learningApi/quiz-attempts';

class WeeklyQuizPage extends StatefulWidget {
  const WeeklyQuizPage({super.key, required this.api});
  final PlatformClient api;
  @override
  State<WeeklyQuizPage> createState() => _WeeklyQuizPageState();
}

class _WeeklyQuizPageState extends State<WeeklyQuizPage> {
  late Future<(Json, List<Json>)> data = load();
  bool busy = false;
  String? error;

  Future<(Json, List<Json>)> load() => (
    widget.api.get('$_quiz/weekly'),
    widget.api.getList('$_quiz/history'),
  ).wait;

  void refresh() => setState(() => data = load());

  Future<void> open(Json week) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final existing = week['attemptId'];
      if (existing != null) {
        await context.push('/skills/weekly/$existing');
      } else {
        final quiz = week['id'] == null
            ? await widget.api.post('$_quiz/weekly')
            : week;
        final id = quiz['id'];
        if (id == null) {
          if (mounted) refresh();
          return;
        }
        final attempt = await widget.api.post('$_quiz/$id/attempts');
        if (mounted) await context.push('/skills/weekly/${attempt['id']}');
      }
      if (mounted) refresh();
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: data,
    retry: refresh,
    builder: (value) {
      final (week, history) = value;
      final accessChanged = week['status'] == 'ACCESS_CHANGED';
      final ready = !accessChanged && week['status'] != 'NOT_ENOUGH';
      return LearningContent(
        title: 'Kiểm tra tuần',
        children: [
          Text('Tuần bắt đầu ${week['weekStart']} · ${week['timezone']}'),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    accessChanged
                        ? 'Bộ thẻ trong đề đang bị khóa'
                        : !ready
                        ? 'Chưa đủ từ đã ôn'
                        : week['status'] == 'MINI'
                        ? 'Bài kiểm tra ngắn'
                        : 'Bài kiểm tra tuần',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    accessChanged
                        ? 'Bạn có thể mở lại đề khi có quyền học bộ thẻ.'
                        : !ready
                        ? 'Ôn ít nhất hai từ khác nhau trong tuần để tạo bài kiểm tra.'
                        : week['id'] == null
                        ? '${week['learnedCount']} từ đủ điều kiện để tạo đề.'
                        : '${week['count']} câu · đề đã lưu cho tuần này.',
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (ready)
                    FilledButton(
                      onPressed: busy ? null : () => open(week),
                      child: Text(
                        week['submittedAt'] != null
                            ? 'Xem kết quả'
                            : week['attemptId'] != null
                            ? 'Tiếp tục làm bài'
                            : 'Bắt đầu làm bài',
                      ),
                    )
                  else
                    OutlinedButton(
                      onPressed: () => context.push('/home'),
                      child: const Text('Đi tới ôn tập'),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Kết quả các tuần',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (history.isEmpty) const Text('Bạn chưa nộp bài kiểm tra nào.'),
          for (final row in history)
            Card(
              child: ListTile(
                title: Text('Tuần ${row['weekStart']}'),
                subtitle: Text('${row['score']}/${row['total']} câu đúng'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/skills/weekly/${row['id']}'),
              ),
            ),
          TextButton.icon(
            onPressed: () => context.push('/mistakes/quiz'),
            icon: const Icon(Icons.history_edu_outlined),
            label: const Text('Xem lỗi bài kiểm tra'),
          ),
        ],
      );
    },
  );
}

class WeeklyAttemptPage extends StatefulWidget {
  const WeeklyAttemptPage({super.key, required this.api, required this.id});
  final PlatformClient api;
  final String id;
  @override
  State<WeeklyAttemptPage> createState() => _WeeklyAttemptPageState();
}

class _WeeklyAttemptPageState extends State<WeeklyAttemptPage> {
  late Future<Json> data = load();
  final answers = <String, String>{};
  bool sending = false;
  String? error;
  String get path => '$_attempt/${widget.id}';
  Future<Json> load() => widget.api.get(path);

  Future<void> submit() async {
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final result = await widget.api.post('$path/submit', {
        'answers': Map<String, String>.of(answers),
      });
      if (mounted) setState(() => data = Future.value(result));
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: data,
    retry: () => setState(() => data = load()),
    builder: (attempt) {
      final report = attempt['report'] as Json?;
      if (report != null) return result(attempt, report);
      final questions = jsonItems(attempt['questions']);
      final answered = answers.values
          .where((value) => value.trim().isNotEmpty)
          .length;
      return LearningContent(
        title: 'Bài kiểm tra tuần ${attempt['weekStart']}',
        maxWidth: 680,
        children: [
          for (final (i, question) in questions.indexed)
            questionCard(i, question),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: sending || answered != questions.length
                  ? null
                  : submit,
              child: Text(
                sending
                    ? 'Đang chấm…'
                    : 'Nộp bài ($answered/${questions.length})',
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget questionCard(int index, Json question) {
    final id = question['id'] as String;
    final options = jsonItems(question['options']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${index + 1}. ${question['prompt']}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            if (options.isEmpty)
              TextFormField(
                key: ValueKey(id),
                initialValue: answers[id],
                enabled: !sending,
                maxLength: 250,
                decoration: const InputDecoration(labelText: 'Viết tiếng Hàn'),
                onChanged: (value) => setState(() => answers[id] = value),
              )
            else
              Wrap(
                spacing: 8,
                children: [
                  for (final option in options)
                    ChoiceChip(
                      label: Text(option['text'] as String),
                      selected: answers[id] == option['id'],
                      onSelected: sending
                          ? null
                          : (_) => setState(
                              () => answers[id] = option['id'] as String,
                            ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget result(Json attempt, Json report) => LearningContent(
    title: 'Kết quả tuần ${attempt['weekStart']}',
    children: [
      Text(
        '${report['score']}/${report['total']} câu đúng',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      if ((report['weakWords'] as List).isNotEmpty)
        Text('Từ cần ôn · ${(report['weakWords'] as List).join(', ')}'),
      for (final item in jsonItems(report['items']))
        Card(
          child: ListTile(
            leading: Icon(
              item['correct'] == true
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
            ),
            title: Text(item['prompt'] as String),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bạn trả lời · ${item['answer']}'),
                Text('Đáp án · ${item['expected']}'),
                Text(item['explanation'] as String),
              ],
            ),
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: () => context.push('/mistakes/quiz'),
          child: const Text('Mở sổ tay lỗi bài kiểm tra'),
        ),
      ),
    ],
  );
}

class QuizMistakesPage extends StatefulWidget {
  const QuizMistakesPage({super.key, required this.api});
  final PlatformClient api;
  @override
  State<QuizMistakesPage> createState() => _QuizMistakesPageState();
}

class _QuizMistakesPageState extends State<QuizMistakesPage> {
  int page = 0;
  bool quiz = true;
  late Future<Json> data = load();
  Future<Json> load() => widget.api.get(
    quiz ? '$learningApi/quiz-mistakes' : '$learningApi/skill-mistakes',
    query: {'page': page},
  );

  void refresh([int? next]) => setState(() {
    page = next ?? page;
    data = load();
  });

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: data,
    retry: refresh,
    builder: (result) => LearningContent(
      title: 'Lỗi luyện kỹ năng',
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Kiểm tra tuần'),
              selected: quiz,
              onSelected: (_) {
                if (!quiz) {
                  quiz = true;
                  refresh(0);
                }
              },
            ),
            ChoiceChip(
              label: const Text('Bài luyện'),
              selected: !quiz,
              onSelected: (_) {
                if (quiz) {
                  quiz = false;
                  refresh(0);
                }
              },
            ),
          ],
        ),
        if (jsonItems(result['items']).isEmpty)
          const Text('Chưa có câu trả lời sai.'),
        if (!quiz)
          for (final row in jsonItems(result['items']))
            Card(
              child: ExpansionTile(
                title: Text(row['prompt'] as String),
                subtitle: Text(
                  'Đáp án · ${(row['feedback'] as Json)['expected']}',
                ),
                children: [
                  ListTile(
                    title: Text(
                      'Bạn trả lời · ${(row['feedback'] as Json)['answer']}',
                    ),
                    subtitle: Text(
                      (row['feedback'] as Json)['explanation'] as String,
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        context.push('/skills/exercises/${row['exerciseId']}'),
                    child: const Text('Làm lại bài luyện'),
                  ),
                ],
              ),
            )
        else
          for (final row in jsonItems(result['items']))
            Card(
              child: ExpansionTile(
                title: Text(row['front'] as String),
                subtitle: Text('Đáp án · ${row['expected']}'),
                children: [
                  ListTile(
                    title: Text('Bạn trả lời · ${row['answer']}'),
                    subtitle: Text(row['explanation'] as String),
                  ),
                  TextButton(
                    onPressed: () =>
                        context.push('/skills/weekly/${row['attemptId']}'),
                    child: const Text('Xem bài đã nộp'),
                  ),
                ],
              ),
            ),
        learningPager(
          page,
          result['total'] as int,
          result['size'] as int,
          refresh,
        ),
      ],
    ),
  );
}
