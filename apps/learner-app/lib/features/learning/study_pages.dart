import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

class StudyHome extends StatefulWidget {
  const StudyHome({super.key, required this.session});
  final SessionController session;

  @override
  State<StudyHome> createState() => _StudyHomeState();
}

class _StudyHomeState extends State<StudyHome> {
  late var overview = load();
  Future<(Json, Json)> load() => (
    widget.session.api.get('$learningApi/me/stats', query: {'period': 'DAY'}),
    widget.session.api.get('$learningApi/review/queue', query: {'limit': 1}),
  ).wait;
  void refresh() => setState(() => overview = load());

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: overview,
    retry: refresh,
    builder: (data) {
      final (stats, queue) = data;
      final active = queue['activeSessionId'] as String?;
      final available = (queue['dueCount'] as int) + (queue['newCount'] as int);
      final minutes = (stats['todayDurationSeconds'] as int) / 60;
      final goal = stats['dayMinutesGoal'] as int;
      return LearningContent(
        title: 'Chào ${widget.session.profile?['displayName'] ?? 'bạn'}!',
        maxWidth: 820,
        children: [
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ôn tập hôm nay',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "${queue['dueCount']} thẻ đến hạn · ${queue['newCount']} thẻ mới có thể học",
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: Text(
                      active != null ? 'Tiếp tục phiên ôn' : 'Bắt đầu ôn',
                    ),
                    onPressed: active == null && available == 0
                        ? null
                        : () => context.go(
                            active == null
                                ? '/study'
                                : '/study?session=$active',
                          ),
                  ),
                  if (active == null && available == 0)
                    const Text(
                      'Thêm thẻ vào thư viện hoặc khám phá bộ thẻ trong Catalog.',
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Mục tiêu hôm nay',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${minutes.toStringAsFixed(1)} / $goal phút · ${stats['todayReviewed']} lượt ôn',
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: (minutes / goal).clamp(0.0, 1.0),
                  ),
                  const SizedBox(height: 8),
                  Text("${stats['streak']} ngày học liên tiếp"),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (final shortcut in [
            ('/scan', 'Quét và dịch chữ Hàn', Icons.document_scanner_outlined),
            ('/tutor', 'Luyện với gia sư AI', Icons.forum_outlined),
            ('/decks', 'Thư viện bộ thẻ', Icons.style_outlined),
            ('/dictionary', 'Tra từ vựng', Icons.translate),
            ('/mistakes', 'Sổ tay lỗi sai', Icons.fact_check_outlined),
            ('/reminders', 'Lịch nhắc học', Icons.notifications_none),
          ])
            Card(
              child: ListTile(
                leading: Icon(shortcut.$3),
                title: Text(shortcut.$2),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go(shortcut.$1),
              ),
            ),
        ],
      );
    },
  );
}

class StudySessionPage extends StatefulWidget {
  const StudySessionPage({super.key, required this.api, required this.params});
  final PlatformClient api;
  final Map<String, String> params;
  @override
  State<StudySessionPage> createState() => _StudySessionPageState();
}

class _StudySessionPageState extends State<StudySessionPage> {
  static const ratings = {
    'AGAIN': 'Quên',
    'HARD': 'Khó',
    'GOOD': 'Nhớ',
    'EASY': 'Dễ',
  };
  final elapsed = Stopwatch()..start();
  late Future<Json> session = begin();
  Json? pendingEvent;
  String? error;
  bool flipped = false;
  bool busy = false;

  Future<Json> begin() {
    final existing = widget.params['session'];
    if (existing != null) {
      return widget.api.get('$learningApi/study-sessions/$existing');
    }
    return widget.api.post('$learningApi/study-sessions', {
      if (widget.params['deck'] != null) 'deckId': widget.params['deck'],
      if (widget.params['mistake'] != null)
        'mistakeCardId': widget.params['mistake'],
      if (widget.params['direction'] != null)
        'direction': widget.params['direction'],
      'order': widget.params['order'] ?? 'ORDERED',
    });
  }

  Future<void> refreshSession(String id) async {
    setState(() {
      error = null;
      pendingEvent = null;
      flipped = false;
      session = widget.api.get('$learningApi/study-sessions/$id');
      elapsed.reset();
    });
  }

