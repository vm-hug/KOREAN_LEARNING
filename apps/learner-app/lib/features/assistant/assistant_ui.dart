import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

String assistantRequestId() {
  final random = Random.secure();
  final values = List.generate(16, (_) => random.nextInt(256));
  values[6] = values[6] & 15 | 64;
  values[8] = values[8] & 63 | 128;
  final hex = values
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String assistantError(Object error) => error is ClientFailure
    ? error.message
    : 'Có lỗi khi xử lý nội dung. Bạn có thể thử lại.';

String scanError(String? code) => switch (code) {
  'DEMO_IMAGE_ONLY' =>
    'Bản demo nhận ảnh mẫu. Hãy dùng ảnh mẫu, nhập chữ Hàn hoặc cấu hình Gemini.',
  'DEMO_TEXT_ONLY' =>
    'Bản demo dịch câu 학교에 갔어요. và 물 주세요. Bạn có thể thử một câu mẫu.',
  'OCR_NO_HANGUL' =>
    'Không tìm thấy chữ Hàn rõ trong ảnh. Hãy chụp lại, cắt vùng chữ hoặc dán văn bản.',
  'AI_QUOTA' => 'Bạn đã hết hạn mức hôm nay. Hạn mức làm mới lúc 00:00 UTC.',
  'AI_PROVIDER_BUSY' =>
    'Gemini đang quá tải hoặc hết hạn mức. Hãy thử lại sau.',
  'AI_TIMEOUT' ||
  'AI_INTERRUPTED' ||
  'SCAN_INTERRUPTED' => 'Tác vụ đã hết thời gian xử lý. Bạn có thể thử lại.',
  'SCAN_BUSY' => 'Đang có nhiều bản quét. Hãy thử lại sau.',
  'AI_INVALID_RESPONSE' => 'Phản hồi AI chưa đúng định dạng. Hãy thử lại.',
  _ => 'Không xử lý được lần này. Bạn có thể giữ văn bản và thử lại.',
};

Future<bool> consentToAi(
  BuildContext context,
  Json usage, {
  required String action,
  required bool sendingImage,
}) async {
  if (usage['provider'] == 'off') {
    throw ClientFailure(
      'Tính năng AI đang tắt. Hãy cấu hình backend để tiếp tục.',
    );
  }
  if (usage['external'] != true) return false;
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(action),
          content: Text(
            sendingImage
                ? 'Ảnh đã chọn sẽ được gửi tới Gemini để nhận diện chữ. Ứng dụng không lưu ảnh gốc. Hãy bỏ thông tin cá nhân trước khi gửi.'
                : 'Nội dung học của tác vụ này sẽ được gửi tới Gemini. Hãy bỏ thông tin cá nhân trước khi gửi. Kiểm tra lại gợi ý AI trước khi lưu.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Đồng ý và gửi'),
            ),
          ],
        ),
      ) ??
      false;
}

class AssistantQuota extends StatelessWidget {
  const AssistantQuota({super.key, required this.usage});
  final Json usage;
  @override
  Widget build(BuildContext context) => Text(switch (usage['provider']) {
    'off' => 'AI đang tắt trên máy chủ.',
    'demo' =>
      "Chế độ demo · Còn ${usage['ocrRemaining']} lượt quét và ${usage['aiRemaining']} lượt AI hôm nay",
    _ =>
      "Gemini · Còn ${usage['ocrRemaining']} lượt quét và ${usage['aiRemaining']} lượt AI hôm nay",
  });
}

class AssistantHub extends StatelessWidget {
  const AssistantHub({super.key});
  @override
  Widget build(BuildContext context) => LearningContent(
    title: 'Trợ lý học tiếng Hàn',
    children: [
      for (final item in [
        (
          '/scan',
          'Quét và dịch',
          'Nhận diện chữ Hàn từ ảnh hoặc dán văn bản để dịch.',
          Icons.document_scanner_outlined,
        ),
        (
          '/tutor',
          'Gia sư AI',
          'Luyện hội thoại, sửa câu và lưu từ hữu ích.',
          Icons.forum_outlined,
        ),
        (
          '/quiz-drafts',
          'Tạo đề nháp',
          'Sinh câu hỏi trắc nghiệm từ bộ thẻ bạn có quyền học.',
          Icons.quiz_outlined,
        ),
      ])
        Card(
          child: ListTile(
            leading: Icon(item.$4),
            title: Text(item.$2),
            subtitle: Text(item.$3),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(item.$1),
          ),
        ),
    ],
  );
}

Future<Json?> chooseImportTarget(
  BuildContext context,
  PlatformClient api,
  int count, {
  bool allowNew = true,
}) async {
  final decks = await api.get('$learningApi/decks', query: {'size': 100});
  if (!context.mounted) return null;
  final destination = _ImportDestination(decks, allowNew: allowNew);
  final route = DialogRoute<Json>(
    context: context,
    builder: (_) => LearningDialog(
      title: 'Lưu $count từ',
      fields: destination.fields(),
      save: () async => destination.value,
    ),
  );
  try {
    return await Navigator.of(context, rootNavigator: true).push(route);
  } finally {
    await route.completed;
    destination.dispose();
  }
}

