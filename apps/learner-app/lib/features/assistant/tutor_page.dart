import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import 'assistant_ui.dart';

const _ai = '$learningApi/ai';
const _conversations = '$_ai/conversations';
const _scenarios = {
  'RESTAURANT': 'Nhà hàng',
  'AIRPORT': 'Sân bay',
  'FRIENDS': 'Bạn bè',
  'TEACHER': 'Giáo viên',
  'DECK_PRACTICE': 'Luyện từ đã học',
};

class TutorPage extends StatefulWidget {
  const TutorPage({super.key, required this.api});
  final PlatformClient api;
  @override
  State<TutorPage> createState() => _TutorPageState();
}

class _TutorPageState extends State<TutorPage> {
  int page = 0;
  late Future<(Json, Json)> content = load();

  Future<(Json, Json)> load() => (
    widget.api.get(_conversations, query: {'page': page}),
    widget.api.get('$_ai/usage'),
  ).wait;

  void refresh() => setState(() => content = load());

  Future<void> create() async {
    final title = TextEditingController(text: 'Ở nhà hàng');
    var level = 'BEGINNER';
    var scenario = 'RESTAURANT';
    try {
      final created = await showDialog<Json>(
        context: context,
        builder: (context) => LearningDialog(
          title: 'Bắt đầu hội thoại',
          fields: StatefulBuilder(
            builder: (context, redraw) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                learningInput(
                  'Tên hội thoại',
                  title,
                  required: true,
                  maxLength: 100,
                ),
                LearningChoice(
                  label: 'Trình độ',
                  options: learningLevels,
                  value: level,
                  change: (value) => redraw(() => level = value!),
                ),
                const SizedBox(height: 8),
                LearningChoice(
                  label: 'Tình huống',
                  options: _scenarios,
                  value: scenario,
                  change: (value) => redraw(() => scenario = value!),
                ),
              ],
            ),
          ),
          save: () => widget.api.post(_conversations, {
            'title': title.text.trim(),
            'level': level,
            'scenario': scenario,
          }),
        ),
      );
      if (created != null && mounted) await open(created['id'] as String);
    } finally {
      title.dispose();
    }
  }

  Future<void> open(String id) async {
    await context.push('/tutor/$id');
    if (mounted) refresh();
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: content,
    retry: refresh,
    builder: (data) {
      final (result, usage) = data;
      final items = jsonItems(result['items']);
      return LearningContent(
        title: 'Gia sư tiếng Hàn',
        actions: [
          FilledButton.icon(
            icon: const Icon(Icons.add_comment_outlined),
            label: const Text('Hội thoại mới'),
            onPressed: usage['provider'] == 'off' ? null : create,
          ),
        ],
        children: [
          AssistantQuota(usage: usage),
          const SizedBox(height: 10),
          if (items.isEmpty)
            const Text(
              'Chọn một tình huống để luyện nói và nhận góp ý về cách dùng tiếng Hàn.',
            ),
          for (final item in items)
            Card(
              child: ListTile(
                leading: const Icon(Icons.forum_outlined),
                title: Text(item['title'] as String),
                subtitle: Text(
                  '${_scenarios[item['scenario']]} · ${learningLevels[item['level']]}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(item['id'] as String),
              ),
            ),
          learningPager(page, result['total'] as int, result['size'] as int, (
            value,
          ) {
            page = value;
            refresh();
          }),
        ],
      );
    },
  );
}

class TutorChatPage extends StatefulWidget {
  const TutorChatPage({super.key, required this.api, required this.id});
  final PlatformClient api;
  final String id;
  @override
  State<TutorChatPage> createState() => _TutorChatPageState();
}

class _TutorChatPageState extends State<TutorChatPage> {
  final input = TextEditingController();
  final scroll = ScrollController();
  Json? chat;
  Json? usage;
  bool busy = false;
  String? error;
  String? request;
  String? sentText;
  String? pending;
  String? wordImportRequest;
  String? wordImportSignature;
  Timer? poll;
  int pollCount = 0;

  String get path => '$_conversations/${widget.id}';

  @override
  void initState() {
    super.initState();
    unawaited(refresh(scrollToEnd: true));
  }

