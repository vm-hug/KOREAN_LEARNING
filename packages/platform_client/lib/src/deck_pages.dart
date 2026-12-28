import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api_client.dart';
import 'app_theme.dart';
import 'shared/widgets/seoul_widgets.dart';
import 'learning_ui.dart';
import 'money.dart';

class DeckLibraryPage extends StatefulWidget {
  const DeckLibraryPage({
    super.key,
    required this.api,
    required this.openDeck,
    this.staffRole,
  });
  final PlatformClient api;
  final Future<void> Function(String) openDeck;
  final String? staffRole;
  @override
  State<DeckLibraryPage> createState() => _DeckLibraryPageState();
}

class _DeckLibraryPageState extends State<DeckLibraryPage> {
  final query = TextEditingController();
  late Future<Json> results;
  late Future<List<Json>> categories;
  int page = 0;
  bool catalog = false;
  String? category;
  String search = '';
  bool get staff => widget.staffRole != null;

  @override
  void initState() {
    super.initState();
    categories = widget.api.getList('$learningApi/categories');
    results = load();
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<Json> load() => widget.api.get(
    '$learningApi/${staff
        ? 'admin/'
        : catalog
        ? 'catalog/'
        : ''}decks',
    query: {
      'q': search,
      'page': page,
      if (category != null) 'category': category,
    },
  );

  void refresh([int nextPage = 0]) => setState(() {
    page = nextPage;
    results = load();
  });

  Future<void> openDeck(String id) async {
    await widget.openDeck(id);
    if (mounted) refresh(page);
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: categories,
    retry: () => setState(
      () => categories = widget.api.getList('$learningApi/categories'),
    ),
    builder: (options) => LearningContent(
      title: staff ? 'Quản lý bộ thẻ' : 'Bộ thẻ',
      actions: [
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Tạo bộ thẻ'),
          onPressed: () async {
            final deck = await editLearningDeck(
              context,
              widget.api,
              options,
              staff: staff,
            );
            if (deck != null && mounted) {
              await openDeck(deck['id'] as String);
            }
          },
        ),
      ],
      children: [
        if (!staff) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Thư viện')),
                ButtonSegment(value: true, label: Text('Catalog')),
              ],
              selected: {catalog},
              onSelectionChanged: (v) {
                catalog = v.single;
                refresh();
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: query,
          textInputAction: TextInputAction.search,
          onSubmitted: (value) {
            search = value.trim();
            refresh();
          },
          decoration: InputDecoration(
            labelText: 'Tìm bộ thẻ',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              tooltip: 'Tìm',
              onPressed: () {
                search = query.text.trim();
                refresh();
              },
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (!staff)
          LearningChoice(
            label: 'Chủ đề',
            options: categoryOptions(options),
            value: category,
            empty: 'Tất cả',
            change: (v) {
              category = v;
              refresh();
            },
          ),
        const SizedBox(height: 12),
        LearningLoad(
          future: results,
          retry: () => refresh(page),
          builder: (data) {
            final decks = jsonItems(data['items']);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (decks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      catalog || search.isNotEmpty || category != null
                          ? 'Không tìm thấy bộ thẻ.'
                          : 'Chưa có bộ thẻ. Bạn có thể tạo bộ mới hoặc lưu từ Catalog.',
                    ),
                  ),
                for (final deck in decks)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        deck['favorite'] == true
                            ? Icons.star
                            : Icons.style_outlined,
                      ),
                      title: Text(deck['title'] as String),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (staff || deck['accessType'] == 'PAID' || catalog)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: SeoulPill(
                                staff
                                    ? publicationLabels[deck['status']] ?? ''
                                    : deck['accessType'] == 'PAID'
                                    ? (deck['purchased'] == true
                                          ? 'Đã mua'
                                          : 'Premium')
                                    : 'Miễn phí',
                                status: staff
                                    ? deck['status'] as String?
                                    : deck['accessType'] == 'PAID'
                                    ? 'PREMIUM'
                                    : 'FREE',
                              ),
                            ),
                          Text(
                            [
                              '${deck['cardCount']} thẻ',
                              learningLevels[deck['level']],
                              if (deck['offer'] case final Json offer
                                  when !staff && deck['purchased'] != true)
                                moneyMinor(
                                  offer['priceMinor'] as int,
                                  offer['currency'] as String,
                                ),
                              if (!staff && deck['saved'] == true) 'Đã lưu',
                            ].whereType<String>().join(' · '),
                          ),
                        ],
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openDeck(deck['id'] as String),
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
        ),
      ],
    ),
  );
}

