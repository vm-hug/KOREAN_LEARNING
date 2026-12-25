import 'dart:async';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:platform_client/platform_client.dart';

import '../assistant/assistant_ui.dart'
    show assistantRequestId, chooseImportTarget, showImported;

import 'vocabulary_pdf_native.dart'
    if (dart.library.js_interop) 'vocabulary_pdf_web.dart';

const _path = '$learningApi/vocabulary-imports';

Future<void> exportVocabulary(
  BuildContext context,
  PlatformClient api,
  String deck,
) => learningAction(context, () async {
  final location = context.findRenderObject() as RenderBox?;
  final origin = location == null
      ? null
      : location.localToGlobal(Offset.zero) & location.size;
  final bytes = await api.getBytes('$learningApi/decks/$deck/vocabulary.pdf');
  if (!context.mounted) return;
  await saveVocabularyPdf(bytes, origin);
});

class VocabularyFilesPage extends StatefulWidget {
  const VocabularyFilesPage({super.key, required this.api});
  final PlatformClient api;

  @override
  State<VocabularyFilesPage> createState() => _VocabularyFilesPageState();
}

class _VocabularyFilesPageState extends State<VocabularyFilesPage> {
  Uint8List? bytes;
  String? filename;
  Json? table;
  List<Json>? checks;
  Json? payload;
  Json? imported;
  String separator = 'COMMA';
  bool header = true;
  bool busy = false;
  int sheet = 0;
  String? korean;
  String? vietnamese;

  String valueAt(Json row, String? column) {
    final index = int.tryParse(column ?? '');
    final cells = row['cells'] as List;
    return index != null && index < cells.length ? cells[index] as String : '';
  }

  List<Json> get words => [
    for (final row in jsonItems(table?['rows']))
      <String, dynamic>{
        'row': row['row'],
        'korean': valueAt(row, korean),
        'vietnamese': valueAt(row, vietnamese),
      },
  ];

