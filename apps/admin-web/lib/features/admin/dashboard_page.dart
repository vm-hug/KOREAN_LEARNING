import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

const _goalGreen = Color(0xFF047857);
const _goalFill = Color(0xFF10B981);
const _goalSoft = Color(0xFFECFDF5);

class Dashboard extends StatefulWidget {
  const Dashboard({required this.session, super.key});

  final SessionController session;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  static const _periods = {1: 'Hôm nay', 7: '7 ngày', 30: '30 ngày'};
  static const _management = [
    ('Tài khoản', '/admin/users', '/users', Icons.people_outline),
    ('Bộ thẻ', '/admin/decks', '/decks', Icons.style_outlined),
    ('Đơn hàng', '/admin/orders', '/commerce', Icons.receipt_long_outlined),
  ];

  int _days = 7;
  int _page = 0;
  late Future<Json> _report = _loadReport();
  late final Future<List<int?>> _totals = _loadTotals();

  Future<Json> _loadReport() => widget.session.api.get(
    '$learningApi/admin/dashboard',
    query: {'days': _days, 'page': _page},
  );

  Future<List<int?>> _loadTotals() => Future.wait([
    for (final (_, endpoint, _, _) in _management)
      widget.session.api
          .get('$learningApi$endpoint', query: {'size': 1})
          .then<int?>((data) => data['total'] as int?)
          .catchError((Object _) => null),
  ]);

