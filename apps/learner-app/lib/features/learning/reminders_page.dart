import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import 'push_device.dart';
import 'study_pages.dart';

const _days = {1: 'T2', 2: 'T3', 3: 'T4', 4: 'T5', 5: 'T6', 6: 'T7', 7: 'CN'};

class RemindersPage extends StatefulWidget {
  const RemindersPage({super.key, required this.api, required this.push});
  final PlatformClient api;
  final PushDevice push;
  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends State<RemindersPage> {
  late var content = load();
  bool busy = false;
  Future<(List<Json>, Json, List<Json>, bool)> load() => (
    widget.api.getList('$learningApi/reminders'),
    widget.api.get('$learningApi/reminders/preferences'),
    widget.api.getList('$learningApi/me/notifications'),
    widget.push.registered,
  ).wait;
  void refresh() => setState(() => content = load());
  Future<void> change(Future<void> Function() run) async {
    setState(() => busy = true);
    await learningAction(context, () async {
      await run();
      if (mounted) refresh();
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: content,
    retry: refresh,
    builder: (data) {
      final (schedules, config, inbox, registered) = data;
      return LearningContent(
        title: 'Lịch nhắc học',
        actions: [
          FilledButton.icon(
            icon: const Icon(Icons.add_alarm),
            label: const Text('Thêm lịch'),
            onPressed: busy
                ? null
                : () async {
                    if (await editReminder(context, widget.api) != null &&
                        mounted) {
                      refresh();
                    }
                  },
          ),
          OutlinedButton(
            onPressed: busy ? null : refresh,
            child: const Text('Làm mới'),
          ),
        ],
        children: [
          Card(
            child: SwitchListTile(
              title: const Text('Nhắc học theo lịch'),
              subtitle: const Text('Dùng múi giờ trong hồ sơ của bạn.'),
              value: config['enabled'] == true,
              onChanged: busy
                  ? null
                  : (enabled) => change(() async {
                      await widget.api.put(
                        '$learningApi/reminders/preferences',
                        {...config, 'enabled': enabled},
                      );
                    }),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.bedtime_outlined),
              title: const Text('Giờ yên lặng'),
              subtitle: Text(
                config['quietStart'] == null
                    ? 'Chưa đặt'
                    : '${shortTime(config['quietStart'])} – ${shortTime(config['quietEnd'])}',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: busy
                  ? null
                  : () async {
                      if (await editQuiet(context, widget.api, config) !=
                              null &&
                          mounted) {
                        refresh();
                      }
                    },
            ),
          ),
          if (schedules.isNotEmpty && config['enabled'] == false)
            const ListTile(
              title: Text(
                'Bật nhắc học theo lịch để nhận các lượt nhắc đã đặt.',
              ),
            ),
          for (final schedule in schedules)
            Card(
              child: ListTile(
                leading: const Icon(Icons.schedule),
                title: Text(
                  '${shortTime(schedule['localTime'])} · ${(schedule['weekdays'] as List).map((v) => _days[v]).join(', ')}',
                ),
                subtitle: Text(
                  [
                    schedule['timezone'],
                    if (schedule['nextRunAt'] != null)
                      '${localDateTime(schedule['nextRunAt'] as String)} (giờ thiết bị)',
                    if (schedule['enabled'] != true) 'Đã tắt',
                  ].join(' · '),
                ),
                onTap: busy
                    ? null
                    : () async {
                        if (await editReminder(context, widget.api, schedule) !=
                                null &&
                            mounted) {
                          refresh();
                        }
                      },
                trailing: IconButton(
                  tooltip: 'Xóa lịch',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: busy
                      ? null
                      : () async {
                          if (await confirmLearning(
                                context,
                                'Xóa lịch nhắc này?',
                              ) &&
                              mounted) {
                            await change(
                              () => widget.api.delete(
                                '$learningApi/reminders/${schedule['id']}',
                              ),
                            );
                          }
                        },
                ),
              ),
            ),
          if (schedules.isEmpty)
            const ListTile(title: Text('Bạn chưa đặt lịch nhắc học.')),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('Thông báo trên thiết bị'),
              subtitle: Text(
                registered
                    ? 'Đã đăng ký'
                    : widget.push.available
                    ? 'Chờ cấp quyền'
                    : 'Firebase Cloud Messaging chưa cấu hình cho thiết bị này',
              ),
              trailing: registered || widget.push.available
                  ? TextButton(
                      onPressed: busy
                          ? null
                          : () => change(
                              registered
                                  ? widget.push.disable
                                  : widget.push.enable,
                            ),
                      child: Text(registered ? 'Hủy đăng ký' : 'Bật'),
                    )
                  : null,
            ),
          ),
          TextButton(
            onPressed: () => context.go('/profile'),
            child: const Text('Đổi múi giờ hoặc mục tiêu trong hồ sơ'),
          ),
          const SizedBox(height: 12),
          Text(
            'Hộp thư nhắc học',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (inbox.isEmpty)
            const ListTile(title: Text('Chưa có thông báo đến hạn.')),
          for (final notice in inbox)
            ListTile(
              leading: const Icon(Icons.notifications_none),
              title: const Text('Đến giờ học tiếng Hàn'),
              subtitle: Text(localDateTime(notice['when'] as String)),
              onTap: () => context.go('/home'),
            ),
        ],
      );
    },
  );
}

String shortTime(Object? value) =>
    value is String && value.length >= 5 ? value.substring(0, 5) : '—';

String timeValue(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00';

TimeOfDay? readTime(Object? value) {
  if (value is! String) return null;
  final parts = value.split(':');
  return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
}

Future<Object?> editReminder(
  BuildContext context,
  PlatformClient api, [
  Json? existing,
]) {
  var time =
      readTime(existing?['localTime']) ?? const TimeOfDay(hour: 19, minute: 30);
  final days =
      (existing?['weekdays'] as List?)?.cast<int>().toSet() ??
      {1, 2, 3, 4, 5, 6, 7};
  var enabled = existing?['enabled'] as bool? ?? true;
  return showDialog<Object>(
    context: context,
    builder: (context) => LearningDialog(
      title: existing == null ? 'Thêm lịch nhắc' : 'Sửa lịch nhắc',
      fields: StatefulBuilder(
        builder: (context, redraw) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule),
              label: Text(time.format(context)),
              onPressed: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: time,
                );
                if (picked != null && context.mounted) {
                  redraw(() => time = picked);
                }
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              children: [
                for (final entry in _days.entries)
                  FilterChip(
                    label: Text(entry.value),
                    selected: days.contains(entry.key),
                    onSelected: (v) => redraw(() {
                      if (v) {
                        days.add(entry.key);
                      } else {
                        days.remove(entry.key);
                      }
                    }),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: enabled,
              title: const Text('Bật lịch này'),
              onChanged: (v) => redraw(() => enabled = v),
            ),
          ],
        ),
      ),
      save: () {
        if (days.isEmpty) throw ClientFailure('Chọn ít nhất một ngày.');
        final data = {
          'localTime': timeValue(time),
          'weekdays': days.toList()..sort(),
          'enabled': enabled,
        };
        return existing == null
            ? api.post('$learningApi/reminders', data)
            : api.patch('$learningApi/reminders/${existing['id']}', data);
      },
    ),
  );
}

