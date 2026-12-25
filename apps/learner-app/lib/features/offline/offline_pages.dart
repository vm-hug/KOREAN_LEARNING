import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import '../assistant/assistant_ui.dart' show assistantRequestId;
import 'offline_store.dart';

const _packsPath = '$learningApi/review/offline-packs';
const _ratings = {'AGAIN': 'Quên', 'HARD': 'Khó', 'GOOD': 'Nhớ', 'EASY': 'Dễ'};

String offlineOwner(PlatformClient api, String uid) =>
    '${api.auth.app.options.projectId}|${AppConfig.apiUrl}|$uid';

String _owner(SessionController session) {
  final uid = session.api.auth.currentUser?.uid;
  if (uid == null) throw ClientFailure('Bạn cần đăng nhập.', status: 401);
  return offlineOwner(session.api, uid);
}

class OfflineLibraryPage extends StatefulWidget {
  const OfflineLibraryPage({
    super.key,
    required this.session,
    required this.store,
    this.deck,
    this.title,
  });

  final SessionController session;
  final OfflineStore store;
  final String? deck;
  final String? title;

  @override
  State<OfflineLibraryPage> createState() => _OfflineLibraryPageState();
}

class _OfflineLibraryPageState extends State<OfflineLibraryPage> {
  late Future<(List<OfflinePack>, List<OfflineEvent>)> data = load();
  Timer? poll;
  bool busy = false;
  bool syncing = false;
  String? message;