  void clearCheck() {
    checks = null;
    payload = null;
    imported = null;
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await learningAction(context, action);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pick() => run(() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'CSV hoặc Excel',
          extensions: ['csv', 'xlsx'],
          mimeTypes: [
            'text/csv',
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ],
        ),
      ],
    );
    if (file == null || !mounted) return;
    if (await file.length() > 1500000) {
      throw ClientFailure('Chọn tệp CSV hoặc XLSX tối đa 1,5 MB.');
    }
    bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      filename = file.name;
      sheet = 0;
      table = null;
      clearCheck();
    });
    await readTable();
  });

  Future<void> readTable() async {
    final contents = bytes;
    final name = filename;
    if (contents == null || name == null) return;
    final result = await widget.api.postFile(
      '$_path/preview',
      contents,
      name,
      query: {'header': header, 'separator': separator, 'sheet': sheet},
    );
    if (!mounted) return;
    final labels = (result['columns'] as List).cast<String>();
    int ko = labels.indexWhere(
      (label) => RegExp(
        r'^(ko|hangul|korean|tiếng hàn|từ tiếng hàn|한글)$',
        caseSensitive: false,
      ).hasMatch(label),
    );
    int vi = labels.indexWhere(
      (label) => RegExp(
        r'^(vi|meaning_vi|meaning|vietnamese|nghĩa|nghĩa việt|tiếng việt)$',
        caseSensitive: false,
      ).hasMatch(label),
    );
    if (ko < 0) ko = vi == 0 && labels.length > 1 ? 1 : 0;
    if (vi < 0 && labels.length > 1) vi = ko == 0 ? 1 : 0;
    setState(() {
      table = result;
      korean = '$ko';
      vietnamese = vi >= 0 ? '$vi' : null;
      clearCheck();
    });
  }

  void parseAgain() {
    setState(() {
      table = null;
      clearCheck();
    });
    unawaited(run(readTable));
  }

  Future<void> validate() => run(() async {
    final result = await widget.api.post('$_path/check', {'rows': words});
    if (mounted) setState(() => checks = jsonItems(result['rows']));
  });

  Future<void> commit() => run(() async {
    if (payload == null) {
      final valid = checks!
          .where((row) => row['status'] == 'VALID')
          .map((row) => row['row'])
          .toSet();
      final target = await chooseImportTarget(
        context,
        widget.api,
        valid.length,
      );
      if (target == null || !mounted) return;
      payload = {
        'requestId': assistantRequestId(),
        'rows': words.where((row) => valid.contains(row['row'])).toList(),
        'target': target,
      };
    }
    final result = await widget.api.post(_path, payload);
    if (!mounted) return;
    setState(() => imported = result);
    showImported(context, result);
  });

  @override
  Widget build(BuildContext context) {
    final columns = (table?['columns'] as List? ?? []).cast<String>();
    final sheets = (table?['sheets'] as List? ?? []).cast<String>();
    final labels = {
      for (final item in columns.indexed)
        '${item.$1}': '${item.$1 + 1}. ${item.$2}',
    };
    final statuses = {
      for (final row in checks ?? <Json>[]) row['row'] as int: row,
    };
    final valid = statuses.values
        .where((row) => row['status'] == 'VALID')
        .length;
    final frozen = payload != null && imported == null;
    final mapped = words;
    final visible = [
      if (checks != null)
        ...mapped.where((row) => statuses[row['row']]?['status'] != 'VALID'),
      ...mapped.where(
        (row) => checks == null || statuses[row['row']]?['status'] == 'VALID',
      ),
    ].take(25);
    return LearningContent(
      title: 'Nhập từ từ CSV hoặc Excel',
      actions: [
        FilledButton.icon(
          onPressed: busy || frozen ? null : pick,
          icon: const Icon(Icons.upload_file_outlined),
          label: const Text('Chọn tệp'),
        ),
      ],
      children: [
        if (filename == null)
          const Text(
            'Chọn tệp CSV UTF-8 hoặc XLSX chứa cột từ tiếng Hàn và nghĩa tiếng Việt.',
          ),
        if (filename != null) ...[
          Text(filename!),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Dòng đầu là tiêu đề'),
            value: header,
            onChanged: busy || frozen
                ? null
                : (value) {
                    header = value;
                    parseAgain();
                  },
          ),
          if (filename!.toLowerCase().endsWith('.csv'))
            LearningChoice(
              label: 'Dấu phân cách CSV',
              value: separator,
              options: const {
                'COMMA': 'Dấu phẩy',
                'SEMICOLON': 'Dấu chấm phẩy',
                'TAB': 'Tab',
              },
              change: (value) {
                if (value == null || busy || frozen) return;
                separator = value;
                parseAgain();
              },
            ),
          if (sheets.length > 1)
            LearningChoice(
              label: 'Trang tính Excel',
              value: '$sheet',
              options: {
                for (final item in sheets.indexed) '${item.$1}': item.$2,
              },
              change: (value) {
                if (value == null || busy || frozen) return;
                sheet = int.parse(value);
                parseAgain();
              },
            ),
        ],
        if (busy) const LinearProgressIndicator(),
        if (table != null) ...[
          const SizedBox(height: 12),
          LearningChoice(
            label: 'Cột tiếng Hàn',
            value: korean,
            options: labels,
            change: (value) {
              if (busy || frozen) return;
              setState(() {
                korean = value;
                clearCheck();
              });
            },
          ),
          LearningChoice(
            label: 'Cột nghĩa tiếng Việt',
            value: vietnamese,
            options: labels,
            change: (value) {
              if (busy || frozen) return;
              setState(() {
                vietnamese = value;
                clearCheck();
              });
            },
          ),
          const SizedBox(height: 10),
          Text('${mapped.length} dòng trong tệp'),
          if (checks != null)
            Text(
              '$valid dòng hợp lệ · ${statuses.length - valid} dòng trùng hoặc cần sửa',
            ),
          for (final row in visible)
            ListTile(
              dense: true,
              title: Text(
                'Dòng ${row['row']} · ${row['korean']} / ${row['vietnamese']}',
              ),
              subtitle: statuses[row['row']]?['message'] == null
                  ? null
                  : Text(statuses[row['row']]!['message'] as String),
            ),
          if (busy || frozen || imported != null) const SizedBox(height: 8),
          if (imported != null)
            Text('Đã lưu ${jsonItems(imported!['words']).length} từ.'),
          if (imported == null)
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed:
                      busy ||
                          frozen ||
                          korean == null ||
                          vietnamese == null ||
                          korean == vietnamese
                      ? null
                      : validate,
                  child: const Text('Kiểm tra dữ liệu'),
                ),
                FilledButton(
                  onPressed: busy || valid == 0 ? null : commit,
                  child: Text(
                    frozen ? 'Gửi lại yêu cầu lưu' : 'Nhập $valid từ hợp lệ',
                  ),
                ),
              ],
            ),
        ],
      ],
    );
  }
}