class _ImportDestination {
  _ImportDestination(Json decks, {bool allowNew = true})
    : choices = {
        'words': 'Kho từ · Đã lưu',
        if (allowNew) 'new': 'Tạo bộ thẻ mới',
        for (final deck in jsonItems(decks['items']))
          if (deck['editable'] == true)
            deck['id'] as String: deck['title'] as String,
      };

  final Map<String, String> choices;
  final title = TextEditingController();
  String selected = 'words';
  bool reverse = false;

  Json get value => {
    if (selected != 'words' && selected != 'new') 'deckId': selected,
    if (selected == 'new') 'newDeckTitle': title.text.trim(),
    'reverse': reverse,
  };

  void dispose() => title.dispose();

  Widget fields() => StatefulBuilder(
    builder: (context, redraw) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LearningChoice(
          label: 'Lưu vào',
          options: choices,
          value: selected,
          change: (value) {
            if (value != null) redraw(() => selected = value);
          },
        ),
        if (selected == 'new') ...[
          const SizedBox(height: 10),
          learningInput(
            'Tên bộ thẻ mới',
            title,
            required: true,
            maxLength: 100,
          ),
        ],
        if (selected != 'words') ...[
          const SizedBox(height: 8),
          LearningChoice(
            label: 'Chiều học',
            options: cardDirections,
            value: reverse ? 'VI_KO' : 'KO_VI',
            change: (value) => redraw(() => reverse = value == 'VI_KO'),
          ),
        ],
      ],
    ),
  );
}

void showImported(BuildContext context, Json result) {
  final deck = result['deckId'] as String?;
  final words = jsonItems(result['words']).length;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('Đã lưu $words từ vào Kho từ › Đã lưu.'),
      action: SnackBarAction(
        label: deck == null ? 'Xem từ đã lưu' : 'Mở bộ thẻ',
        onPressed: () => context.push(
          deck == null ? '/dictionary?saved=true' : '/decks/$deck',
        ),
      ),
    ),
  );
}

Future<Json?> reviewSuggestion(
  BuildContext context,
  Json word, {
  Json? reading,
  Json? decks,
  Future<Json> Function(Json word, Json target)? saveWord,
}) async {
  final surface = word['surface'] as String;
  final originalLemma = (word['lemma'] as String?)?.trim();
  final lemma = TextEditingController(
    text: originalLemma == null || originalLemma.isEmpty
        ? surface
        : originalLemma,
  );
  final meaning = TextEditingController(text: word['meaningVi'] as String?);
  final korean = TextEditingController(text: word['exampleKo'] as String?);
  final vietnamese = TextEditingController(text: word['exampleVi'] as String?);
  final destination = saveWord == null ? null : _ImportDestination(decks ?? {});
  final initialLemma = lemma.text;
  var pos = word['pos'] as String? ?? 'OTHER';
  final route = DialogRoute<Json>(
    context: context,
    builder: (_) => LearningDialog(
      title: 'Xác nhận từ $surface',
      fields: StatefulBuilder(
        builder: (context, redraw) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if ((reading?['surfaceRomanization'] as String? ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  'Phiên âm trong câu: ${reading!['surfaceRomanization']}',
                ),
              ),
            learningInput('Nguyên thể', lemma, required: true, maxLength: 100),
            if (reading != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ValueListenableBuilder(
                  valueListenable: lemma,
                  builder: (context, value, _) => Text(
                    value.text.trim() == initialLemma
                        ? 'Phiên âm nguyên thể: ${reading['romanization']}'
                        : 'Phiên âm sẽ cập nhật khi lưu nguyên thể mới.',
                  ),
                ),
              ),
            learningInput(
              'Nghĩa tiếng Việt',
              meaning,
              required: true,
              maxLength: 240,
            ),
            if (destination != null) ...[
              destination.fields(),
              const SizedBox(height: 10),
            ],
            LearningChoice(
              label: 'Từ loại',
              options: basicWordParts,
              value: pos,
              change: (value) {
                if (value != null) redraw(() => pos = value);
              },
            ),
            const SizedBox(height: 8),
            learningInput('Ví dụ tiếng Hàn', korean, maxLength: 250),
            learningInput('Dịch ví dụ', vietnamese, maxLength: 250),
          ],
        ),
      ),
      save: () async {
        final reviewed = <String, dynamic>{
          'surface': surface,
          'lemma': lemma.text.trim(),
          'meaningVi': meaning.text.trim(),
          'pos': pos,
          'exampleKo': korean.text.trim(),
          'exampleVi': vietnamese.text.trim(),
        };
        return saveWord == null
            ? reviewed
            : saveWord(reviewed, destination!.value);
      },
    ),
  );
  try {
    return await Navigator.of(context, rootNavigator: true).push(route);
  } finally {
    await route.completed;
    destination?.dispose();
    for (final controller in [lemma, meaning, korean, vietnamese]) {
      controller.dispose();
    }
  }
}