Future<Object?> editQuiet(
  BuildContext context,
  PlatformClient api,
  Json settings,
) {
  var start =
      readTime(settings['quietStart']) ?? const TimeOfDay(hour: 22, minute: 0);
  var end =
      readTime(settings['quietEnd']) ?? const TimeOfDay(hour: 7, minute: 0);
  var quiet = settings['quietStart'] != null;
  return showDialog<Object>(
    context: context,
    builder: (context) => LearningDialog(
      title: 'Giờ yên lặng',
      fields: StatefulBuilder(
        builder: (context, redraw) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bật giờ yên lặng'),
              value: quiet,
              onChanged: (v) => redraw(() => quiet = v),
            ),
            if (quiet) ...[
              OutlinedButton(
                child: Text('Từ ${start.format(context)}'),
                onPressed: () async {
                  final time = await showTimePicker(
                    context: context,
                    initialTime: start,
                  );
                  if (time != null && context.mounted) {
                    redraw(() => start = time);
                  }
                },
              ),
              OutlinedButton(
                child: Text('Đến ${end.format(context)}'),
                onPressed: () async {
                  final time = await showTimePicker(
                    context: context,
                    initialTime: end,
                  );
                  if (time != null && context.mounted) redraw(() => end = time);
                },
              ),
            ],
          ],
        ),
      ),
      save: () => api.put('$learningApi/reminders/preferences', {
        'enabled': settings['enabled'],
        'quietStart': quiet ? timeValue(start) : null,
        'quietEnd': quiet ? timeValue(end) : null,
      }),
    ),
  );
}
