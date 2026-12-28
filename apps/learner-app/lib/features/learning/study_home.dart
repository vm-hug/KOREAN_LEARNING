import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import '../../app/learning_navigation.dart';
import 'study_duration.dart';

class StudyHome extends StatefulWidget {
  const StudyHome({super.key, required this.api});

  final PlatformClient api;

  @override
  State<StudyHome> createState() => _StudyHomeState();
}

class _StudyHomeState extends State<StudyHome> {
  late Future<(Json, Json)> overview = load();

  Future<(Json, Json)> load() => (
    widget.api.get('$learningApi/me/stats', query: {'period': 'DAY'}),
    widget.api.get('$learningApi/review/queue', query: {'limit': 1}),
  ).wait;

  void refresh() {
    final next = load();
    setState(() {
      overview = next;
    });
  }

  @override
  Widget build(BuildContext context) => LearningContent(
    title: 'Trang học',
    children: [
      LearningLoad(
        future: overview,
        retry: refresh,
        builder: (data) => _TodayOverview(stats: data.$1, queue: data.$2),
      ),
      const SizedBox(height: 24),
      Text('Công cụ học tập', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      const _ToolGrid(featured: true),
      const SizedBox(height: 10),
      const _ToolGrid(featured: false),
    ],
  );
}

class _TodayOverview extends StatelessWidget {
  const _TodayOverview({required this.stats, required this.queue});

  final Json stats;
  final Json queue;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final width = constraints.maxWidth / textScale;
      final hero = _ReviewHero(
        due: queue['dueCount'] as int,
        fresh: queue['newCount'] as int,
        sessionId: queue['activeSessionId'] as String?,
      );
      final goal = _GoalCard(
        minutes: stats['dayMinutesGoal'] as int,
        seconds: stats['todayDurationSeconds'] as int,
        reviewed: stats['todayReviewed'] as int,
      );
      final streak = _StreakCard(days: stats['streak'] as int);
      if (width >= 660) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: gap,
          children: [
            Expanded(flex: 5, child: hero),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [goal, streak],
              ),
            ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: [
          hero,
          if (width >= 310)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [
                  Expanded(flex: 3, child: goal),
                  Expanded(flex: 2, child: streak),
                ],
              ),
            )
          else ...[
            goal,
            streak,
          ],
        ],
      );
    },
  );
}

class _ReviewHero extends StatelessWidget {
  const _ReviewHero({
    required this.due,
    required this.fresh,
    required this.sessionId,
  });

  final int due;
  final int fresh;
  final String? sessionId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canReview = sessionId != null || due + fresh > 0;
    return SeoulPanel(
      radius: 24,
      bordered: false,
      padding: const EdgeInsets.all(18),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF172A83), Color(0xFF344FD4)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  'Ôn tập hôm nay',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const _IconTile(
                icon: Icons.style_outlined,
                foreground: Colors.white,
                background: Color(0x24FFFFFF),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Expanded(
                child: _QueueCount(value: due, label: 'Thẻ đến hạn'),
              ),
              Expanded(
                child: _QueueCount(value: fresh, label: 'Thẻ mới'),
              ),
            ],
          ),
          if (!canReview)
            Text(
              'Hôm nay chưa có thẻ cần ôn.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFFE4EBFF),
              ),
            ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF2545CD),
            ),
            icon: Icon(
              canReview ? Icons.play_arrow_rounded : Icons.explore_outlined,
            ),
            label: Text(
              sessionId != null
                  ? 'Tiếp tục phiên ôn'
                  : canReview
                  ? 'Bắt đầu ôn'
                  : 'Xem bộ thẻ',
              textAlign: TextAlign.center,
            ),
            onPressed: () {
              if (!canReview) {
                _openTool(context, '/decks');
                return;
              }
              context.go(
                Uri(
                  path: '/study',
                  queryParameters: sessionId == null
                      ? null
                      : {'session': sessionId!},
                ).toString(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _QueueCount extends StatelessWidget {
  const _QueueCount({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x1AFFFFFF),
        border: Border.all(color: const Color(0x24FFFFFF)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$value',
              style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
            ),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFFE4EBFF),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.minutes,
    required this.seconds,
    required this.reviewed,
  });

  final int minutes;
  final int seconds;
  final int reviewed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final value = minutes > 0
        ? (seconds / (minutes * 60)).clamp(0.0, 1.0)
        : 0.0;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/stats'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 7,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Mục tiêu hôm nay',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: colors.primary,
                  ),
                ],
              ),
              Text(
                '${formatStudyDuration(seconds)} / $minutes phút',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              LinearProgressIndicator(
                value: value,
                minHeight: 6,
                borderRadius: BorderRadius.circular(8),
                backgroundColor: colors.primaryContainer,
                semanticsLabel: 'Mục tiêu ôn hôm nay',
              ),
              Text(
                '$reviewed lượt ôn',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tint = colors.brightness == Brightness.dark
        ? const Color(0xFFFFA38D)
        : const Color(0xFFC64B2F);
    return SeoulPanel(
      padding: const EdgeInsets.all(12),
      color: Color.alphaBlend(tint.withValues(alpha: .07), colors.surface),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          Icon(Icons.local_fire_department_rounded, color: tint, size: 22),
          Text('$days ngày', style: theme.textTheme.titleMedium),
          Text('Học liên tiếp', style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _ToolGrid extends StatelessWidget {
  const _ToolGrid({required this.featured});

  final bool featured;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 10.0;
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = switch (constraints.maxWidth / textScale) {
        >= 730 when !featured => 3,
        >= 290 => 2,
        _ => 1,
      };
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (path, title, icon) in studyTools)
            if (featured == (path == '/scan' || path == '/tutor'))
              SizedBox(
                width: width,
                child: _ToolTile(
                  path: path,
                  title: title,
                  icon: icon,
                  featured: featured,
                ),
              ),
        ],
      );
    },
  );
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.path,
    required this.title,
    required this.icon,
    required this.featured,
  });

  final String path;
  final String title;
  final IconData icon;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tint = path == '/tutor' ? colors.secondary : colors.primary;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: featured
          ? Color.alphaBlend(tint.withValues(alpha: .09), colors.surface)
          : colors.surface,
      child: InkWell(
        onTap: () => _openTool(context, path),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: featured
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _IconTile(
                          icon: icon,
                          foreground: tint,
                          background: tint.withValues(alpha: .13),
                        ),
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: tint,
                          size: 18,
                        ),
                      ],
                    ),
                    Text(title, style: theme.textTheme.titleSmall),
                  ],
                )
              : Row(
                  spacing: 8,
                  children: [
                    _IconTile(
                      icon: icon,
                      foreground: colors.primary,
                      background: colors.primaryContainer,
                    ),
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleSmall),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.icon,
    required this.foreground,
    required this.background,
  });

  final IconData icon;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(11),
    ),
    child: SizedBox.square(
      dimension: 36,
      child: Icon(icon, size: 19, color: foreground),
    ),
  );
}

void _openTool(BuildContext context, String path) {
  final location = studyToolLocation(path);
  if (kIsWeb) {
    context.go(location);
  } else {
    context.push(location);
  }
}
