import 'package:admin/app/admin_app.dart';
import 'package:admin/features/admin/admin_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  testWidgets(
    'Nhật ký luôn có lối vào và đọc được sự kiện không có trạng thái',
    (tester) async {
      final session = _AuditSession();
      final router = GoRouter(
        initialLocation: '/skills/grammar',
        routes: [
          ShellRoute(
            builder: (_, state, child) => AdminShell(
              session: session,
              path: state.uri.path,
              child: child,
            ),
            routes: [
              GoRoute(
                path: '/skills/grammar',
                builder: (_, _) => const SizedBox(),
              ),
              GoRoute(
                path: '/audit',
                builder: (_, _) => AuditDirectory(session: session),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 410);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      final auditLink = find.widgetWithText(ListTile, 'Nhật ký quản trị');
      expect(auditLink.hitTestable(), findsOneWidget);
      await tester.tap(auditLink);
      await tester.pumpAndSettle();
      expect(find.text('Tạo sản phẩm'), findsOneWidget);
      expect(find.text('Đổi trạng thái xuất bản'), findsOneWidget);
      expect(find.textContaining('Sản phẩm product-demo'), findsOneWidget);
      expect(find.textContaining('Bản nháp → Đã xuất bản'), findsOneWidget);
      expect(find.textContaining('null'), findsNothing);

      tester.view.physicalSize = const Size(390, 540);
      router.go('/skills/grammar');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mở menu quản trị'));
      await tester.pumpAndSettle();
      expect(auditLink.hitTestable(), findsOneWidget);
      await tester.tap(auditLink);
      await tester.pumpAndSettle();
      expect(find.text('Tạo sản phẩm'), findsOneWidget);
      expect(auditLink.hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

class _AuditSession extends Fake implements SessionController {
  @override
  final PlatformClient api = _AuditApi();

  @override
  Json get profile => {'role': 'ADMIN'};
}

class _AuditApi extends Fake implements PlatformClient {
  @override
  Future<Json> get(String path, {Json? query}) async {
    expect(path, '$learningApi/admin/audit');
    return {
      'total': 2,
      'items': [
        {
          'action': 'CREATE_PRODUCT',
          'actorId': 'staff-demo',
          'entityType': 'PRODUCT',
          'entityId': 'product-demo',
          'status': null,
          'occurredAt': '2026-12-26T03:00:00Z',
        },
        {
          'action': 'CHANGE_PUBLICATION',
          'actorId': 'staff-demo',
          'entityType': 'STORY',
          'entityId': 'story-demo',
          'previousStatus': 'DRAFT',
          'status': 'PUBLISHED',
          'occurredAt': '2026-12-26T02:00:00Z',
        },
      ],
    };
  }
}
