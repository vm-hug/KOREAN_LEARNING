import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import 'review_flashcard.dart';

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
        title: 'Hôm nay học tiếng Hàn nhé!',
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final hero = SeoulPanel(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF233BBC), Color(0xFF3E63F0)],
                ),
                bordered: false,
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.style_outlined, color: Colors.white),
                    const SizedBox(height: 12),
                    Text(
                      'Ôn tập hôm nay',
                      style: Theme.of(
                        context,
                      ).textTheme.headlineMedium?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "${queue['dueCount']} thẻ đến hạn · ${queue['newCount']} thẻ mới",
                      style: const TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: teal,
                      ),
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
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text(
                          'Thêm thẻ vào thư viện hoặc khám phá bộ thẻ trong Catalog.',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                  ],
                ),
              );
              final goalCard = SeoulPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.local_fire_department_rounded,
                          color: seoulWarm,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            "${stats['streak']} ngày học liên tiếp",
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text('Mục tiêu hôm nay'),
                    const SizedBox(height: 4),
                    Text(
                      '${minutes.toStringAsFixed(1)} / $goal phút · ${stats['todayReviewed']} lượt ôn',
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: (minutes / goal).clamp(0.0, 1.0),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ],
                ),
              );
              return constraints.maxWidth >= 690
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: hero),
                        const SizedBox(width: 16),
                        Expanded(flex: 3, child: goalCard),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [hero, const SizedBox(height: 12), goalCard],
                    );
            },
          ),
          const SizedBox(height: 24),
          Text(
            'Công cụ học tập',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final shortcut in [
                  (
                    '/scan',
                    'Quét và dịch chữ Hàn',
                    Icons.document_scanner_outlined,
                  ),
                  ('/skills', 'Luyện kỹ năng', Icons.school_outlined),
                  (
                    '/skills/weekly',
                    'Kiểm tra tuần',
                    Icons.fact_check_outlined,
                  ),
                  ('/purchases', 'Lịch sử mua', Icons.receipt_long_outlined),
                  ('/tutor', 'Luyện với gia sư AI', Icons.forum_outlined),
                  ('/decks', 'Thư viện bộ thẻ', Icons.style_outlined),
                  (
                    '/offline',
                    'Ôn offline',
                    Icons.download_for_offline_outlined,
                  ),
                  (
                    '/vocabulary-import',
                    'Nhập từ CSV hoặc Excel',
                    Icons.upload_file_outlined,
                  ),
                  ('/dictionary', 'Tra từ vựng', Icons.translate),
                  ('/mistakes', 'Sổ tay lỗi sai', Icons.fact_check_outlined),
                  ('/reminders', 'Lịch nhắc học', Icons.notifications_none),
                ])
                  SizedBox(
                    width: constraints.maxWidth >= 740
                        ? (constraints.maxWidth - 24) / 3
                        : (constraints.maxWidth >= 300
                              ? (constraints.maxWidth - 12) / 2
                              : constraints.maxWidth),
                    child: Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => context.go(shortcut.$1),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  gradient:
                                      shortcut.$1 == '/scan' ||
                                          shortcut.$1 == '/tutor'
                                      ? seoulAiGradient
                                      : null,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  shortcut.$3,
                                  size: 21,
                                  color:
                                      shortcut.$1 == '/scan' ||
                                          shortcut.$1 == '/tutor'
                                      ? Colors.white
                                      : Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                shortcut.$2,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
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
              ReviewFlashcard(
                key: ValueKey((id, card['cardId'], card['version'])),
                card: card,
                flipped: flipped,
                onFlip: busy || pendingEvent != null
                    ? null
                    : () => setState(() => flipped = !flipped),
              ),
              if (flipped) ...[
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 525 ? 4 : 2;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in ratings.entries)
                          SizedBox(
                            width:
                                (constraints.maxWidth - (columns - 1) * 8) /
                                columns,
                            child: _RatingButton(
                              rating: entry.key,
                              newCard: card['state'] == 'NEW',
                              label:
                                  pendingEvent?['rating'] == entry.key &&
                                      error != null
                                  ? 'Gửi lại · ${entry.value}'
                                  : entry.value,
                              onPressed:
                                  busy ||
                                      (pendingEvent != null &&
                                          pendingEvent!['rating'] != entry.key)
                                  ? null
                                  : () => rate(data, card, entry.key),
                            ),
                          ),
                      ],
                    );
                  },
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

class _RatingButton extends StatelessWidget {
  const _RatingButton({
    required this.rating,
    required this.newCard,
    required this.label,
    required this.onPressed,
  });
  final String rating;
  final bool newCard;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final (accent, background, foreground, hint) = switch (rating) {
      'AGAIN' => (
        const Color(0xFFDC2626),
        const Color(0xFFFEF2F2),
        const Color(0xFF991B1B),
        'Sau 1 phút',
      ),
      'HARD' => (
        const Color(0xFFD97706),
        const Color(0xFFFFFBEB),
        const Color(0xFF92400E),
        newCard ? 'Sau 10 phút' : 'Khoảng ôn ngắn',
      ),
      'GOOD' => (
        const Color(0xFF059669),
        const Color(0xFFECFDF5),
        const Color(0xFF065F46),
        newCard ? 'Sau 1 ngày' : 'Khoảng ôn vừa',
      ),
      _ => (
        const Color(0xFF0284C7),
        const Color(0xFFF0F9FF),
        const Color(0xFF075985),
        newCard ? 'Sau 4 ngày' : 'Khoảng ôn dài',
      ),
    };
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: dark
            ? Color.alphaBlend(accent.withValues(alpha: .23), colors.surface)
            : background,
        foregroundColor: dark ? background : foreground,
        side: BorderSide(color: accent.withValues(alpha: .28)),
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
      ),
      onPressed: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11),
          ),
        ],
      ),
    );
  }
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
        actions: [
          OutlinedButton(
            onPressed: () => context.push('/mistakes/quiz'),
            child: const Text('Lỗi luyện kỹ năng và kiểm tra tuần'),
          ),
        ],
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
