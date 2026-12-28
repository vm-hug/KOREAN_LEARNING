import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:platform_client/platform_client.dart';

import '../../app/learning_navigation.dart';
import 'assistant_ui.dart';
import 'scan_image.dart';

const _root = '$learningApi/scans';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, required this.api, this.id});
  final PlatformClient api;
  final String? id;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final source = TextEditingController();
  final editor = TextEditingController();
  final selected = <String>{};
  ({String text, Set<String> ids})? selectedRange;
  Json? current;
  Json? usage;
  ScanImage? image;
  Timer? pollTimer;
  bool busy = false;
  bool history = false;
  bool dirty = false;
  bool networkError = false;
  String? error;
  String? importRequest;
  String? importSignature;
  int retryDelay = 1;
  int historyPage = 0;
  late Future<Json> historyItems;

  String get path => '$_root/${widget.id}';

  @override
  void initState() {
    super.initState();
    historyItems = widget.id == null ? loadHistory() : Future.value({});
    unawaited(loadUsage());
    if (widget.id != null) unawaited(refresh());
  }

  @override
  void dispose() {
    pollTimer?.cancel();
    source.dispose();
    editor.dispose();
    super.dispose();
  }

  Future<Json> loadHistory() =>
      widget.api.get(_root, query: {'page': historyPage});

  Future<void> loadUsage() async {
    try {
      final data = await widget.api.get('$learningApi/ai/usage');
      if (mounted) setState(() => usage = data);
    } catch (e) {
      if (mounted && error == null) setState(() => error = assistantError(e));
    }
  }

  void synchronize(Json row, {bool replaceText = false}) {
    final changed = current?['revision'] != row['revision'];
    if (replaceText || !dirty) {
      final text = row['text'] as String;
      if (text != editor.text) editor.text = text;
    }
    if (changed) {
      selected.clear();
      selectedRange = null;
      dirty = false;
    }
    current = row;
    networkError = false;
    if (row['status'] == 'PROCESSING') {
      pollTimer?.cancel();
      pollTimer = Timer(Duration(seconds: retryDelay), refresh);
      retryDelay = (retryDelay * 2).clamp(1, 5);
    } else {
      pollTimer?.cancel();
      retryDelay = 1;
      unawaited(loadUsage());
    }
  }

  Future<void> refresh() async {
    try {
      final row = await widget.api.get(path);
      if (!mounted) return;
      setState(() => synchronize(row));
    } catch (e) {
      if (mounted) {
        setState(() {
          networkError = true;
          error = assistantError(e);
        });
      }
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => error = assistantError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<Json> provider() async {
    final data = await widget.api.get('$learningApi/ai/usage');
    if (mounted) setState(() => usage = data);
    return data;
  }

  void openDocument(Json row) {
    if (mounted) {
      context.push('/scan/${row['id']}').then((_) {
        if (mounted) setState(() => historyItems = loadHistory());
      });
    }
  }

  Future<void> createText({String? recognized}) async {
    final text = recognized ?? source.text.trim();
    if (text.trim().isEmpty) {
      throw ClientFailure('Nhập văn bản tiếng Hàn để tiếp tục.');
    }
    openDocument(
      await widget.api.post(_root, {
        'text': text,
        'history': history,
        'onDevice': recognized != null,
      }),
    );
  }

  Future<void> recognizeImage({bool sendToServer = false}) async {
    final photo = image;
    if (photo == null) return;
    if (onDeviceOcr && !sendToServer) {
      final text = await recognizeOnDevice(photo);
      await createText(recognized: text);
      return;
    }
    final currentUsage = await provider();
    if (!mounted) return;
    final consent = await consentToAi(
      context,
      currentUsage,
      action: 'Nhận diện ảnh',
      sendingImage: true,
    );
    if (currentUsage['external'] == true && !consent) return;
    final row = await widget.api.postImage(
      _root,
      photo.bytes,
      photo.filename,
      query: {'history': history, 'consent': consent},
    );
    openDocument(row);
  }

  Future<void> patchText() async {
    final row = await widget.api.patch('$path/text', {
      'text': editor.text,
      'revision': current!['revision'],
    });
    if (!mounted) return;
    setState(() {
      dirty = false;
      synchronize(row, replaceText: true);
      selected.clear();
      selectedRange = null;
    });
  }

  Future<void> analyze() async {
    if (dirty) await patchText();
    if (!mounted) return;
    final currentUsage = await provider();
    if (!mounted) return;
    final consent = await consentToAi(
      context,
      currentUsage,
      action: 'Dịch và phân tích',
      sendingImage: false,
    );
    if (currentUsage['external'] == true && !consent) return;
    final row = await widget.api.post('$path/analyze', {
      'revision': current!['revision'],
      'consent': consent,
    });
    if (mounted) setState(() => synchronize(row));
  }

  Future<void> addSelection() async {
    final selection = editor.selection;
    final text = editor.text;
    if (!selection.isValid ||
        selection.isCollapsed ||
        selection.end > text.length) {
      throw ClientFailure('Bôi đen một từ hoặc cụm chữ Hàn trong ô văn bản.');
    }
    if (dirty) {
      throw ClientFailure(
        'Lưu và dịch phiên bản hiện tại trước khi phân tích phần chọn.',
      );
    }
    var start = selection.start;
    var end = selection.end;
    while (start < end && text[start].trim().isEmpty) {
      start++;
    }
    while (end > start && text[end - 1].trim().isEmpty) {
      end--;
    }
    if (start == end) throw ClientFailure('Chọn phần văn bản có chữ Hàn.');
    final currentUsage = await provider();
    if (!mounted) return;
    final consent = await consentToAi(
      context,
      currentUsage,
      action: 'Phân tích phần đã chọn',
      sendingImage: false,
    );
    if (currentUsage['external'] == true && !consent) return;
    final revision = current!['revision'];
    final response = await widget.api.postWithLongTimeout(
      '$path/candidates/selection',
      {
        'revision': revision,
        'startOffset': start,
        'endOffset': end,
        'consent': consent,
      },
    );
    if (!mounted) return;
    await refresh();
    if (!mounted || networkError || current?['revision'] != revision) return;
    setState(() {
      selected.clear();
      selectedRange = (
        text: text.substring(start, end),
        ids: jsonItems(
          response['candidates'],
        ).map((candidate) => candidate['id'] as String).toSet(),
      );
    });
  }

  Future<void> saveSelection() async {
    final ids = selected.toList()..sort();
    final target = await chooseImportTarget(context, widget.api, ids.length);
    if (target == null || !mounted) return;
    final result = await importCandidates(ids, target);
    onImported(ids, result);
  }

  Future<Json> importCandidates(List<String> ids, Json target, {Json? edited}) {
    final revision = current!['revision'];
    final signature = '$revision/$ids/$target/$edited';
    if (signature != importSignature) {
      importRequest = assistantRequestId();
      importSignature = signature;
    }
    return widget.api.post('$path/save', {
      'revision': revision,
      'requestId': importRequest,
      'candidateIds': ids,
      'target': target,
    });
  }

  void onImported(List<String> ids, Json result) {
    if (!mounted) return;
    setState(() => selected.removeAll(ids));
    showImported(context, result);
  }

  Future<void> editAndSave(Json candidate) async {
    final decks = await widget.api.get(
      '$learningApi/decks',
      query: {'size': 100},
    );
    if (!mounted) return;
    final id = candidate['id'] as String;
    final revision = current!['revision'];
    final result = await reviewSuggestion(
      context,
      candidate['word'] as Json,
      reading: candidate,
      decks: decks,
      saveWord: (word, target) async {
        await widget.api.patch('$path/candidates/$id', {
          'revision': revision,
          'word': word,
        });
        return importCandidates([id], target, edited: word);
      },
    );
    if (result == null || !mounted) return;
    onImported([id], result);
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.id == null) return entry();
    final row = current;
    final result = row?['result'] as Json?;
    final range = selectedRange;
    final candidates = jsonItems(
      result?['candidates'],
    ).where((item) => range == null || range.ids.contains(item['id']));
    final processing = row?['status'] == 'PROCESSING';
    final buttonsEnabled = row != null && !busy;
    return LearningContent(
      title: 'Bản quét và bản dịch',
      actions: [
        if (showDetailBackAction(context))
          TextButton.icon(
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/scan'),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Quét và dịch'),
          ),
        FilledButton.icon(
          onPressed: buttonsEnabled && !processing ? () => run(analyze) : null,
          icon: const Icon(Icons.translate),
          label: const Text('Dịch và phân tích'),
        ),
        if (row != null)
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: const Text('Xóa bản quét'),
            onPressed: busy
                ? null
                : () => run(() async {
                    if (!await confirmLearning(
                          context,
                          'Xóa văn bản và kết quả của bản quét này?',
                        ) ||
                        !mounted) {
                      return;
                    }
                    await widget.api.delete(path);
                    if (context.mounted) {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/scan');
                      }
                    }
                  }),
          ),
      ],
      children: [
        if (usage != null) AssistantQuota(usage: usage!),
        if (row == null || processing || busy)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          ),
        if (processing)
          Text(
            row!['job'] == 'OCR'
                ? 'Đang nhận diện ảnh…'
                : 'Đang dịch và phân tích…',
          ),
        if (error != null || row?['status'] == 'FAILED')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              error ?? scanError(row?['errorCode'] as String?),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (networkError)
          TextButton(onPressed: refresh, child: const Text('Tải lại bản quét')),
        if (row != null) ...[
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final textField = TextField(
                controller: editor,
                minLines: 4,
                maxLines: 12,
                maxLength: 6000,
                readOnly:
                    busy ||
                    (processing && row['job'] == 'OCR' && editor.text.isEmpty),
                onChanged: (value) => setState(() {
                  dirty = value != row['text'];
                  if (dirty) {
                    selected.clear();
                    selectedRange = null;
                  }
                }),
                decoration: const InputDecoration(
                  labelText: 'Văn bản tiếng Hàn',
                  alignLabelWithHint: true,
                ),
              );
              final translation = SeoulPanel(
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Bản dịch tiếng Việt',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        dirty
                            ? 'Dịch lại sau khi lưu thay đổi.'
                            : result?['translationVi'] as String? ??
                                  'Chưa có bản dịch.',
                      ),
                    ],
                  ),
                ),
              );
              return constraints.maxWidth >= 700
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: textField),
                        const SizedBox(width: 12),
                        Expanded(child: translation),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [textField, translation],
                    );
            },
          ),
          Wrap(
            spacing: 8,
            children: [
              if (dirty)
                OutlinedButton(
                  onPressed: busy ? null : () => run(patchText),
                  child: const Text('Lưu văn bản'),
                ),
              if (result != null && !dirty)
                OutlinedButton(
                  onPressed: busy ? null : () => run(addSelection),
                  child: const Text('Phân tích phần bôi đen'),
                ),
            ],
          ),
          if (result != null && !dirty) ...[
            const SizedBox(height: 12),
            Text(
              range == null ? 'Từ và cụm từ' : 'Gợi ý trong phần bôi đen',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (range != null) ...[
              SelectableText(range.text),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() => selectedRange = null),
                  child: const Text('Xem tất cả gợi ý'),
                ),
              ),
            ],
            if (candidates.isEmpty)
              Text(
                range == null
                    ? 'Bôi đen một cụm trong văn bản để phân tích.'
                    : 'Chưa có gợi ý cho phần bôi đen này.',
              ),
            for (final item in candidates)
              Card(
                child: ListTile(
                  title: Align(
                    alignment: Alignment.centerLeft,
                    child: FilterChip(
                      label: Text(
                        '${(item['word'] as Json)['surface']} → ${(item['word'] as Json)['lemma']}',
                      ),
                      selected: selected.contains(item['id']),
                      selectedColor: Theme.of(
                        context,
                      ).colorScheme.primaryContainer,
                      onSelected: busy
                          ? null
                          : (checked) => setState(() {
                              if (checked) {
                                selected.add(item['id'] as String);
                              } else {
                                selected.remove(item['id']);
                              }
                            }),
                    ),
                  ),
                  subtitle: _SuggestionReading(candidate: item),
                  trailing: IconButton(
                    tooltip: 'Sửa và lưu ${(item['word'] as Json)['surface']}',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: busy ? null : () => run(() => editAndSave(item)),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: busy || selected.isEmpty
                    ? null
                    : () => run(saveSelection),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: Text('Lưu ${selected.length} từ đã chọn'),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget entry() => LearningContent(
    title: 'Quét chữ Hàn',
    actions: [
      FilledButton.tonalIcon(
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('Chọn ảnh'),
        onPressed: busy
            ? null
            : () => run(() async {
                final picked = await pickScanImage(ImageSource.gallery);
                if (mounted && picked != null) setState(() => image = picked);
              }),
      ),
      FilledButton.tonalIcon(
        icon: const Icon(Icons.camera_alt_outlined),
        label: const Text('Chụp ảnh'),
        onPressed: busy
            ? null
            : () => run(() async {
                final picked = await pickScanImage(ImageSource.camera);
                if (mounted && picked != null) setState(() => image = picked);
              }),
      ),
      if (usage?['provider'] == 'demo')
        OutlinedButton(
          onPressed: busy
              ? null
              : () => run(() async {
                  final sample = await widget.api.imageAt(
                    '$_root/sample-image',
                  );
                  if (mounted) {
                    setState(() => image = ScanImage(sample, 'ocr-sample.png'));
                  }
                }),
          child: const Text('Dùng ảnh mẫu'),
        ),
    ],
    children: [
      if (usage != null) AssistantQuota(usage: usage!),
      if (busy) const LinearProgressIndicator(),
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Lưu vào lịch sử quét'),
        subtitle: const Text(
          'Ứng dụng chỉ lưu văn bản và kết quả. Bạn có thể xóa bản quét bất cứ lúc nào.',
        ),
        value: history,
        onChanged: busy ? null : (value) => setState(() => history = value),
      ),
      if (image != null) ...[
        SizedBox(
          height: 210,
          child: Image.memory(
            image!.bytes,
            fit: BoxFit.contain,
            semanticLabel: 'Ảnh xem trước',
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.crop_rotate),
              label: const Text('Cắt và xoay'),
              onPressed: busy
                  ? null
                  : () => run(() async {
                      final updated = await cropScanImage(context, image!);
                      if (mounted && updated != null) {
                        setState(() => image = updated);
                      }
                    }),
            ),
            FilledButton(
              onPressed: busy ? null : () => run(recognizeImage),
              child: Text(
                onDeviceOcr ? 'Nhận diện trên thiết bị' : 'Nhận diện ảnh',
              ),
            ),
            if (onDeviceOcr)
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => run(() => recognizeImage(sendToServer: true)),
                child: const Text('Nhận diện qua máy chủ'),
              ),
            TextButton(
              onPressed: busy ? null : () => setState(() => image = null),
              child: const Text('Bỏ ảnh'),
            ),
          ],
        ),
      ],
      const SizedBox(height: 12),
      TextField(
        controller: source,
        minLines: 2,
        maxLines: 6,
        maxLength: 6000,
        decoration: const InputDecoration(
          labelText: 'Hoặc dán văn bản tiếng Hàn',
          alignLabelWithHint: true,
        ),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonal(
          onPressed: busy ? null : () => run(createText),
          child: const Text('Dùng văn bản'),
        ),
      ),
      const SizedBox(height: 20),
      Text('Lịch sử quét', style: Theme.of(context).textTheme.titleLarge),
      LearningLoad(
        future: historyItems,
        retry: () => setState(() => historyItems = loadHistory()),
        builder: (data) {
          final items = jsonItems(data['items']);
          return Column(
            children: [
              if (items.isEmpty)
                const ListTile(
                  title: Text('Chưa có bản quét nào được lưu vào lịch sử.'),
                ),
              for (final row in items)
                Card(
                  child: ListTile(
                    title: Text(
                      (row['preview'] as String).isEmpty
                          ? 'Ảnh chữ Hàn'
                          : row['preview'] as String,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openDocument(row),
                  ),
                ),
              learningPager(
                historyPage,
                data['total'] as int,
                data['size'] as int,
                (page) {
                  setState(() {
                    historyPage = page;
                    historyItems = loadHistory();
                  });
                },
              ),
            ],
          );
        },
      ),
    ],
  );
}

class _SuggestionReading extends StatelessWidget {
  const _SuggestionReading({required this.candidate});

  final Json candidate;

  @override
  Widget build(BuildContext context) {
    final surface = candidate['surfaceRomanization'] as String? ?? '';
    final lemma = candidate['romanization'] as String? ?? '';
    final reading = surface.isNotEmpty && lemma.isNotEmpty && surface != lemma
        ? '$surface → $lemma'
        : surface.isNotEmpty
        ? surface
        : lemma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (reading.isNotEmpty)
          Text(
            reading,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        Text((candidate['word'] as Json)['meaningVi'] as String),
      ],
    );
  }
}
