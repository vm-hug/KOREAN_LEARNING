import 'dart:math';

import 'package:flutter/material.dart';
import 'package:platform_client/platform_client.dart';

import 'study_duration.dart';

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key, required this.api});

  final PlatformClient api;

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  String period = 'WEEK';
  DateTime? selectedDay;
  late Future<Json> stats = load();

  Future<Json> load() =>
      widget.api.get('$learningApi/me/stats', query: {'period': period});

  void refresh() {
    final next = load();
    setState(() {
      stats = next;
    });
  }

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
        onSelectionChanged: (selection) {
          if (period == selection.single) return;
          period = selection.single;
          selectedDay = null;
          refresh();
        },
      ),
    ],
    children: [LearningLoad(future: stats, retry: refresh, builder: overview)],
  );

  Widget overview(Json data) {
    final from = _parseDate(data['from'] as String);
    final to = _parseDate(data['to'] as String);
    final activityByDate = {
      for (final day in jsonItems(data['days']))
        _parseDate(day['date'] as String): day,
    };
    final days = [
      for (
        var date = from;
        !date.isAfter(to);
        date = date.add(const Duration(days: 1))
      )
        _DayActivity(date, activityByDate[date] ?? const {}),
    ];
    final reviewed = days.fold(0, (sum, day) => sum + day.reviewed);
    final duration = days.fold(0, (sum, day) => sum + day.duration);
    final current = days.lastWhere(
      (day) => selectedDay == null ? day.reviewed > 0 : day.date == selectedDay,
      orElse: () => days.last,
    );
    final dates = from == to ? _date(from) : '${_date(from)} – ${_date(to)}';
    final timezone = data['timezone'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Text(
          '$dates · $timezone',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        _DailyGoal(
          seconds: data['todayDurationSeconds'] as int,
          minutesGoal: data['dayMinutesGoal'] as int,
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 10.0;
            final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final columns = switch (constraints.maxWidth / textScale) {
              >= 720 => 4,
              >= 295 => 2,
              _ => 1,
            };
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            final colors = Theme.of(context).colorScheme;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (icon, label, value, tint) in [
                  (
                    Icons.layers_outlined,
                    'Lượt ôn',
                    '$reviewed',
                    colors.primary,
                  ),
                  (
                    Icons.schedule_rounded,
                    'Thời gian ôn',
                    formatStudyDuration(duration),
                    colors.secondary,
                  ),
                  (
                    Icons.bookmark_added_outlined,
                    'Thẻ đã ghi nhớ',
                    '${data['remembered']}',
                    colors.tertiary,
                  ),
                  (
                    Icons.local_fire_department_rounded,
                    'Ngày học liên tiếp',
                    '${data['streak']}',
                    seoulWarm,
                  ),
                ])
                  SizedBox(
                    width: width,
                    child: SeoulPanel(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 7,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: tint.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Icon(icon, color: tint, size: 19),
                            ),
                          ),
                          Text(
                            value,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            label,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        _ReviewActivity(
          days: days,
          current: current,
          reviewed: reviewed,
          onSelect: (day) => setState(() => selectedDay = day),
        ),
      ],
    );
  }
}

class _DailyGoal extends StatelessWidget {
  const _DailyGoal({required this.seconds, required this.minutesGoal});

  final int seconds;
  final int minutesGoal;

  @override
  Widget build(BuildContext context) {
    final target = max(minutesGoal * 60, 1);
    final ratio = (seconds / target).clamp(0.0, 1.0);
    final percent = (ratio * 100).floor();
    final theme = Theme.of(context);
    return SeoulPanel(
      radius: 24,
      bordered: false,
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF172A83), Color(0xFF344FD4)],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  'Mục tiêu ôn hôm nay',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
                Text(
                  '${formatStudyDuration(seconds)} / $minutesGoal phút',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
                Text(
                  seconds >= target
                      ? 'Đã đạt mục tiêu'
                      : 'Còn ${formatStudyDuration(target - seconds)} để đạt mục tiêu',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFFDDE5FF),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox.square(
            dimension: 76,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: ratio,
                  strokeWidth: 7,
                  strokeCap: StrokeCap.round,
                  color: const Color(0xFFA9D8FF),
                  backgroundColor: Colors.white24,
                  semanticsLabel: 'Tiến độ mục tiêu hôm nay',
                  semanticsValue: '$percent%',
                ),
                Center(
                  child: ExcludeSemantics(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          '$percent%',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewActivity extends StatelessWidget {
  const _ReviewActivity({
    required this.days,
    required this.current,
    required this.reviewed,
    required this.onSelect,
  });

  final List<_DayActivity> days;
  final _DayActivity current;
  final int reviewed;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final peak = days.fold(1, (highest, day) => max(highest, day.reviewed));
    return SeoulPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text('Hoạt động ôn tập', style: theme.textTheme.titleLarge),
          if (reviewed == 0)
            Text(
              'Chưa có lượt ôn trong khoảng này.',
              style: TextStyle(color: colors.onSurfaceVariant),
            )
          else ...[
            if (days.length > 1)
              LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: SizedBox(
                    width: max(constraints.maxWidth, days.length * 44.0),
                    child: Row(
                      children: [
                        for (final day in days)
                          Expanded(
                            child: _ReviewBar(
                              day: day,
                              fraction: day.reviewed / peak,
                              selected: current.date == day.date,
                              onTap: () => onSelect(day.date),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(
                      '${_date(current.date)} · ${current.reviewed} lượt ôn',
                      style: theme.textTheme.titleSmall,
                    ),
                    Wrap(
                      spacing: 12,
                      runSpacing: 5,
                      children: [
                        Text('${current.remembered} nhớ'),
                        Text('${current.missed} quên'),
                        Text('${current.sessions} phiên'),
                        Text(formatStudyDuration(current.duration)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReviewBar extends StatelessWidget {
  const _ReviewBar({
    required this.day,
    required this.fraction,
    required this.selected,
    required this.onTap,
  });

  final _DayActivity day;
  final double fraction;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = selected ? colors.primary : colors.secondary;
    return Semantics(
      label: 'Ngày ${_date(day.date)}, ${day.reviewed} lượt ôn',
      selected: selected,
      button: true,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? colors.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Column(
              spacing: 6,
              children: [
                SizedBox(
                  height: 82,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: 17,
                      height: day.reviewed == 0 ? 3 : max(5.0, 80 * fraction),
                      decoration: BoxDecoration(
                        color: day.reviewed == 0
                            ? colors.outlineVariant
                            : accent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
                Text('${day.date.day}', style: theme.textTheme.labelSmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DayActivity {
  const _DayActivity(this.date, this.activity);

  final DateTime date;
  final Json activity;

  int get reviewed => (activity['reviewed'] as int?) ?? 0;
  int get remembered => (activity['remembered'] as int?) ?? 0;
  int get missed => (activity['missed'] as int?) ?? 0;
  int get sessions => (activity['sessions'] as int?) ?? 0;
  int get duration => (activity['durationSeconds'] as int?) ?? 0;
}

DateTime _parseDate(String value) => DateTime.parse('${value}T00:00:00Z');
String _date(DateTime value) => '${value.day}/${value.month}/${value.year}';
