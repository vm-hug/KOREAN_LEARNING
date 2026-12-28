import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'api_client.dart';

const learningApi = '/api/v1';
const learningLevels = {
  'BEGINNER': 'Sơ cấp',
  'INTERMEDIATE': 'Trung cấp',
  'ADVANCED': 'Cao cấp',
};
const basicWordParts = {
  'NOUN': 'Danh từ',
  'VERB': 'Động từ',
  'ADJECTIVE': 'Tính từ',
  'ADVERB': 'Phó từ',
  'PARTICLE': 'Trợ từ',
  'PRONOUN': 'Đại từ',
  'NUMERAL': 'Số từ',
  'PHRASE': 'Cụm từ',
  'OTHER': 'Khác',
};
const wordParts = {
  ...basicWordParts,
  'INTERJECTION': 'Thán từ',
  'BOUND_NOUN': 'Danh từ phụ thuộc (đơn vị)',
  'NOUN_PHRASE': 'Cụm danh từ',
  'VERB_PHRASE': 'Cụm từ / biểu đạt động từ',
  'ADJECTIVE_PHRASE': 'Cụm từ / biểu đạt tính chất',
  'ADVERBIAL_EXPRESSION': 'Cụm từ có chức năng phó từ',
  'EXPRESSION': 'Biểu đạt giao tiếp',
};
const cardDirections = {'KO_VI': 'Hàn → Việt', 'VI_KO': 'Việt → Hàn'};
const publicationLabels = {
  'DRAFT': 'Bản nháp',
  'IN_REVIEW': 'Chờ duyệt',
  'PUBLISHED': 'Đã xuất bản',
  'ARCHIVED': 'Đã lưu trữ',
};

typedef Json = Map<String, dynamic>;

List<Json> jsonItems(Object? value) => (value as List? ?? []).cast<Json>();

String apiMessage(Object error) => error is ClientFailure
    ? error.message
    : 'Không tải được dữ liệu. Bạn thử lại nhé.';

class LearningContent extends StatelessWidget {
  const LearningContent({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
    this.maxWidth = 1080,
  });
  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 40),
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineMedium),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    ),
  );
}

class LearningLoad<T> extends StatelessWidget {
  const LearningLoad({
    super.key,
    required this.future,
    required this.builder,
    required this.retry,
  });
  final Future<T> future;
  final Widget Function(T) builder;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          ),
        );
      }
      if (snapshot.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(apiMessage(snapshot.error!)),
                TextButton(onPressed: retry, child: const Text('Tải lại')),
              ],
            ),
          ),
        );
      }
      return builder(snapshot.data as T);
    },
  );
}

Future<void> learningAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(apiMessage(error))));
    }
  }
}

Future<bool> confirmLearning(BuildContext context, String message) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    ) ??
    false;

class LearningChoice extends StatelessWidget {
  const LearningChoice({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.change,
    this.empty,
  });
  final String label;
  final Map<String, String> options;
  final String? value;
  final String? empty;
  final ValueChanged<String?> change;
  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(labelText: label),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        isExpanded: true,
        isDense: true,
        value: options.containsKey(value) ? value : '',
        items: [
          if (empty != null || !options.containsKey(value))
            DropdownMenuItem(value: '', child: Text(empty ?? 'Chọn')),
          for (final entry in options.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text(entry.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) => change(value == '' ? null : value),
      ),
    ),
  );
}

Map<String, String> categoryOptions(List<Json> values) => {
  for (final item in values) item['id'] as String: item['name'] as String,
};

class LearningDialog extends StatefulWidget {
  const LearningDialog({
    super.key,
    required this.title,
    required this.fields,
    required this.save,
  });
  final String title;
  final Widget fields;
  final Future<Object?> Function() save;
  @override
  State<LearningDialog> createState() => _LearningDialogState();
}

class _LearningDialogState extends State<LearningDialog> {
  final form = GlobalKey<FormState>();
  String? error;
  bool busy = false;

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.save();
      if (mounted) Navigator.pop(context, result ?? true);
    } catch (failure) {
      if (mounted) {
        setState(() {
          busy = false;
          error = apiMessage(failure);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IgnorePointer(ignoring: busy, child: widget.fields),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(busy ? 'Đang lưu…' : 'Lưu'),
        ),
      ],
    ),
  );
}