class DeckDetailPage extends StatefulWidget {
  const DeckDetailPage({
    super.key,
    required this.api,
    required this.id,
    required this.goBack,
    this.showBackAction = true,
    this.staffRole,
    this.startStudy,
    this.openCopy,
    this.openPurchase,
    this.openOffline,
    this.exportPdf,
  });
  final PlatformClient api;
  final String id;
  final VoidCallback goBack;
  final bool showBackAction;
  final String? staffRole;
  final void Function(String order, String? direction)? startStudy;
  final ValueChanged<String>? openCopy;
  final Future<void> Function(String)? openPurchase;
  final ValueChanged<String>? openOffline;
  final Future<void> Function(BuildContext)? exportPdf;
  @override
  State<DeckDetailPage> createState() => _DeckDetailPageState();
}

class _DeckDetailPageState extends State<DeckDetailPage> {
  late Future<(Json, List<Json>, List<Json>)> content;
  bool busy = false;
  bool get staff => widget.staffRole != null;
  String get path => '$learningApi/${staff ? 'admin/' : ''}decks/${widget.id}';

  @override
  void initState() {
    super.initState();
    content = load();
  }

  Future<(Json, List<Json>, List<Json>)> load() => (
    widget.api.get(path),
    widget.api.getList('$path/cards'),
    widget.api.getList('$learningApi/categories'),
  ).wait;

  void refresh() {
    final next = load();
    setState(() {
      content = next;
    });
  }