  Future<void> rate(Json data, Json card, String rating) async {
    final id = data['id'] as String;
    final event =
        pendingEvent ??
        {
          'eventId': newEventId(),
          'sessionId': id,
          'cardId': card['cardId'],
          'baseVersion': card['version'],
          'rating': rating,
          'durationMs': elapsed.elapsedMilliseconds.clamp(0, 300000),
        };
    setState(() {
      pendingEvent = event;
      busy = true;
      error = null;
    });
    try {
      final result = await widget.api.post('$learningApi/reviews', event);
      final updated = await widget.api.get('$learningApi/study-sessions/$id');
      if (!mounted) return;
      setState(() {
        pendingEvent = null;
        flipped = false;
        session = Future.value(updated);
        elapsed.reset();
      });
      final next = result['dueAt'] as String?;
      if (next != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Ôn lại ${localDateTime(next)} theo giờ thiết bị'),
            ),
          );
      }
    } on ClientFailure catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String newEventId() {
    final rng = Random.secure();
    final bytes = List.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final raw = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${raw.substring(0, 8)}-${raw.substring(8, 12)}-${raw.substring(12, 16)}-${raw.substring(16, 20)}-${raw.substring(20)}';
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: session,
    retry: () => setState(() => session = begin()),
    builder: (data) {
      final cards = jsonItems(data['pending']);
      final summary = data['summary'] as Json;
      final closed = data['endedAt'] != null;
      final card = cards.firstOrNull;
      final id = data['id'] as String;
      final total = data['totalCards'] as int;
      final deckMismatch =
          widget.params['deck'] != null &&
              widget.params['deck'] != data['deckId'] ||
          widget.params['mistake'] != null &&
              (data['mode'] != 'MISTAKE' ||
                  (card != null && card['cardId'] != widget.params['mistake']));
      return LearningContent(
        maxWidth: 680,
        title: closed ? 'Tổng kết phiên ôn' : 'Ôn flashcard',
        actions: [
          if (!closed)
            TextButton.icon(
              icon: const Icon(Icons.pause_circle_outline),
              label: const Text('Tạm dừng'),
              onPressed: busy ? null : () => context.go('/home'),
            ),
          if (!closed)
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (!await confirmLearning(
                            context,
                            'Kết thúc phiên ôn hiện tại?',
                          ) ||
                          !mounted) {
                        return;
                      }
                      setState(() {
                        error = null;
                        pendingEvent = null;
                        session = widget.api.post(
                          '$learningApi/study-sessions/$id/complete',
                        );
                      });
                    },
              child: const Text('Kết thúc phiên'),
            ),
          if (closed)
            FilledButton(
              onPressed: () => context.go('/home'),
              child: const Text('Về trang học'),
            ),
        ],
        children: [
          if (closed)
            Card(
              child: ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: Text("${summary['reviewed']} lượt ôn"),
                subtitle: Text(
                  "${summary['remembered']} lượt nhớ · ${summary['missed']} lượt quên · ${summary['durationSeconds']} giây",
                ),
              ),
            )
          else ...[
            if (deckMismatch)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(
                  'Bạn đang tiếp tục một phiên đang mở. Kết thúc phiên này để chuyển sang bộ hoặc thẻ khác.',
                ),
              ),
            Text("${summary['reviewed']} / $total thẻ đã ôn"),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: total == 0
                  ? 0
                  : ((summary['reviewed'] as int) / total).clamp(0.0, 1.0),
            ),
            const SizedBox(height: 14),
            if (card == null)
              Text(
                summary['reviewed'] == total
                    ? 'Bạn đã ôn hết thẻ trong phiên này.'
                    : 'Phiên này không còn thẻ khả dụng. Bạn có thể kết thúc phiên.',
              ),
            if (card != null) ...[
              Text(cardDirections[card['direction']] ?? ''),
              const SizedBox(height: 8),
              Card(
                clipBehavior: Clip.antiAlias,
                color: Theme.of(context).colorScheme.primaryContainer,
                child: InkWell(
                  onTap: busy || pendingEvent != null
                      ? null
                      : () => setState(() => flipped = !flipped),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 222),
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            flipped ? 'Mặt sau' : 'Mặt trước',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            card[flipped ? 'back' : 'front'] as String,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          if (flipped &&
                              (card['exampleKo'] as String? ?? '')
                                  .isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              card['exampleKo'] as String,
                              textAlign: TextAlign.center,
                            ),
                            Text(
                              card['exampleVi'] as String? ?? '',
                              textAlign: TextAlign.center,
                            ),
                          ],
                          const SizedBox(height: 12),
                          Text(
                            flipped
                                ? 'Nhấn để xem mặt trước'
                                : 'Nhấn để lật thẻ',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (flipped) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Thẻ văn bản · Chưa có âm thanh'),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in ratings.entries)
                      FilledButton.tonal(
                        onPressed:
                            busy ||
                                (pendingEvent != null &&
                                    pendingEvent!['rating'] != entry.key)
                            ? null
                            : () => rate(data, card, entry.key),
                        child: Text(
                          pendingEvent?['rating'] == entry.key && error != null
                              ? 'Gửi lại · ${entry.value}'
                              : entry.value,
                        ),
                      ),
                  ],
                ),
              ],
            ],
            if (busy) const LinearProgressIndicator(),
            if (error != null) ...[
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              TextButton(
                onPressed: () => refreshSession(id),
                child: const Text('Đồng bộ phiên ôn'),
              ),
            ],
          ],
        ],
      );
    },
  );
}

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key, required this.api});
  final PlatformClient api;
  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  String period = 'WEEK';
  late Future<Json> stats = load();

  Future<Json> load() =>
      widget.api.get('$learningApi/me/stats', query: {'period': period});
  void refresh() => setState(() => stats = load());

  @override
  Widget build(BuildContext context) => LearningContent(
    title: 'Tiến độ học',
    actions: [
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'DAY', label: Text('Ngày')),
          ButtonSegment(value: 'WEEK', label: Text('Tuần')),
          ButtonSegment(value: 'MONTH', label: Text('Tháng')),
        ],
        selected: {period},
        onSelectionChanged: (v) {
          period = v.single;
          refresh();
        },
      ),
    ],
    children: [
      LearningLoad(
        future: stats,
        retry: refresh,
        builder: (data) {
          final days = jsonItems(data['days']);
          final count = days.fold<int>(
            0,
            (sum, day) => sum + (day['reviewed'] as int),
          );
          final minutes =
              days.fold<int>(
                0,
                (sum, day) => sum + (day['durationSeconds'] as int),
              ) /
              60;
          final maxPerDay = days.fold<int>(
            1,
            (top, day) => max(top, day['reviewed'] as int),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text("${data['from']} → ${data['to']} · ${data['timezone']}"),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.insights),
                  title: Text(
                    '$count lượt ôn · ${minutes.toStringAsFixed(1)} phút',
                  ),
                  subtitle: Text(
                    "${data['remembered']} thẻ ghi nhớ tốt · ${data['streak']} ngày liên tiếp",
                  ),
                ),
              ),
              for (final day in days.reversed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text("${day['date']} · ${day['reviewed']} lượt ôn"),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: LinearProgressIndicator(
                          value: (day['reviewed'] as int) / maxPerDay,
                          semanticsLabel: 'Lượt ôn ngày ${day['date']}',
                        ),
                      ),
                      Text(
                        "${day['remembered']} nhớ · ${day['missed']} quên · ${day['sessions']} phiên",
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class MistakesPage extends StatefulWidget {
  const MistakesPage({super.key, required this.api});
  final PlatformClient api;
  @override
  State<MistakesPage> createState() => _MistakesPageState();
}

class _MistakesPageState extends State<MistakesPage> {
  int page = 0;
  late Future<Json> records = load();
  Future<Json> load() =>
      widget.api.get('$learningApi/me/mistakes', query: {'page': page});
  void refresh([int? next]) => setState(() {
    page = next ?? page;
    records = load();
  });

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: records,
    retry: refresh,
    builder: (data) {
      final items = jsonItems(data['items']);
      return LearningContent(
        title: 'Sổ tay lỗi sai',
        children: [
          if (items.isEmpty)
            const Text(
              'Khi bạn chọn Quên trong phiên ôn, thẻ sẽ xuất hiện ở đây.',
            ),
          for (final item in items)
            Card(
              child: ExpansionTile(
                title: Text(item['front'] as String),
                subtitle: Text(
                  "${item['timesForgotten']} lần quên · ${item['improved'] == true ? 'Đã cải thiện' : 'Cần ôn lại'}",
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Đáp án · ${item['back']}'),
                  Text(
                    'Lần quên gần nhất · ${localDateTime(item['lastForgotten'] as String)}',
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton(
                    onPressed: () =>
                        context.go('/study?mistake=${item['cardId']}'),
                    child: const Text('Ôn lại thẻ này'),
                  ),
                ],
              ),
            ),
          learningPager(
            page,
            data['total'] as int,
            data['size'] as int,
            refresh,
          ),
        ],
      );
    },
  );
}

String localDateTime(String date) {
  final instant = DateTime.tryParse(date)?.toLocal();
  if (instant == null) return date;
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${pad(instant.day)}/${pad(instant.month)}/${instant.year} ${pad(instant.hour)}:${pad(instant.minute)}';
}
