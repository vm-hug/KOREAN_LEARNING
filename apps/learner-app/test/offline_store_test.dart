import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learner/features/offline/offline_store.dart';
import 'package:platform_client/platform_client.dart';

void main() {
  test('Gói hết hạn, lượt chờ và tài khoản tách riêng trong SQLite', () async {
    final store = OfflineStore(NativeDatabase.memory());
    addTearDown(store.close);
    final now = DateTime.utc(2026, 12, 25, 9);
    final pack = OfflinePack({
      'id': 'pack',
      'deckId': 'deck',
      'title': 'Bộ thử',
      'premium': true,
      'issuedAt': now.toIso8601String(),
      'expiresAt': now.add(const Duration(hours: 24)).toIso8601String(),
      'cards': <Json>[],
    }, now);
    const event = {'eventId': 'event', 'cardId': 'card', 'rating': 'GOOD'};
    await store.storePack('owner-a', pack);
    expect(await store.packs('owner-b'), isEmpty);
    expect(pack.usable(now.add(const Duration(hours: 24))), isFalse);
    expect(pack.usable(now.subtract(const Duration(minutes: 1))), isFalse);
    await store.record('owner-a', pack, event, now);
    await expectLater(
      store.record('owner-a', pack, event, now),
      throwsA(isA<ClientFailure>()),
    );
    await expectLater(
      store.storePack('owner-a', pack),
      throwsA(isA<ClientFailure>()),
    );
    await store.removePack('owner-a', pack.id);
    expect(await store.packs('owner-a'), isEmpty);
    expect((await store.events('owner-a')).single.sent, isFalse);
    await store.acknowledge('owner-a', 'event', error: 'Phiên bản đã đổi');
    expect((await store.events('owner-a')).single.error, 'Phiên bản đã đổi');
    await store.clear();
    expect(await store.hasLocalData('owner-a'), isFalse);
  });
}