  Future<void> mutate(Future<void> Function() action) async {
    setState(() => busy = true);
    await learningAction(context, () async {
      await action();
      if (mounted) refresh();
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> studyOptions() async {
    var order = 'ORDERED';
    String? direction;
    final selected = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, redraw) => AlertDialog(
          title: const Text('Cách học'),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LearningChoice(
                  label: 'Thứ tự',
                  options: const {
                    'ORDERED': 'Theo thứ tự',
                    'SHUFFLED': 'Ngẫu nhiên',
                  },
                  value: order,
                  change: (v) => redraw(() => order = v!),
                ),
                const SizedBox(height: 8),
                LearningChoice(
                  label: 'Chiều học',
                  options: cardDirections,
                  value: direction,
                  empty: 'Cả hai chiều',
                  change: (v) => redraw(() => direction = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Bắt đầu'),
            ),
          ],
        ),
      ),
    );
    if (selected == true && mounted) widget.startStudy?.call(order, direction);
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: content,
    retry: refresh,
    builder: (data) {
      final (deck, cards, categories) = data;
      final role = widget.staffRole;
      final isEditable = deck['editable'] == true;
      final favoritePath = '$learningApi/me/decks/${widget.id}';
      return LearningContent(
        title: deck['title'] as String,
        actions: [
          if (widget.showBackAction)
            TextButton.icon(
              onPressed: widget.goBack,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Bộ thẻ'),
            ),
          if (widget.openCopy != null && deck['canCopy'] == true)
            OutlinedButton.icon(
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Sao chép bộ'),
              onPressed: busy
                  ? null
                  : () => mutate(() async {
                      final result = await widget.api.post('$path/copy');
                      if (mounted) widget.openCopy!(result['id'] as String);
                    }),
            ),
          if (staff && deck['status'] == 'PUBLISHED')
            OutlinedButton.icon(
              icon: const Icon(Icons.link),
              label: const Text('Sao chép liên kết học viên'),
              onPressed: () => learningAction(context, () async {
                const origin = String.fromEnvironment(
                  'LEARNER_WEB_ORIGIN',
                  defaultValue: 'http://localhost:5173',
                );
                final learner = Uri.parse(
                  origin,
                ).replace(fragment: '/decks/${widget.id}');
                await Clipboard.setData(
                  ClipboardData(text: learner.toString()),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Đã sao chép liên kết.')),
                  );
                }
              }),
            ),
          if (!staff &&
              deck['canStudy'] != true &&
              widget.openPurchase != null &&
              deck['offer'] != null)
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => mutate(() => widget.openPurchase!(widget.id)),
              icon: const Icon(Icons.lock_open_outlined),
              label: Text(
                'Mua bộ thẻ · ${moneyMinor((deck['offer'] as Json)['priceMinor'] as int, (deck['offer'] as Json)['currency'] as String)}',
              ),
            ),
          if (widget.startStudy != null &&
              deck['canStudy'] == true &&
              cards.isNotEmpty)
            FilledButton.icon(
              onPressed: studyOptions,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Học bộ này'),
            ),
          if (widget.openOffline != null &&
              deck['canStudy'] == true &&
              (deck['owner'] == true ||
                  deck['allowCopy'] == true ||
                  deck['purchased'] == true))
            OutlinedButton.icon(
              onPressed: () => widget.openOffline!(deck['title'] as String),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Tải để ôn offline'),
            ),
          if (widget.exportPdf != null &&
              deck['canStudy'] == true &&
              (deck['owner'] == true || deck['canCopy'] == true) &&
              cards.isNotEmpty)
            Builder(
              builder: (button) => OutlinedButton.icon(
                onPressed: () => widget.exportPdf!(button),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Xuất PDF từ vựng'),
              ),
            ),
          if (isEditable) ...[
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (await editLearningDeck(
                                context,
                                widget.api,
                                categories,
                                staff: staff,
                                existing: deck,
                              ) !=
                              null &&
                          mounted) {
                        refresh();
                      }
                    },
              child: const Text('Sửa bộ'),
            ),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.add),
              label: const Text('Thêm thẻ'),
              onPressed: busy
                  ? null
                  : () async {
                      if (await addDeckCard(
                                context,
                                widget.api,
                                path,
                                staff: staff,
                              ) !=
                              null &&
                          mounted) {
                        refresh();
                      }
                    },
            ),
          ],
          if (!staff && deck['owner'] != true)
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => mutate(() async {
                      if (deck['saved'] == true) {
                        await widget.api.delete(favoritePath);
                      } else {
                        await widget.api.postAction(favoritePath);
                      }
                    }),
              child: Text(
                deck['saved'] == true ? 'Bỏ lưu bộ' : 'Lưu vào thư viện',
              ),
            ),
          if (!staff)
            IconButton(
              tooltip: deck['favorite'] == true
                  ? 'Bỏ yêu thích'
                  : 'Yêu thích bộ thẻ',
              icon: Icon(
                deck['favorite'] == true ? Icons.star : Icons.star_outline,
              ),
              onPressed: busy
                  ? null
                  : () => mutate(
                      () => widget.api.postAction(favoritePath, {
                        'favorite': deck['favorite'] != true,
                      }),
                    ),
            ),
          if (!staff && isEditable)
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (!await confirmLearning(
                            context,
                            'Lưu trữ bộ thẻ này?',
                          ) ||
                          !mounted) {
                        return;
                      }
                      await mutate(() async {
                        await widget.api.delete(path);
                        if (mounted) widget.goBack();
                      });
                    },
              child: const Text('Lưu trữ'),
            ),
          if (role != null)
            for (final stage in publicationActions(role, deck))
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => mutate(() async {
                        await widget.api.patch('$path/publication', {
                          'status': stage,
                        });
                      }),
                child: Text(publicationActionLabel(stage)),
              ),
        ],
        children: [
          if (deck['coverMediaId'] != null)
            _DeckCover(
              api: widget.api,
              path: '$path/cover',
              key: ValueKey(deck['coverMediaId']),
            ),
          if ((deck['description'] as String? ?? '').isNotEmpty)
            Text(deck['description'] as String),
          const SizedBox(height: 6),
          Text(
            [
              learningLevels[deck['level']],
              categoryOptions(categories)[deck['categoryId']],
              if (staff) publicationLabels[deck['status']],
              if (staff && deck['visibility'] == 'PUBLIC')
                'Chia sẻ qua liên kết',
              if (deck['accessType'] == 'PAID')
                deck['purchased'] == true ? 'Đã mua' : 'Trả phí',
            ].whereType<String>().join(' · '),
          ),
          const SizedBox(height: 12),
          if (!staff && deck['canStudy'] != true)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SeoulPanel(
                color: seoulPremiumSoft,
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.lock_outline, color: seoulPremium),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Xem thử ${cards.length} / ${deck['cardCount']} thẻ. Mua bộ để mở toàn bộ thẻ và các bài luyện.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (cards.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                deck['canStudy'] == true || staff
                    ? 'Bộ này chưa có thẻ.'
                    : 'Bộ này chưa có thẻ xem thử.',
              ),
            ),
          for (final (index, card) in cards.indexed)
            Card(
              child: ExpansionTile(
                leading: Icon(
                  card['preview'] == true
                      ? Icons.visibility_outlined
                      : Icons.style_outlined,
                ),
                title: Text(card['front'] as String),
                subtitle: Text(cardDirections[card['direction']] ?? ''),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(card['back'] as String),
                  if ((card['exampleKo'] as String? ?? '').isNotEmpty)
                    Text(card['exampleKo'] as String),
                  if ((card['exampleVi'] as String? ?? '').isNotEmpty)
                    Text(card['exampleVi'] as String),
                  if (isEditable)
                    Wrap(
                      children: [
                        IconButton(
                          tooltip: 'Đưa lên',
                          onPressed: busy || index == 0
                              ? null
                              : () => moveCard(card, {'position': index - 1}),
                          icon: const Icon(Icons.arrow_upward),
                        ),
                        IconButton(
                          tooltip: 'Đưa xuống',
                          onPressed: busy || index == cards.length - 1
                              ? null
                              : () => moveCard(card, {'position': index + 1}),
                          icon: const Icon(Icons.arrow_downward),
                        ),
                        if (staff)
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => moveCard(card, {
                                    'preview': card['preview'] != true,
                                  }),
                            child: Text(
                              card['preview'] == true
                                  ? 'Ẩn xem thử'
                                  : 'Cho xem thử',
                            ),
                          ),
                        IconButton(
                          tooltip: 'Gỡ khỏi bộ',
                          onPressed: busy
                              ? null
                              : () async {
                                  if (await confirmLearning(
                                        context,
                                        'Gỡ thẻ khỏi bộ này?',
                                      ) &&
                                      mounted) {
                                    await mutate(
                                      () => widget.api.delete(
                                        '$path/cards/${card['id']}',
                                      ),
                                    );
                                  }
                                },
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );

  Future<void> moveCard(Json card, Json update) => mutate(() async {
    await widget.api.patchList('$path/cards/${card['id']}', update);
  });
}

class _DeckCover extends StatefulWidget {
  const _DeckCover({super.key, required this.api, required this.path});
  final PlatformClient api;
  final String path;
  @override
  State<_DeckCover> createState() => _DeckCoverState();
}

class _DeckCoverState extends State<_DeckCover> {
  late final cover = widget.api.imageAt(widget.path);
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: cover,
    builder: (context, data) => data.hasData
        ? ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              data.data!,
              height: 168,
              fit: BoxFit.cover,
              semanticLabel: 'Ảnh bìa bộ thẻ',
            ),
          )
        : const SizedBox.shrink(),
  );
}