  @override
  void dispose() {
    poll?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> refresh({bool scrollToEnd = false}) async {
    try {
      final (data, quota) = await (
        widget.api.get(path),
        widget.api.get('$_ai/usage'),
      ).wait;
      if (!mounted) return;
      setState(() {
        chat = data;
        usage = quota;
      });
      if (scrollToEnd) jumpToEnd();
      final running = jsonItems(
        data['messages'],
      ).any((item) => item['status'] == 'PENDING');
      poll?.cancel();
      if (running && pollCount < 22) {
        pollCount++;
        poll = Timer(
          const Duration(seconds: 3),
          () => refresh(scrollToEnd: true),
        );
      } else if (!running) {
        pollCount = 0;
      }
    } catch (e) {
      if (mounted) setState(() => error ??= assistantError(e));
    }
  }

  void jumpToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) {
        scroll.jumpTo(scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> send({String? retryId, String? retryText}) async {
    if (busy) return;
    final text = retryText ?? input.text.trim();
    if (text.isEmpty) return;
    final currentUsage = usage;
    if (currentUsage == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final consent = await consentToAi(
        context,
        currentUsage,
        action: 'Gửi cho gia sư',
        sendingImage: false,
      );
      if (!mounted || currentUsage['external'] == true && !consent) return;
      final id =
          retryId ??
          (sentText == text ? request : null) ??
          assistantRequestId();
      setState(() {
        request = id;
        sentText = text;
        pending = text;
      });
      jumpToEnd();
      final result = await widget.api.postWithLongTimeout('$path/messages', {
        'text': text,
        'requestId': id,
        'consent': consent,
      });
      if (!mounted) return;
      if (input.text.trim() == text) input.clear();
      if (result['status'] == 'READY') {
        request = null;
        sentText = null;
      }
      pollCount = 0;
    } catch (e) {
      if (mounted) setState(() => error = assistantError(e));
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          pending = null;
        });
        await refresh(scrollToEnd: true);
      }
    }
  }

  Future<void> saveWord(Json message, int index, Json word) async {
    await learningAction(context, () async {
      final reviewed = await reviewSuggestion(context, word);
      if (reviewed == null || !mounted) return;
      final target = await chooseImportTarget(context, widget.api, 1);
      if (target == null || !mounted) return;
      final signature = "${message['id']}/$index/$reviewed/$target";
      if (signature != wordImportSignature) {
        wordImportSignature = signature;
        wordImportRequest = assistantRequestId();
      }
      final saved = await widget.api
          .post('$path/messages/${message['id']}/save', {
            'requestId': wordImportRequest,
            'index': index,
            'edited': reviewed,
            'target': target,
          });
      if (mounted) showImported(context, saved);
    });
  }

  Future<void> rename(Json conversation) async {
    final title = TextEditingController(text: conversation['title'] as String);
    try {
      final changed = await showDialog<Json>(
        context: context,
        builder: (context) => LearningDialog(
          title: 'Đổi tên hội thoại',
          fields: learningInput(
            'Tên hội thoại',
            title,
            required: true,
            maxLength: 100,
          ),
          save: () => widget.api.patch(path, {'title': title.text.trim()}),
        ),
      );
      if (changed != null && mounted) await refresh();
    } finally {
      title.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final loaded = chat;
    if (loaded == null) {
      return LearningContent(
        title: 'Gia sư tiếng Hàn',
        children: [
          if (error == null)
            const LinearProgressIndicator()
          else ...[
            Text(error!),
            TextButton(
              onPressed: () => refresh(),
              child: const Text('Tải lại'),
            ),
          ],
        ],
      );
    }
    final conversation = loaded['conversation'] as Json;
    final messages = jsonItems(loaded['messages']);
    final active = messages.any((item) => item['status'] == 'PENDING');
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Hội thoại',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () =>
                        context.canPop() ? context.pop() : context.go('/tutor'),
                  ),
                  Expanded(
                    child: Text(
                      conversation['title'] as String,
                      style: Theme.of(context).textTheme.titleLarge,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đổi tên',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: busy ? null : () => rename(conversation),
                  ),
                  IconButton(
                    tooltip: 'Làm mới hội thoại',
                    icon: const Icon(Icons.refresh),
                    onPressed: () {
                      pollCount = 0;
                      unawaited(refresh(scrollToEnd: true));
                    },
                  ),
                  IconButton(
                    tooltip: 'Xóa hội thoại',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (!await confirmLearning(
                            context,
                            'Xóa hội thoại này và các tin nhắn?',
                          ) ||
                          !mounted) {
                        return;
                      }
                      if (!context.mounted) return;
                      await learningAction(context, () async {
                        await widget.api.delete(path);
                        if (context.mounted) {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/tutor');
                          }
                        }
                      });
                    },
                  ),
                ],
              ),
              if (usage != null) AssistantQuota(usage: usage!),
              const SizedBox(height: 6),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    if (messages.isEmpty)
                      Text(
                        'Tình huống ${_scenarios[conversation['scenario']]}. Hãy gửi một câu bạn muốn luyện hoặc muốn được sửa.',
                      ),
                    for (final message in messages) chatBubble(message),
                    if (pending != null &&
                        !messages.any((item) => item['requestId'] == request))
                      chatBubble({
                        'role': 'USER',
                        'text': pending!,
                        'status': 'PENDING',
                      }),
                    if (busy || active)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: LinearProgressIndicator(),
                      ),
                  ],
                ),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      minLines: 1,
                      maxLines: 3,
                      maxLength: 1500,
                      decoration: const InputDecoration(
                        labelText: 'Nhập câu tiếng Hàn hoặc câu hỏi tiếng Việt',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: busy || active || usage?['provider'] == 'off'
                        ? null
                        : send,
                    child: const Text('Gửi'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget chatBubble(Json message) {
    final isUser = message['role'] == 'USER';
    final suggestions = jsonItems(message['suggestions']);
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Card(
          color: isUser ? Theme.of(context).colorScheme.primaryContainer : null,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isUser
                      ? 'Bạn'
                      : message['provider'] == 'demo'
                      ? 'Gia sư · Demo'
                      : 'Gia sư',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                SelectableText(message['text'] as String),
                if (message['status'] == 'FAILED')
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => send(
                            retryId: message['requestId'] as String,
                            retryText: message['text'] as String,
                          ),
                    child: const Text('Gửi lại'),
                  ),
                if (suggestions.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    children: [
                      for (var index = 0; index < suggestions.length; index++)
                        OutlinedButton.icon(
                          onPressed: () =>
                              saveWord(message, index, suggestions[index]),
                          icon: const Icon(Icons.bookmark_add_outlined),
                          label: Text('Lưu ${suggestions[index]['surface']}'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class QuizDraftPage extends StatefulWidget {
  const QuizDraftPage({super.key, required this.api});
  final PlatformClient api;
  @override
  State<QuizDraftPage> createState() => _QuizDraftPageState();
}

class _QuizDraftPageState extends State<QuizDraftPage> {
  late Future<(Json, Json, Json)> data = load();
  String? deck;
  int count = 2;
  bool busy = false;
  Json? draft;
  String? error;

  Future<(Json, Json, Json)> load() => (
    widget.api.get('$learningApi/decks', query: {'size': 100}),
    widget.api.get('$learningApi/catalog/decks', query: {'size': 100}),
    widget.api.get('$_ai/usage'),
  ).wait;

  Future<void> generate(Json quota) async {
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
      final result = await widget.api.postWithLongTimeout('$_ai/quiz-drafts', {
        'deckId': deck,
        'count': count,
        'consent': consent,
      });
      if (mounted) {
        setState(() {
          draft = result;
          data = load();
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = assistantError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: data,
    retry: () => setState(() => data = load()),
    builder: (loaded) {
      final (mine, catalog, quota) = loaded;
      final options = <String, String>{};
      for (final collection in [mine, catalog]) {
        for (final value in jsonItems(collection['items'])) {
          if (value['canStudy'] == true && (value['cardCount'] as int) > 0) {
            options[value['id'] as String] = value['title'] as String;
          }
        }
      }
      return LearningContent(
        title: 'Tạo câu hỏi nháp',
        actions: [
          FilledButton.icon(
            icon: const Icon(Icons.quiz_outlined),
            label: Text(busy ? 'Đang tạo…' : 'Tạo đề nháp'),
            onPressed: busy || deck == null || quota['provider'] == 'off'
                ? null
                : () => generate(quota),
          ),
        ],
        children: [
          AssistantQuota(usage: quota),
          const SizedBox(height: 10),
          LearningChoice(
            label: 'Bộ thẻ',
            options: options,
            value: deck,
            empty: 'Chọn một bộ thẻ',
            change: (value) {
              if (!busy) {
                setState(() {
                  deck = value;
                  draft = null;
                });
              }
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
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (draft != null) ...[
            const SizedBox(height: 12),
            Text(
              'Bản nháp · Kiểm tra đáp án và lời giải trước khi sử dụng.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final question in jsonItems(draft!['questions']))
              Card(
                child: ExpansionTile(
                  title: Text(question['prompt'] as String),
                  children: [
                    for (final (i, choice)
                        in (question['options'] as List).indexed)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          i == question['correctIndex']
                              ? Icons.check_circle_outline
                              : Icons.radio_button_unchecked,
                        ),
                        title: Text(choice as String),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(question['explanationVi'] as String),
                    ),
                  ],
                ),
              ),
          ],
        ],
      );
    },
  );
}