Widget learningInput(
  String label,
  TextEditingController value, {
  bool required = false,
  int lines = 1,
  int? maxLength,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: TextFormField(
    controller: value,
    maxLines: lines,
    maxLength: maxLength,
    decoration: InputDecoration(labelText: label, counterText: ''),
    validator: required
        ? (text) => text == null || text.trim().isEmpty ? 'Nhập $label' : null
        : null,
  ),
);

Widget learningPager(
  int page,
  int total,
  int size,
  ValueChanged<int> onChange,
) => Row(
  mainAxisAlignment: MainAxisAlignment.end,
  children: [
    Text('Trang ${page + 1} · $total kết quả'),
    IconButton(
      tooltip: 'Trang trước',
      onPressed: page == 0 ? null : () => onChange(page - 1),
      icon: const Icon(Icons.navigate_before),
    ),
    IconButton(
      tooltip: 'Trang sau',
      onPressed: (page + 1) * size >= total ? null : () => onChange(page + 1),
      icon: const Icon(Icons.navigate_next),
    ),
  ],
);

Future<Json?> editLearningDeck(
  BuildContext context,
  PlatformClient api,
  List<Json> categories, {
  required bool staff,
  Json? existing,
}) async {
  final title = TextEditingController(text: existing?['title'] as String?);
  final description = TextEditingController(
    text: existing?['description'] as String?,
  );
  var level = existing?['level'] as String? ?? 'BEGINNER';
  var category = existing?['categoryId'] as String?;
  var cover = existing?['coverMediaId'] as String?;
  var access = existing?['accessType'] as String? ?? 'FREE';
  var visibility = existing?['visibility'] as String? ?? 'PUBLISHED_CATALOG';
  var allowCopy = existing?['allowCopy'] == true;
  XFile? newCover;
  String? coverError;
  final path = '$learningApi/${staff ? 'admin/' : ''}decks';
  try {
    final route = DialogRoute<Json>(
      context: context,
      barrierDismissible: false,
      builder: (context) => LearningDialog(
        title: existing == null ? 'Tạo bộ thẻ' : 'Sửa bộ thẻ',
        fields: StatefulBuilder(
          builder: (context, redraw) => Column(
            children: [
              learningInput(
                'Tên bộ thẻ',
                title,
                required: true,
                maxLength: 100,
              ),
              learningInput('Mô tả', description, lines: 2, maxLength: 600),
              LearningChoice(
                label: 'Cấp độ',
                options: learningLevels,
                value: level,
                change: (value) => redraw(() => level = value!),
              ),
              const SizedBox(height: 8),
              LearningChoice(
                label: 'Chủ đề',
                options: categoryOptions(categories),
                value: category,
                empty: 'Chưa chọn',
                change: (value) => redraw(() => category = value),
              ),
              if (staff) ...[
                const SizedBox(height: 8),
                LearningChoice(
                  label: 'Quyền truy cập',
                  options: const {
                    'FREE': 'Miễn phí',
                    'PAID': 'Trả phí · xem thử',
                  },
                  value: access,
                  change: (value) => redraw(() => access = value!),
                ),
                const SizedBox(height: 8),
                LearningChoice(
                  label: 'Hiển thị sau khi xuất bản',
                  options: const {
                    'PUBLISHED_CATALOG': 'Trong Catalog',
                    'PUBLIC': 'Qua liên kết',
                  },
                  value: visibility,
                  change: (value) => redraw(() => visibility = value!),
                ),
                if (access == 'FREE')
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Cho học viên sao chép bộ thẻ'),
                    value: allowCopy,
                    onChanged: (value) => redraw(() => allowCopy = value),
                  ),
              ],
              Wrap(
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.image_outlined),
                    label: Text(
                      newCover?.name ??
                          (cover == null
                              ? 'Chọn ảnh bìa PNG hoặc JPEG'
                              : 'Đổi ảnh bìa'),
                    ),
                    onPressed: () async {
                      try {
                        final file = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                          maxWidth: 1400,
                          imageQuality: 85,
                        );
                        if (file != null && context.mounted) {
                          redraw(() {
                            if (RegExp(
                              r'\.(png|jpe?g)$',
                              caseSensitive: false,
                            ).hasMatch(file.name)) {
                              newCover = file;
                              coverError = null;
                            } else {
                              coverError = 'Chọn ảnh PNG hoặc JPEG.';
                            }
                          });
                        }
                      } catch (error) {
                        if (context.mounted) {
                          redraw(() => coverError = apiMessage(error));
                        }
                      }
                    },
                  ),
                  if (cover != null || newCover != null)
                    TextButton(
                      onPressed: () => redraw(() {
                        cover = null;
                        newCover = null;
                      }),
                      child: const Text('Bỏ ảnh'),
                    ),
                ],
              ),
              if (coverError != null) Text(coverError!),
            ],
          ),
        ),
        save: () async {
          final file = newCover;
          if (file != null) {
            final uploaded = await api.uploadImage(
              await file.readAsBytes(),
              file.name,
              purpose: 'DECK_COVER',
            );
            cover = uploaded['id'] as String;
            newCover = null;
          }
          final data = {
            'title': title.text.trim(),
            'description': description.text.trim(),
            'level': level,
            'categoryId': category,
            'coverMediaId': cover,
            'accessType': access,
            if (staff) 'visibility': visibility,
            if (staff) 'allowCopy': access == 'FREE' && allowCopy,
            if (existing != null) 'version': existing['version'],
          };
          return existing == null
              ? api.post(path, data)
              : api.patch('$path/${existing['id']}', data);
        },
      ),
    );
    final result = await Navigator.of(context, rootNavigator: true).push(route);
    await route.completed;
    return result;
  } finally {
    title.dispose();
    description.dispose();
  }
}

List<String> publicationActions(String role, Json item) {
  if (item['editable'] != true) return [];
  final stage = item['status'];
  return [
    if (stage == 'DRAFT') 'IN_REVIEW',
    if (stage == 'IN_REVIEW' || (role == 'ADMIN' && stage == 'ARCHIVED'))
      'DRAFT',
    if (role == 'ADMIN' && (stage == 'DRAFT' || stage == 'IN_REVIEW'))
      'PUBLISHED',
    if ((role == 'ADMIN' || stage == 'DRAFT') && stage != 'ARCHIVED')
      'ARCHIVED',
  ];
}

String publicationActionLabel(String stage) => switch (stage) {
  'DRAFT' => 'Đưa về bản nháp',
  'IN_REVIEW' => 'Gửi duyệt',
  'PUBLISHED' => 'Xuất bản',
  _ => 'Lưu trữ',
};
