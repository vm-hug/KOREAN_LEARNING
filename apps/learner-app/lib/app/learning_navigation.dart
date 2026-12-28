import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

const studyTools = [
  ('/scan', 'Quét và dịch chữ Hàn', Icons.document_scanner_outlined),
  ('/skills', 'Luyện kỹ năng', Icons.school_outlined),
  ('/skills/weekly', 'Kiểm tra tuần', Icons.fact_check_outlined),
  ('/purchases', 'Lịch sử mua', Icons.receipt_long_outlined),
  ('/tutor', 'Luyện với gia sư AI', Icons.auto_awesome_outlined),
  ('/decks', 'Thư viện bộ thẻ', Icons.style_outlined),
  ('/offline', 'Ôn offline', Icons.download_for_offline_outlined),
  ('/vocabulary-import', 'Nhập từ CSV hoặc Excel', Icons.upload_file_outlined),
  ('/dictionary', 'Tra từ vựng', Icons.translate),
  ('/mistakes', 'Sổ tay lỗi sai', Icons.fact_check_outlined),
  ('/reminders', 'Lịch nhắc học', Icons.notifications_none),
];

String studyToolLocation(String path) =>
    Uri(path: path, queryParameters: const {'from': 'study-tools'}).toString();

String? learningToolBackPath(Uri location) {
  final path = location.path;
  if (location.queryParameters['from'] == 'study-tools' &&
      studyTools.any((tool) => tool.$1 == path)) {
    return '/home';
  }
  return switch (path) {
    '/scan' || '/tutor' || '/quiz-drafts' => '/assistant',
    '/skills/weekly' ||
    '/skills/writing' ||
    '/skills/listening' ||
    '/skills/sentence' ||
    '/skills/grammar' ||
    '/skills/stories' ||
    '/skills/topik' => '/skills',
    '/skills' ||
    '/purchases' ||
    '/offline' ||
    '/vocabulary-import' ||
    '/mistakes' ||
    '/reminders' => '/home',
    _ => null,
  };
}

bool showDetailBackAction(BuildContext context) =>
    kIsWeb ||
    Theme.of(context).platform != TargetPlatform.iOS ||
    ModalRoute.isFirstOf(context) != false;

class LearningToolBackButton extends StatelessWidget {
  const LearningToolBackButton({super.key, required this.fallback});

  final String fallback;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Quay lại',
    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
    onPressed: () => context.canPop() ? context.pop() : context.go(fallback),
  );
}