Future<Json?> addDeckCard(
  BuildContext context,
  PlatformClient api,
  String deck, {
  required bool staff,
}) async {
  final search = TextEditingController();
  final front = TextEditingController();
  final back = TextEditingController();
  final exampleKo = TextEditingController();
  final exampleVi = TextEditingController();
  final words = '$learningApi/${staff ? 'admin/' : ''}words';
  String direction = 'KO_VI';
  bool custom = false;
  bool preview = false;
  List<Json> found = [];
  Json? detail;
  String? meaning;
  String? error;
  bool loading = false;
  try {
    final route = DialogRoute<Json>(
      context: context,
      barrierDismissible: false,
      builder: (context) => LearningDialog(
        title: 'Thêm thẻ',
        fields: StatefulBuilder(
          builder: (context, redraw) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Từ kho từ')),
                  ButtonSegment(value: true, label: Text('Thẻ tự nhập')),
                ],
                selected: {custom},
                onSelectionChanged: (v) => redraw(() => custom = v.single),
              ),
              const SizedBox(height: 10),
              if (custom) ...[
                learningInput(
                  'Mặt trước',
                  front,
                  required: true,
                  maxLength: 250,
                ),
                learningInput('Mặt sau', back, required: true, maxLength: 250),
                learningInput('Ví dụ tiếng Hàn', exampleKo, maxLength: 250),
                learningInput('Dịch ví dụ', exampleVi, maxLength: 250),
              ] else ...[
                TextField(
                  controller: search,
                  decoration: InputDecoration(
                    labelText: 'Tìm từ Hàn hoặc Việt',
                    suffixIcon: IconButton(
                      tooltip: 'Tìm từ',
                      icon: const Icon(Icons.search),
                      onPressed: loading
                          ? null
                          : () async {
                              redraw(() {
                                loading = true;
                                detail = null;
                                meaning = null;
                                found = [];
                                error = null;
                              });
                              try {
                                final res = await api.get(
                                  words,
                                  query: {'q': search.text.trim(), 'size': 12},
                                );
                                if (context.mounted) {
                                  redraw(() {
                                    found = jsonItems(res['items'])
                                        .where(
                                          (w) =>
                                              !staff ||
                                              w['status'] == 'PUBLISHED',
                                        )
                                        .toList();
                                    if (found.isEmpty) {
                                      error = 'Không tìm thấy từ phù hợp.';
                                    }
                                  });
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  redraw(() => error = apiMessage(e));
                                }
                              } finally {
                                if (context.mounted) {
                                  redraw(() => loading = false);
                                }
                              }
                            },
                    ),
                  ),
                ),
                if (loading) const LinearProgressIndicator(),
                if (error != null) Text(error!),
                for (final word in found)
                  ListTile(
                    title: Text('${word['hangul']} · ${word['meaningVi']}'),
                    selected: (detail?['word'] as Json?)?['id'] == word['id'],
                    onTap: loading
                        ? null
                        : () async {
                            redraw(() {
                              loading = true;
                              error = null;
                              detail = null;
                              meaning = null;
                            });
                            try {
                              final selected = await api.get(
                                '$words/${word['id']}',
                              );
                              if (context.mounted) {
                                redraw(() {
                                  detail = selected;
                                  meaning =
                                      jsonItems(
                                            selected['meanings'],
                                          ).first['id']
                                          as String;
                                  found = [word];
                                });
                              }
                            } catch (e) {
                              if (context.mounted) {
                                redraw(() => error = apiMessage(e));
                              }
                            } finally {
                              if (context.mounted) {
                                redraw(() => loading = false);
                              }
                            }
                          },
                  ),
                if (detail != null)
                  LearningChoice(
                    label: 'Nghĩa',
                    value: meaning,
                    options: {
                      for (final m in jsonItems(detail!['meanings']))
                        m['id'] as String: m['meaningVi'] as String,
                    },
                    change: (v) => redraw(() => meaning = v),
                  ),
              ],
              const SizedBox(height: 8),
              LearningChoice(
                label: 'Chiều học',
                options: cardDirections,
                value: direction,
                change: (v) => redraw(() => direction = v!),
              ),
              if (staff)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cho xem thử'),
                  value: preview,
                  onChanged: (v) => redraw(() => preview = v),
                ),
            ],
          ),
        ),
        save: () {
          if (!custom && (detail == null || meaning == null)) {
            throw ClientFailure('Chọn từ và nghĩa muốn học.');
          }
          return api.post('$deck/cards', {
            'direction': direction,
            'preview': preview,
            if (custom) ...{
              'front': front.text.trim(),
              'back': back.text.trim(),
              'exampleKo': exampleKo.text.trim(),
              'exampleVi': exampleVi.text.trim(),
            } else ...{
              'wordId': (detail!['word'] as Json)['id'],
              'meaningId': meaning,
            },
          });
        },
      ),
    );
    final result = await Navigator.of(context, rootNavigator: true).push(route);
    await route.completed;
    return result;
  } finally {
    for (final c in [search, front, back, exampleKo, exampleVi]) {
      c.dispose();
    }
  }
}