  SessionController get session => widget.session;
  OfflineStore get store => widget.store;
  PlatformClient get api => session.api;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(sync(background: true));
    });
    poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) unawaited(sync(background: true));
    });
  }

  @override
  void dispose() {
    poll?.cancel();
    super.dispose();
  }

  Future<(List<OfflinePack>, List<OfflineEvent>)> load() async {
    final owner = _owner(session);
    await store.useOwner(owner);
    return (store.packs(owner), store.events(owner)).wait;
  }

  void reload() => setState(() => data = load());

  Future<void> download() async {
    final deck = widget.deck;
    if (deck == null) return;
    setState(() => busy = true);
    try {
      await learningAction(context, () async {
        final owner = _owner(session);
        final downloaded = await api.post(_packsPath, {'deckId': deck});
        if (!mounted || owner != _owner(session)) return;
        await store.storePack(
          owner,
          OfflinePack(downloaded, DateTime.now().toUtc()),
        );
        if (mounted) {
          setState(() => message = 'Đã lưu gói ôn trên thiết bị.');
          reload();
        }
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> sync({required bool background}) async {
    if (busy || syncing) return;
    setState(() => syncing = true);
    var changed = false;
    try {
      final owner = _owner(session);
      final batches = await (store.packs(owner), store.events(owner)).wait;
      if (!mounted || _owner(session) != owner) return;
      int uploaded = 0;
      int rejected = 0;
      for (final event in batches.$2.where(
        (item) => !item.sent && item.error == null,
      )) {
        if (!mounted || _owner(session) != owner) return;
        try {
          await api.post('$_packsPath/${event.packId}/events', event.data);
          await store.acknowledge(owner, event.id);
          uploaded++;
          changed = true;
        } on ClientFailure catch (failure) {
          if (!_rejected(failure)) rethrow;
          await store.acknowledge(owner, event.id, error: failure.message);
          rejected++;
          changed = true;
        }
      }
      final now = DateTime.now().toUtc();
      for (final pack in batches.$1) {
        if (!mounted || _owner(session) != owner) return;
        if (!pack.usable(now)) {
          await store.removePack(owner, pack.id);
          changed = true;
          continue;
        }
        try {
          await api.get('$_packsPath/${pack.id}/status');
        } on ClientFailure catch (failure) {
          if (!_rejected(failure)) rethrow;
          await store.removePack(owner, pack.id);
          changed = true;
        }
      }
      if (mounted && (!background || changed)) {
        setState(
          () =>
              message = 'Đã gửi $uploaded lượt · $rejected lượt cần kiểm tra.',
        );
      }
    } catch (failure) {
      if (mounted && !background) setState(() => message = apiMessage(failure));
    } finally {
      if (mounted) {
        setState(() => syncing = false);
        if (changed) reload();
      }
    }
  }

  static bool _rejected(ClientFailure failure) =>
      const {403, 404, 409, 422}.contains(failure.status);

  Future<void> signOut() async {
    if (!await confirmLearning(
      context,
      'Đăng xuất và xóa gói tải cùng các lượt ôn trên máy?',
    )) {
      return;
    }
    if (mounted) await learningAction(context, session.signOut);
  }

  Future<void> discard(OfflineEvent event) async {
    if (!await confirmLearning(context, 'Bỏ lượt ôn có xung đột này?')) return;
    if (!mounted) return;
    await store.discardConflict(_owner(session), event.id);
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ôn offline')),
    body: LearningContent(
      title: 'Gói ôn trên thiết bị',
      actions: [
        OutlinedButton.icon(
          onPressed: syncing || busy ? null : () => sync(background: false),
          icon: const Icon(Icons.sync),
          label: Text(syncing ? 'Đang đồng bộ…' : 'Đồng bộ ngay'),
        ),
        TextButton(
          onPressed: () {
            if (session.phase == SessionPhase.ready) {
              context.go('/home');
            } else {
              unawaited(session.retry());
            }
          },
          child: Text(
            session.phase == SessionPhase.ready
                ? 'Trang học'
                : 'Kiểm tra kết nối',
          ),
        ),
        if (session.phase == SessionPhase.offline)
          TextButton(onPressed: signOut, child: const Text('Đăng xuất')),
      ],
      children: [
        if (widget.deck != null)
          Card(
            child: ListTile(
              title: Text(widget.title ?? 'Bộ thẻ đã chọn'),
              subtitle: const Text('Tải tối đa 30 thẻ đến hạn hoặc thẻ mới.'),
              trailing: FilledButton(
                onPressed: busy || syncing ? null : download,
                child: Text(busy ? 'Đang tải…' : 'Tải gói'),
              ),
            ),
          ),
        if (message != null) Text(message!),
        LearningLoad(
          future: data,
          retry: reload,
          builder: (value) {
            final now = DateTime.now().toUtc();
            final packs = value.$1.where((pack) => pack.usable(now)).toList();
            final events = value.$2.where((event) => !event.sent).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (packs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Mở một bộ thẻ có quyền học và chọn Tải để ôn offline.',
                    ),
                  ),
                for (final pack in packs)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.download_done_outlined),
                      title: Text(pack.title),
                      subtitle: Text(
                        '${pack.cards.length} thẻ · Hết hạn ${MaterialLocalizations.of(context).formatShortDate(pack.expiresAt.toLocal())}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Gỡ gói tải khỏi máy',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: busy || syncing
                            ? null
                            : () async {
                                if (!await confirmLearning(
                                  context,
                                  'Gỡ gói này khỏi máy và giữ các lượt đang chờ đồng bộ?',
                                )) {
                                  return;
                                }
                                if (!mounted) return;
                                await store.removePack(
                                  _owner(session),
                                  pack.id,
                                );
                                if (mounted) reload();
                              },
                      ),
                      onTap: () async {
                        await context.push('/offline/study/${pack.id}');
                        if (mounted) reload();
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  'Lượt ôn chờ gửi: ${events.where((item) => item.error == null).length}',
                ),
                for (final event in events.where((item) => item.error != null))
                  ListTile(
                    leading: const Icon(Icons.error_outline),
                    title: Text(event.deckTitle),
                    subtitle: Text(event.error!),
                    trailing: TextButton(
                      onPressed: () => discard(event),
                      child: const Text('Bỏ lượt'),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class OfflineStudyPage extends StatefulWidget {
  const OfflineStudyPage({
    super.key,
    required this.session,
    required this.store,
    required this.id,
  });
  final SessionController session;
  final OfflineStore store;
  final String id;

  @override
  State<OfflineStudyPage> createState() => _OfflineStudyPageState();
}

class _OfflineStudyPageState extends State<OfflineStudyPage> {
  late Future<(OfflinePack, List<Json>)> data = load();
  bool flipped = false;
  bool recording = false;
  final cardTime = Stopwatch()..start();
  Timer? availability;

  @override
  void dispose() {
    availability?.cancel();
    super.dispose();
  }

  Future<(OfflinePack, List<Json>)> load() async {
    final owner = _owner(widget.session);
    final packs = await widget.store.packs(owner);
    final pack = packs.where((item) => item.id == widget.id).firstOrNull;
    if (pack == null || !pack.usable(DateTime.now().toUtc())) {
      throw ClientFailure('Gói ôn đã hết hạn hoặc không còn trên thiết bị.');
    }
    final known = (await widget.store.events(owner))
        .where((event) => event.packId == pack.id)
        .map((event) => event.data['cardId'])
        .toSet();
    if (mounted) {
      availability?.cancel();
      availability = Timer.periodic(const Duration(seconds: 5), (timer) async {
        bool available = false;
        try {
          final current = await widget.store.packs(owner);
          available =
              pack.usable(DateTime.now().toUtc()) &&
              current.any((item) => item.id == pack.id);
        } catch (_) {
          // A closed or unavailable store must not keep a downloaded card open.
        }
        if (!mounted || timer != availability) return;
        if (!available) {
          timer.cancel();
          setState(() => data = load());
        }
      });
    }
    return (
      pack,
      pack.cards.where((card) => !known.contains(card['cardId'])).toList(),
    );
  }

  Future<void> rate(OfflinePack pack, Json card, String rating) async {
    setState(() => recording = true);
    try {
      await learningAction(context, () async {
        final now = DateTime.now().toUtc();
        await widget.store.record(_owner(widget.session), pack, {
          'eventId': assistantRequestId(),
          'cardId': card['cardId'],
          'rating': rating,
          'baseVersion': card['version'],
          'clientCreatedAt': pack.serverTime(now).toIso8601String(),
          'durationMs': cardTime.elapsedMilliseconds.clamp(0, 300000),
        }, now);
        if (!mounted) return;
        cardTime.reset();
        setState(() {
          flipped = false;
          data = load();
        });
      });
    } finally {
      if (mounted) setState(() => recording = false);
    }
  }

  void back() => context.canPop() ? context.pop() : context.go('/offline');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Phiên ôn offline'),
      leading: BackButton(onPressed: back),
    ),
    body: LearningLoad(
      future: data,
      retry: () => setState(() => data = load()),
      builder: (value) {
        final pack = value.$1;
        final cards = value.$2;
        if (cards.isEmpty) {
          return LearningContent(
            title: pack.title,
            children: [
              const Text(
                'Đã ôn hết gói này. Các lượt chờ sẽ được gửi khi đồng bộ.',
              ),
              TextButton(onPressed: back, child: const Text('Về gói ôn')),
            ],
          );
        }
        final card = cards.first;
        return LearningContent(
          title: pack.title,
          children: [
            Text('Còn ${cards.length}/${pack.cards.length} thẻ'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    Text(
                      card['front'] as String,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    if (flipped) ...[
                      const Divider(),
                      Text(card['back'] as String),
                    ],
                    if (!flipped)
                      TextButton(
                        onPressed: () => setState(() => flipped = true),
                        child: const Text('Lật thẻ'),
                      ),
                  ],
                ),
              ),
            ),
            if (flipped)
              Wrap(
                spacing: 8,
                children: [
                  for (final rating in _ratings.entries)
                    OutlinedButton(
                      onPressed: recording
                          ? null
                          : () => rate(pack, card, rating.key),
                      child: Text(rating.value),
                    ),
                ],
              ),
          ],
        );
      },
    ),
  );
}