  void _loadPage(int page) => setState(() {
    _page = page;
    _report = _loadReport();
  });

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.session.profile?['role'] == 'ADMIN';
    final theme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            SeoulPanel(
              padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 23),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF16265B), Color(0xFF2D4FE8)],
              ),
              bordered: false,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 16,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAdmin ? 'Tổng quan học tập' : 'Tổng quan nội dung',
                        style: theme.headlineMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        isAdmin
                            ? 'Hoạt động và tiến độ mục tiêu của học viên'
                            : 'Quản lý học liệu tiếng Hàn',
                        style: theme.bodyMedium?.copyWith(
                          color: const Color(0xFFE0E7FF),
                        ),
                      ),
                    ],
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0x26FFFFFF),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isAdmin
                                ? Icons.bar_chart_rounded
                                : Icons.edit_note_rounded,
                            color: Colors.white,
                            size: 19,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            isAdmin ? 'Quản trị' : 'Biên soạn',
                            style: theme.labelLarge?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (isAdmin) ...[
              FutureBuilder<Json>(
                key: ValueKey(_days),
                future: _report,
                builder: (context, snapshot) {
                  final waiting =
                      snapshot.connectionState != ConnectionState.done;
                  final report = snapshot.data;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 7,
                        children: [
                          Wrap(
                            spacing: 7,
                            runSpacing: 4,
                            children: [
                              for (final period in _periods.entries)
                                ChoiceChip(
                                  label: Text(period.value),
                                  selected: _days == period.key,
                                  onSelected: (selected) {
                                    if (!selected) return;
                                    setState(() {
                                      _days = period.key;
                                      _page = 0;
                                      _report = _loadReport();
                                    });
                                  },
                                ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (report != null)
                                Text(
                                  _reportDate(report),
                                  style: theme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              IconButton(
                                tooltip: 'Làm mới báo cáo',
                                onPressed: waiting
                                    ? null
                                    : () => _loadPage(_page),
                                icon: const Icon(Icons.refresh),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (waiting) const LinearProgressIndicator(),
                      if (snapshot.hasError)
                        SeoulPanel(
                          child: Column(
                            children: [
                              Icon(
                                Icons.cloud_off_outlined,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              const Text('Chưa tải được dữ liệu học tập.'),
                              TextButton(
                                onPressed: () => _loadPage(_page),
                                child: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        )
                      else if (report != null)
                        _Report(
                          report: report,
                          onPage: waiting ? null : _loadPage,
                        )
                      else if (waiting)
                        const SeoulPanel(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 30),
                            child: Center(
                              child: Text('Đang tải báo cáo học tập…'),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              FutureBuilder<List<int?>>(
                future: _totals,
                builder: (context, snapshot) =>
                    _ManagementLinks(links: _management, totals: snapshot.data),
              ),
            ] else
              SeoulPanel(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (label, path) in const [
                      ('Từ vựng', '/words'),
                      ('Bộ thẻ', '/decks'),
                      ('Kỹ năng', '/skills'),
                      ('Truyện và TOPIK', '/practice-content'),
                    ])
                      OutlinedButton(
                        onPressed: () => context.go(path),
                        child: Text(label),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            const Align(
              alignment: Alignment.centerLeft,
              child: ConnectionIndicator(),
            ),
          ],
        ),
      ),
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.report, required this.onPage});

  final Json report;
  final ValueChanged<int>? onPage;

  @override
  Widget build(BuildContext context) {
    final overview = report['overview'] as Json;
    final days = (report['days'] as List).cast<Json>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Metrics(overview: overview),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final chart = _ActivityChart(
              key: ValueKey(report['from']),
              days: days,
            );
            final goals = _GoalSummary(overview: overview);
            if (constraints.maxWidth >= 920) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: chart),
                  const SizedBox(width: 16),
                  SizedBox(width: 270, child: goals),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [chart, const SizedBox(height: 16), goals],
            );
          },
        ),
        const SizedBox(height: 16),
        _Leaderboard(
          ranking: report['ranking'] as Json,
          days: days.length,
          onPage: onPage,
        ),
      ],
    );
  }
}

class _Metrics extends StatelessWidget {
  const _Metrics({required this.overview});

  final Json overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final metrics = [
      (
        'Học viên có hoạt động',
        '${overview['activeLearners']}',
        'Có lượt ôn hoặc nộp bài',
        Icons.people_outline,
        teal,
        seoulPrimarySoft,
      ),
      (
        'Thời lượng ôn thẻ',
        _duration(overview['studySeconds'] as int),
        '${overview['reviews']} lượt ôn flashcard',
        Icons.schedule_rounded,
        seoulAccent,
        const Color(0xFFF5F3FF),
      ),
      (
        'Học viên đạt mục tiêu',
        '${overview['learnersMeetingGoal']}',
        'Đạt ít nhất một ngày',
        Icons.flag_outlined,
        _goalGreen,
        _goalSoft,
      ),
      (
        'Lượt nộp bài',
        '${overview['submissions']}',
        'Kỹ năng, kiểm tra tuần và TOPIK',
        Icons.assignment_turned_in_outlined,
        const Color(0xFF92400E),
        seoulPremiumSoft,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 850
            ? 4
            : constraints.maxWidth >= 460
            ? 2
            : 1;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final (label, value, description, icon, color, tint)
                in metrics)
              SizedBox(
                width: (constraints.maxWidth - 12 * (columns - 1)) / columns,
                child: SeoulPanel(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: tint,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(icon, color: color, size: 20),
                      ),
                      const SizedBox(height: 12),
                      Text(label, style: theme.labelLarge),
                      const SizedBox(height: 4),
                      Text(value, style: theme.headlineSmall),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: theme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ActivityChart extends StatefulWidget {
  const _ActivityChart({required this.days, super.key});

  final List<Json> days;

  @override
  State<_ActivityChart> createState() => _ActivityChartState();
}

class _ActivityChartState extends State<_ActivityChart> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    final selected = _selected ?? days.length - 1;
    final theme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final maxCount = days
        .map((day) => day['activeLearners'] as int)
        .reduce(math.max);
    final step = math.max(1, (maxCount / 4).ceil());
    final day = days[selected];
    return SeoulPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Hoạt động theo ngày', style: theme.titleLarge),
          const SizedBox(height: 5),
          Text(
            'Số học viên mỗi ngày',
            style: theme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 13),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _ChartLegend('Có hoạt động', colors.primary),
              const _ChartLegend('Đạt mục tiêu', _goalFill),
            ],
          ),
          const SizedBox(height: 17),
          LayoutBuilder(
            builder: (context, constraints) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 163,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var tick = 4; tick >= 0; tick--)
                        Text(
                          '${step * tick}',
                          style: theme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: math.max(
                        constraints.maxWidth - 55,
                        days.length * 27.0,
                      ),
                      child: Column(
                        children: [
                          Stack(
                            children: [
                              Positioned.fill(
                                top: 7,
                                bottom: 7,
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    for (var tick = 4; tick >= 0; tick--)
                                      Divider(
                                        height: 1,
                                        color: tick == 0
                                            ? colors.outline
                                            : colors.outlineVariant,
                                      ),
                                  ],
                                ),
                              ),
                              Row(
                                children: [
                                  for (final (index, value) in days.indexed)
                                    Expanded(
                                      child: _DayColumn(
                                        day: value,
                                        maxValue: step * 4,
                                        selected: index == selected,
                                        onSelect: () =>
                                            setState(() => _selected = index),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              for (final (index, value) in days.indexed)
                                Expanded(
                                  child: Center(
                                    child: Text(
                                      days.length <= 7 ||
                                              index % 5 == 0 ||
                                              index == days.length - 1
                                          ? _shortDate(value['date'] as String)
                                          : '',
                                      maxLines: 1,
                                      overflow: TextOverflow.clip,
                                      style: theme.labelSmall?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 13),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surfaceContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Wrap(
              spacing: 14,
              runSpacing: 5,
              children: [
                Text(
                  _shortDate(day['date'] as String),
                  style: theme.labelLarge,
                ),
                Text('${day['activeLearners']} học viên hoạt động'),
                Text('${day['learnersMeetingGoal']} đạt mục tiêu'),
                Text('${_duration(day['studySeconds'] as int)} ôn thẻ'),
                Text('${day['submissions']} lượt nộp bài'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartLegend extends StatelessWidget {
  const _ChartLegend(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 9, color: color),
      const SizedBox(width: 6),
      Text(label),
    ],
  );
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.maxValue,
    required this.selected,
    required this.onSelect,
  });

  final Json day;
  final int maxValue;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final active = day['activeLearners'] as int;
    final goals = day['learnersMeetingGoal'] as int;
    final label =
        '${_shortDate(day['date'] as String)} · $active hoạt động · $goals đạt mục tiêu';
    return Semantics(
      container: true,
      label: label,
      selected: selected,
      button: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Material(
          color: selected
              ? Theme.of(context).colorScheme.primary.withValues(alpha: .12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          child: InkWell(
            onTap: onSelect,
            borderRadius: BorderRadius.circular(7),
            child: SizedBox(
              height: 163,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 7, 2, 7),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final barWidth = math.min(
                      13.0,
                      (constraints.maxWidth - 3) / 2,
                    );
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final (value, color) in [
                          (active, Theme.of(context).colorScheme.primary),
                          (goals, _goalFill),
                        ]) ...[
                          if (color == _goalFill) const SizedBox(width: 3),
                          Container(
                            width: barWidth,
                            height: constraints.maxHeight * value / maxValue,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GoalSummary extends StatelessWidget {
  const _GoalSummary({required this.overview});

  final Json overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final active = overview['activeLearnerDays'] as int;
    final goals = overview['goalLearnerDays'] as int;
    final rate = active == 0 ? 0.0 : goals / active;
    final dark = colors.brightness == Brightness.dark;
    final goalColor = dark ? const Color(0xFF86EFAC) : _goalGreen;
    return SeoulPanel(
      color: dark ? const Color(0xFF153C34) : _goalSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.track_changes_rounded, color: goalColor, size: 27),
          const SizedBox(height: 10),
          Text('Tỉ lệ ngày đạt mục tiêu', style: theme.titleMedium),
          const SizedBox(height: 7),
          Text(
            active == 0 ? '—' : '${(rate * 100).round()}%',
            style: theme.headlineMedium?.copyWith(color: goalColor),
          ),
          const SizedBox(height: 9),
          Semantics(
            container: true,
            child: LinearProgressIndicator(
              value: rate,
              color: goalColor,
              backgroundColor: dark
                  ? const Color(0xFF2A5746)
                  : const Color(0xFFD1FAE5),
              borderRadius: BorderRadius.circular(6),
              minHeight: 8,
              semanticsLabel: 'Tỉ lệ ngày đạt mục tiêu',
            ),
          ),
          const SizedBox(height: 10),
          Text(
            active == 0
                ? 'Chưa có ngày học nào trong kỳ.'
                : '$goals / $active ngày học đạt mục tiêu.',
            style: theme.bodyMedium?.copyWith(color: goalColor),
          ),
          const SizedBox(height: 13),
          Text(
            'Mỗi ngày dùng mục tiêu phút hiện tại của từng học viên và thời lượng ôn flashcard được ghi nhận. Báo cáo tính theo giờ Việt Nam.',
            style: theme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _Leaderboard extends StatelessWidget {
  const _Leaderboard({
    required this.ranking,
    required this.days,
    required this.onPage,
  });

  final Json ranking;
  final int days;
  final ValueChanged<int>? onPage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final rows = (ranking['items'] as List).cast<Json>();
    final page = ranking['page'] as int;
    final size = ranking['size'] as int;
    final total = ranking['total'] as int;
    return SeoulPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Xếp hạng học viên', style: theme.titleLarge),
          const SizedBox(height: 5),
          Text(
            'Ưu tiên số ngày đạt mục tiêu, sau đó đến số ngày có học và thời lượng ôn.',
            style: theme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 13),
          if (total == 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('Chưa có học viên hoạt động trong kỳ này.'),
              ),
            )
          else ...[
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('Trang này hiện không có kết quả.'),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      horizontalMargin: 12,
                      columnSpacing: 20,
                      dataRowMinHeight: 60,
                      dataRowMaxHeight: 70,
                      columns: const [
                        DataColumn(label: Text('Hạng')),
                        DataColumn(label: Text('Học viên')),
                        DataColumn(label: Text('Ngày đạt mục tiêu')),
                        DataColumn(label: Text('Thời lượng ôn')),
                        DataColumn(label: Text('Ngày có học'), numeric: true),
                        DataColumn(label: Text('Lượt ôn'), numeric: true),
                        DataColumn(label: Text('Nộp bài'), numeric: true),
                      ],
                      rows: [
                        for (final (index, learner) in rows.indexed)
                          _row(context, page * size + index + 1, learner),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: Text(
                    rows.isEmpty
                        ? '$total học viên'
                        : '${page * size + 1}–${page * size + rows.length} / $total học viên',
                    style: theme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Trang trước',
                  onPressed: onPage == null || page == 0
                      ? null
                      : () => onPage!(page - 1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                IconButton(
                  tooltip: 'Trang sau',
                  onPressed: onPage == null || (page + 1) * size >= total
                      ? null
                      : () => onPage!(page + 1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  DataRow _row(BuildContext context, int position, Json learner) {
    final theme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final email = learner['email'] as String?;
    final name = learner['displayName'] as String? ?? email ?? 'Học viên';
    final goalDays = learner['goalDays'] as int;
    final dailyMinutesGoal = learner['dailyMinutesGoal'] as int;
    return DataRow(
      cells: [
        DataCell(
          SeoulPill('$position', status: position == 1 ? 'PREMIUM' : null),
        ),
        DataCell(
          Tooltip(
            message: email == null || email == name ? name : '$name\n$email',
            excludeFromSemantics: true,
            child: SizedBox(
              width: 208,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.labelLarge,
                  ),
                  if (email != null && email != name)
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        DataCell(
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$goalDays/$days ngày · $dailyMinutesGoal phút/ngày'),
              const SizedBox(height: 5),
              SizedBox(
                width: 100,
                child: ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: goalDays / days,
                    color: _goalFill,
                    backgroundColor: colors.surfaceContainer,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ],
          ),
        ),
        DataCell(Text(_duration(learner['studySeconds'] as int))),
        DataCell(
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${learner['activeDays']}'),
              if (learner['lastActiveOn'] case final String date)
                Text(
                  'Gần nhất ${_shortDate(date)}',
                  style: theme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        DataCell(Text('${learner['reviews']}')),
        DataCell(Text('${learner['submissions']}')),
      ],
    );
  }
}

class _ManagementLinks extends StatelessWidget {
  const _ManagementLinks({required this.links, required this.totals});

  final List<(String, String, String, IconData)> links;
  final List<int?>? totals;

  @override
  Widget build(BuildContext context) => SeoulPanel(
    child: Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        for (final (index, link) in links.indexed)
          OutlinedButton.icon(
            onPressed: () => context.go(link.$3),
            icon: Icon(link.$4, size: 18),
            label: Text('${link.$1} · ${totals?[index] ?? '—'}'),
          ),
      ],
    ),
  );
}

String _reportDate(Json report) {
  final from = _shortDate(report['from'] as String);
  final to = _shortDate(report['to'] as String);
  final range = from == to ? to : '$from–$to';
  return '$range · Giờ Việt Nam';
}

String _shortDate(String value) {
  final date = DateTime.parse(value);
  return '${date.day}/${date.month}';
}

String _duration(int seconds) {
  final minutes = seconds ~/ 60;
  if (minutes == 0) return '$seconds giây';
  final hours = minutes ~/ 60;
  return hours == 0 ? '$minutes phút' : '$hours giờ ${minutes % 60} phút';
}
