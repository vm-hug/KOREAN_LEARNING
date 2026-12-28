import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'api_client.dart';
import 'learning_ui.dart';
import 'shared/widgets/highlighted_korean_text.dart';
import 'shared/widgets/korean_speech_button.dart';

class VocabularyPage extends StatefulWidget {
  const VocabularyPage({
    super.key,
    required this.api,
    this.staffRole,
    this.initialQuery = '',
    this.initialCategory,
    this.initialSaved = false,
  });
  final PlatformClient api;
  final String? staffRole;
  final String initialQuery;
  final String? initialCategory;
  final bool initialSaved;

  @override
  State<VocabularyPage> createState() => _VocabularyPageState();
}

class _VocabularyPageState extends State<VocabularyPage> {
  final query = TextEditingController();
  late Future<Json> results;
  late Future<List<Json>> categories;
  int page = 0;
  String search = '';
  String? level, pos, category;
  bool favorites = false;
  late bool saved;
  bool get staff => widget.staffRole != null;
  String get path => '$learningApi/${staff ? 'admin/' : ''}words';

  @override
  void initState() {
    super.initState();
    saved = !staff && widget.initialSaved;
    query.text = widget.initialQuery;
    search = widget.initialQuery.trim();
    categories = widget.api.getList('$learningApi/categories');
    final slug = widget.initialCategory;
    results = slug == null
        ? load()
        : categories.then((rows) {
            if (!mounted) return <String, dynamic>{};
            for (final row in rows) {
              if (row['slug'] == slug) category = row['id'] as String;
            }
            return load();
          });
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<Json> load() => widget.api.get(
    path,
    query: {
      'q': search,
      'page': page,
      if (level != null) 'level': level,
      if (pos != null) 'pos': pos,
      if (category != null) 'category': category,
      if (favorites) 'favorites': true,
      if (saved) 'saved': true,
    },
  );

  void refresh([int nextPage = 0]) => setState(() {
    page = nextPage;
    results = load();
  });

  void find() {
    search = query.text.trim();
    refresh();
  }

  Future<void> categoryDialog() async {
    final name = TextEditingController();
    final slug = TextEditingController();
    try {
      final item = await showDialog<Object>(
        context: context,
        builder: (context) => LearningDialog(
          title: 'Thêm chủ đề',
          fields: Column(
            children: [
              learningInput('Tên chủ đề', name, required: true, maxLength: 80),
              learningInput(
                'Mã chủ đề (ví dụ du-lich)',
                slug,
                required: true,
                maxLength: 60,
              ),
            ],
          ),
          save: () => widget.api.post('$learningApi/admin/categories', {
            'name': name.text.trim(),
            'slug': slug.text.trim(),
          }),
        ),
      );
      if (item != null && mounted) {
        setState(
          () => categories = widget.api.getList('$learningApi/categories'),
        );
      }
    } finally {
      name.dispose();
      slug.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: categories,
    retry: () => setState(
      () => categories = widget.api.getList('$learningApi/categories'),
    ),
    builder: (options) => LearningContent(
      title: staff ? 'Quản lý từ vựng' : 'Kho từ vựng',
      actions: [
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Thêm từ'),
          onPressed: () async {
            if (await editWord(context, widget.api, path, options) != null &&
                mounted) {
              refresh();
            }
          },
        ),
        if (staff)
          OutlinedButton(
            onPressed: categoryDialog,
            child: const Text('Thêm chủ đề'),
          ),
      ],
      children: [
        if (!staff) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Tất cả')),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.bookmark_outline),
                  label: Text('Đã lưu'),
                ),
              ],
              selected: {saved},
              showSelectedIcon: false,
              onSelectionChanged: (selection) {
                saved = selection.single;
                refresh();
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: query,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => find(),
          decoration: InputDecoration(
            labelText: 'Tìm tiếng Hàn hoặc tiếng Việt',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              tooltip: 'Tìm',
              onPressed: find,
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),
        if (staff) ...[
          const SizedBox(height: 10),
          LearningChoice(
            label: 'Chủ đề / Bộ từ vựng',
            options: categoryOptions(options),
            value: category,
            empty: 'Tất cả',
            change: (value) {
              category = value;
              refresh();
            },
          ),
        ],
        if (!staff) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 145,
                child: LearningChoice(
                  label: 'Cấp độ',
                  options: learningLevels,
                  value: level,
                  empty: 'Tất cả',
                  change: (v) {
                    level = v;
                    refresh();
                  },
                ),
              ),
              SizedBox(
                width: 145,
                child: LearningChoice(
                  label: 'Từ loại',
                  options: wordParts,
                  value: pos,
                  empty: 'Tất cả',
                  change: (v) {
                    pos = v;
                    refresh();
                  },
                ),
              ),
              SizedBox(
                width: 175,
                child: LearningChoice(
                  label: 'Chủ đề',
                  options: categoryOptions(options),
                  value: category,
                  empty: 'Tất cả',
                  change: (v) {
                    category = v;
                    refresh();
                  },
                ),
              ),
              FilterChip(
                label: const Text('Yêu thích'),
                selected: favorites,
                onSelected: (v) {
                  favorites = v;
                  refresh();
                },
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        LearningLoad(
          future: results,
          retry: () => refresh(page),
          builder: (data) {
            final words = jsonItems(data['items']);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (words.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      saved &&
                              search.isEmpty &&
                              level == null &&
                              pos == null &&
                              category == null &&
                              !favorites
                          ? 'Từ bạn lưu từ Trợ lý hoặc nhập từ tệp sẽ xuất hiện ở đây.'
                          : 'Không tìm thấy từ vựng.',
                    ),
                  ),
                for (final item in words)
                  Card(
                    child: ListTile(
                      leading: !staff && item['personal'] == true
                          ? const Icon(Icons.person_outline)
                          : const Icon(Icons.translate),
                      title: Text(item['hangul'] as String),
                      subtitle: Text(
                        '${item['meaningVi']} · ${wordParts[item['pos']] ?? ''}',
                      ),
                      trailing: staff
                          ? Text(publicationLabels[item['status']] ?? '')
                          : Icon(
                              item['favorite'] == true
                                  ? Icons.star
                                  : Icons.chevron_right,
                            ),
                      onTap: () async {
                        final changed = await showDialog<bool>(
                          context: context,
                          builder: (context) => _WordDetail(
                            api: widget.api,
                            itemPath: '$path/${item['id']}',
                            categories: options,
                            role: widget.staffRole,
                          ),
                        );
                        if (changed == true && mounted) refresh(page);
                      },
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

class _WordDetail extends StatefulWidget {
  const _WordDetail({
    required this.api,
    required this.itemPath,
    required this.categories,
    this.role,
  });
  final PlatformClient api;
  final String itemPath;
  final List<Json> categories;
  final String? role;
  @override
  State<_WordDetail> createState() => _WordDetailState();
}

class _WordDetailState extends State<_WordDetail> {
  late Future<Json> details;
  bool changed = false;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    details = widget.api.get(widget.itemPath);
  }

  void reload() => setState(() => details = widget.api.get(widget.itemPath));
  Future<void> mutate(Future<void> Function() run) async {
    setState(() => busy = true);
    await learningAction(context, () async {
      await run();
      if (!mounted) return;
      changed = true;
      reload();
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> changeIllustration(Json data, {required bool remove}) async {
    final XFile? file;
    if (remove) {
      file = null;
    } else {
      try {
        file = await ImagePicker().pickImage(source: ImageSource.gallery);
      } catch (failure) {
        if (mounted) await learningAction(context, () async => throw failure);
        return;
      }
      if (!mounted || file == null) return;
    }
    await mutate(() async {
      String? uploadedId;
      try {
        if (file != null) {
          final upload = await widget.api.uploadImage(
            await file.readAsBytes(),
            file.name,
            purpose: 'WORD_ILLUSTRATION',
          );
          uploadedId = upload['id'] as String;
        }
        await widget.api.put('${widget.itemPath}/illustration', {
          'mediaId': uploadedId,
          'version': data['version'],
        });
      } catch (_) {
        if (uploadedId != null) {
          try {
            await widget.api.delete('$learningApi/media/$uploadedId');
          } on ClientFailure {
            // A successful attachment can keep the file when the response was lost.
          }
        }
        rethrow;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Dialog(
    child: SizedBox(
      width: 540,
      child: LearningLoad(
        future: details,
        retry: reload,
        builder: (data) {
          final word = data['word'] as Json;
          final id = word['id'];
          final favoritePath = '$learningApi/me/favorites/words/$id';
          final role = widget.role;
          final categories = categoryOptions(widget.categories);
          final illustration = data['illustrationMediaId'] as String?;
          final romanization = data['romanization'] as String? ?? '';
          final examples = jsonItems(data['examples']);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        word['hangul'] as String,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                    KoreanSpeechButton(text: word['hangul'] as String),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: busy
                          ? null
                          : () => Navigator.pop(context, changed),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (romanization.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      romanization,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                Text(
                  [
                        if (word['lemma'] != word['hangul']) word['lemma'],
                        wordParts[word['pos']],
                        learningLevels[word['level']],
                        if (role != null) publicationLabels[word['status']],
                      ]
                      .whereType<String>()
                      .where((v) => v.isNotEmpty)
                      .toSet()
                      .join(' · '),
                ),
                if (illustration != null) ...[
                  const SizedBox(height: 12),
                  _WordIllustration(
                    key: ValueKey(illustration),
                    api: widget.api,
                    path: '${widget.itemPath}/illustration',
                  ),
                ],
                if (role != null && word['editable'] == true)
                  Wrap(
                    spacing: 6,
                    children: [
                      TextButton.icon(
                        icon: const Icon(Icons.image_outlined),
                        label: Text(
                          illustration == null
                              ? 'Thêm ảnh minh hoạ'
                              : 'Đổi ảnh minh hoạ',
                        ),
                        onPressed: busy
                            ? null
                            : () => changeIllustration(data, remove: false),
                      ),
                      if (illustration != null)
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => changeIllustration(data, remove: true),
                          child: const Text('Gỡ ảnh'),
                        ),
                    ],
                  ),
                const SizedBox(height: 10),
                for (final id in (data['categoryIds'] as List? ?? []))
                  if (categories.containsKey(id)) Text(categories[id]!),
                for (final meaning in jsonItems(data['meanings']))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.short_text),
                    title: Text(meaning['meaningVi'] as String),
                  ),
                if (examples.isNotEmpty)
                  Text('Ví dụ', style: Theme.of(context).textTheme.titleMedium),
                for (final example in examples)
                  Card(
                    child: ListTile(
                      title: _HighlightedWordExample(example: example),
                      subtitle: Text(example['translationVi'] as String),
                    ),
                  ),
                if ((data['note'] as String? ?? '').isNotEmpty)
                  Text(data['note'] as String),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (role == null) ...[
                      OutlinedButton.icon(
                        icon: Icon(
                          word['favorite'] == true
                              ? Icons.star
                              : Icons.star_outline,
                        ),
                        label: Text(
                          word['favorite'] == true
                              ? 'Bỏ yêu thích'
                              : 'Yêu thích',
                        ),
                        onPressed: busy
                            ? null
                            : () => mutate(() async {
                                if (word['favorite'] == true) {
                                  await widget.api.delete(favoritePath);
                                } else {
                                  await widget.api.postAction(favoritePath);
                                }
                              }),
                      ),
                      FilledButton(
                        onPressed: busy
                            ? null
                            : () => addWordToDeck(context, widget.api, data),
                        child: const Text('Thêm vào bộ thẻ'),
                      ),
                    ],
                    if (word['editable'] == true)
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () async {
                                final collection = widget.itemPath.substring(
                                  0,
                                  widget.itemPath.lastIndexOf('/'),
                                );
                                if (await editWord(
                                          context,
                                          widget.api,
                                          collection,
                                          widget.categories,
                                          existing: data,
                                        ) !=
                                        null &&
                                    mounted) {
                                  changed = true;
                                  reload();
                                }
                              },
                        child: const Text('Sửa từ'),
                      ),
                    if (role == null && word['editable'] == true)
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () async {
                                if (!await confirmLearning(
                                      context,
                                      'Lưu trữ từ này?',
                                    ) ||
                                    !mounted) {
                                  return;
                                }
                                await mutate(() async {
                                  await widget.api.delete(widget.itemPath);
                                  if (context.mounted) {
                                    Navigator.pop(context, true);
                                  }
                                });
                              },
                        child: const Text('Lưu trữ'),
                      ),
                    if (role != null)
                      for (final stage in publicationActions(role, word))
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => mutate(() async {
                                  await widget.api.patch(
                                    '${widget.itemPath}/publication',
                                    {'status': stage},
                                  );
                                }),
                          child: Text(publicationActionLabel(stage)),
                        ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _WordIllustration extends StatefulWidget {
  const _WordIllustration({super.key, required this.api, required this.path});
  final PlatformClient api;
  final String path;

  @override
  State<_WordIllustration> createState() => _WordIllustrationState();
}

class _WordIllustrationState extends State<_WordIllustration> {
  late final image = widget.api.imageAt(widget.path);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: image,
    builder: (context, snapshot) => snapshot.hasData
        ? ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.memory(
              snapshot.data!,
              height: 165,
              fit: BoxFit.contain,
              semanticLabel: 'Ảnh minh hoạ từ vựng',
            ),
          )
        : snapshot.hasError
        ? const Text('Chưa tải được ảnh minh hoạ.')
        : const LinearProgressIndicator(),
  );
}

(int, int)? _exampleRange(Json example) {
  final sentence = example['sentenceKo'] as String;
  final start = example['highlightStart'];
  final end = example['highlightEnd'];
  return start is int &&
          end is int &&
          start >= 0 &&
          end > start &&
          end <= sentence.length
      ? (start, end)
      : null;
}

class _HighlightedWordExample extends StatelessWidget {
  const _HighlightedWordExample({required this.example});
  final Json example;

  @override
  Widget build(BuildContext context) {
    final sentence = example['sentenceKo'] as String;
    final range = _exampleRange(example);
    return HighlightedKoreanText(
      sentence: sentence,
      start: range?.$1,
      end: range?.$2,
    );
  }
}

String _editableExample(Json example) {
  final sentence = example['sentenceKo'] as String;
  final range = _exampleRange(example);
  if (range == null) return sentence;
  final (start, end) = range;
  return '${sentence.substring(0, start)}**${sentence.substring(start, end)}**${sentence.substring(end)}';
}

Json _writeExample(List<String> pair) {
  final marked = pair.first.trim();
  final translation = pair.last.trim();
  final parts = marked.split('**');
  if (parts.length == 1) {
    return {'sentenceKo': marked, 'translationVi': translation};
  }
  if (parts.length != 3 ||
      parts[1].trim().isEmpty ||
      marked.replaceAll('**', '').trim() != parts.join()) {
    throw ClientFailure('Đặt một đoạn từ cần tô màu giữa hai dấu **.');
  }
  return {
    'sentenceKo': parts.join(),
    'translationVi': translation,
    'highlightStart': parts.first.length,
    'highlightEnd': parts.first.length + parts[1].length,
  };
}

Future<Json?> editWord(
  BuildContext context,
  PlatformClient api,
  String path,
  List<Json> categories, {
  Json? existing,
}) async {
  final word = existing?['word'] as Json?;
  final hangul = TextEditingController(text: word?['hangul'] as String?);
  final lemma = TextEditingController(text: word?['lemma'] as String?);
  final roman = TextEditingController(
    text: existing?['romanization'] as String?,
  );
  final note = TextEditingController(text: existing?['note'] as String?);
  final meanings = TextEditingController(
    text: jsonItems(
      existing?['meanings'],
    ).map((v) => v['meaningVi']).join('\n'),
  );
  final examples = TextEditingController(
    text: jsonItems(
      existing?['examples'],
    ).map((v) => "${_editableExample(v)} | ${v['translationVi']}").join('\n'),
  );
  final selected = {
    ...(existing?['categoryIds'] as List? ?? []).cast<String>(),
  };
  var level = word?['level'] as String? ?? 'BEGINNER';
  var pos = word?['pos'] as String? ?? 'NOUN';
  try {
    return await showDialog<Json>(
      context: context,
      barrierDismissible: false,
      builder: (context) => LearningDialog(
        title: existing == null ? 'Thêm từ vựng' : 'Sửa từ vựng',
        fields: StatefulBuilder(
          builder: (context, redraw) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              learningInput(
                'Từ tiếng Hàn',
                hangul,
                required: true,
                maxLength: 100,
              ),
              learningInput('Dạng từ gốc', lemma, maxLength: 100),
              learningInput(
                'Nghĩa tiếng Việt (mỗi dòng một nghĩa)',
                meanings,
                required: true,
                lines: 3,
              ),
              LearningChoice(
                label: 'Từ loại',
                options: wordParts,
                value: pos,
                change: (v) => redraw(() => pos = v!),
              ),
              const SizedBox(height: 8),
              LearningChoice(
                label: 'Cấp độ',
                options: learningLevels,
                value: level,
                change: (v) => redraw(() => level = v!),
              ),
              const SizedBox(height: 8),
              learningInput('Phiên âm', roman, maxLength: 100),
              learningInput(
                'Ví dụ theo mẫu câu có **từ tô màu** | nghĩa Việt',
                examples,
                lines: 3,
              ),
              learningInput('Ghi chú', note, lines: 2, maxLength: 600),
              Wrap(
                spacing: 6,
                children: [
                  for (final entry in categoryOptions(categories).entries)
                    FilterChip(
                      label: Text(entry.value),
                      selected: selected.contains(entry.key),
                      onSelected: (v) => redraw(() {
                        if (v && selected.length < 8) selected.add(entry.key);
                        if (!v) selected.remove(entry.key);
                      }),
                    ),
                ],
              ),
            ],
          ),
        ),
        save: () {
          final pairs = examples.text
              .split('\n')
              .where((line) => line.trim().isNotEmpty)
              .map((line) => line.split('|'))
              .toList();
          if (pairs.any(
            (p) => p.length != 2 || p.any((part) => part.trim().isEmpty),
          )) {
            throw ClientFailure(
              'Mỗi ví dụ cần có câu tiếng Hàn và bản dịch, cách nhau bằng dấu |.',
            );
          }
          final data = {
            'hangul': hangul.text.trim(),
            'lemma': lemma.text.trim(),
            'romanization': roman.text.trim(),
            'pos': pos,
            'level': level,
            'note': note.text.trim(),
            'meanings': meanings.text
                .split('\n')
                .map((v) => v.trim())
                .where((v) => v.isNotEmpty)
                .toList(),
            'examples': [for (final pair in pairs) _writeExample(pair)],
            'categoryIds': selected.toList(),
            if (existing != null) 'version': existing['version'],
          };
          return word == null
              ? api.post(path, data)
              : api.patch('$path/${word['id']}', data);
        },
      ),
    );
  } finally {
    for (final c in [hangul, lemma, roman, note, meanings, examples]) {
      c.dispose();
    }
  }
}

Future<void> addWordToDeck(
  BuildContext context,
  PlatformClient api,
  Json word,
) async {
  await learningAction(context, () async {
    final data = await api.get('$learningApi/decks', query: {'size': 100});
    if (!context.mounted) return;
    final decks = {
      for (final d in jsonItems(
        data['items'],
      ).where((d) => d['editable'] == true))
        d['id'] as String: d['title'] as String,
    };
    if (decks.isEmpty) {
      throw ClientFailure('Tạo bộ thẻ trong mục Bộ thẻ rồi thêm từ này.');
    }
    final meanings = {
      for (final m in jsonItems(word['meanings']))
        m['id'] as String: m['meaningVi'] as String,
    };
    var selected = decks.keys.first;
    var meaning = meanings.keys.first;
    var direction = 'KO_VI';
    final result = await showDialog<Object>(
      context: context,
      builder: (context) => LearningDialog(
        title: 'Thêm vào bộ thẻ',
        fields: StatefulBuilder(
          builder: (context, redraw) => Column(
            children: [
              LearningChoice(
                label: 'Bộ thẻ',
                options: decks,
                value: selected,
                change: (v) => redraw(() => selected = v!),
              ),
              const SizedBox(height: 8),
              LearningChoice(
                label: 'Nghĩa',
                options: meanings,
                value: meaning,
                change: (v) => redraw(() => meaning = v!),
              ),
              const SizedBox(height: 8),
              LearningChoice(
                label: 'Chiều học',
                options: cardDirections,
                value: direction,
                change: (v) => redraw(() => direction = v!),
              ),
            ],
          ),
        ),
        save: () => api.post('$learningApi/decks/$selected/cards', {
          'wordId': (word['word'] as Json)['id'],
          'meaningId': meaning,
          'direction': direction,
        }),
      ),
    );
    if (result != null && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã thêm thẻ.')));
    }
  });
}
