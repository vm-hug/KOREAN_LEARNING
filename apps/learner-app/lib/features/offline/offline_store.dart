import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:platform_client/platform_client.dart';

class OfflinePack {
  OfflinePack(this.data, this.downloadedAt);
  final Json data;
  final DateTime downloadedAt;

  String get id => data['id'] as String;
  String get deckId => data['deckId'] as String;
  String get title => data['title'] as String;
  bool get premium => data['premium'] as bool;
  DateTime get issuedAt => DateTime.parse(data['issuedAt'] as String).toUtc();
  DateTime get expiresAt => DateTime.parse(data['expiresAt'] as String).toUtc();
  List<Json> get cards => jsonItems(data['cards']);

  DateTime serverTime(DateTime localNow) =>
      issuedAt.add(localNow.difference(downloadedAt));

  bool usable(DateTime localNow) =>
      !localNow.isBefore(downloadedAt) &&
      serverTime(localNow).isBefore(expiresAt);
}

class OfflineEvent {
  OfflineEvent({
    required this.packId,
    required this.deckTitle,
    required this.data,
    required this.error,
    required this.sent,
  });

  final String packId;
  final String deckTitle;
  final Json data;
  final String? error;
  final bool sent;
  String get id => data['eventId'] as String;
}

class OfflineStore extends GeneratedDatabase {
  OfflineStore([QueryExecutor? executor]) : super(executor ?? _connection());

  static QueryExecutor _connection() => driftDatabase(
    name: 'hoc_han_offline',
    web: DriftWebOptions(
      sqlite3Wasm: Uri.base.resolve('sqlite3.wasm'),
      driftWorker: Uri.base.resolve('drift_worker.js'),
      onResult: (result) {
        if (result.chosenImplementation == WasmStorageImplementation.inMemory) {
          throw ClientFailure(
            'Trình duyệt chưa cấp bộ nhớ lưu học offline. Hãy mở cửa sổ Chrome thông thường.',
          );
        }
      },
    ),
  );

  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement('''
        CREATE TABLE offline_packs (
          owner TEXT NOT NULL, deck_id TEXT NOT NULL, pack_id TEXT NOT NULL,
          downloaded_at INTEGER NOT NULL, payload TEXT NOT NULL,
          PRIMARY KEY(owner, deck_id)
        )
      ''');
      await customStatement('''
        CREATE TABLE offline_events (
          owner TEXT NOT NULL, event_id TEXT NOT NULL, pack_id TEXT NOT NULL,
          deck_id TEXT NOT NULL, deck_title TEXT NOT NULL, card_id TEXT NOT NULL,
          created_at INTEGER NOT NULL, payload TEXT NOT NULL,
          error TEXT, sent INTEGER NOT NULL DEFAULT 0,
          PRIMARY KEY(owner, event_id), UNIQUE(owner, pack_id, card_id)
        )
      ''');
    },
    beforeOpen: (_) => customStatement('PRAGMA secure_delete = ON'),
  );

  Future<void> useOwner(String owner) => transaction(() async {
    await customStatement('DELETE FROM offline_events WHERE owner <> ?', [
      owner,
    ]);
    await customStatement('DELETE FROM offline_packs WHERE owner <> ?', [
      owner,
    ]);
  });

  Future<void> clear() => transaction(() async {
    await customStatement('DELETE FROM offline_events');
    await customStatement('DELETE FROM offline_packs');
  });

  Future<bool> hasLocalData(String owner) async {
    final row = await customSelect(
      '''
      SELECT 1 AS present FROM offline_packs WHERE owner = ?
      UNION ALL SELECT 1 FROM offline_events WHERE owner = ? AND sent = 0 LIMIT 1
      ''',
      variables: [Variable(owner), Variable(owner)],
    ).getSingleOrNull();
    return row != null;
  }

  Future<List<OfflinePack>> packs(String owner) async {
    final rows = await customSelect(
      'SELECT downloaded_at,payload FROM offline_packs WHERE owner = ? ORDER BY downloaded_at DESC',
      variables: [Variable(owner)],
    ).get();
    return [
      for (final row in rows)
        OfflinePack(
          jsonDecode(row.read<String>('payload')) as Json,
          DateTime.fromMillisecondsSinceEpoch(
            row.read<int>('downloaded_at'),
            isUtc: true,
          ),
        ),
    ];
  }

  Future<void> storePack(
    String owner,
    OfflinePack pack,
  ) => transaction(() async {
    final pending = await customSelect(
      'SELECT 1 AS pending FROM offline_events WHERE owner=? AND deck_id=? AND sent=0 AND error IS NULL LIMIT 1',
      variables: [Variable(owner), Variable(pack.deckId)],
    ).getSingleOrNull();
    if (pending != null) {
      throw ClientFailure(
        'Hãy đồng bộ lượt ôn đang chờ trước khi tải lại bộ này.',
      );
    }
    await customStatement(
      'DELETE FROM offline_events WHERE owner=? AND deck_id=? AND sent=1',
      [owner, pack.deckId],
    );
    await customStatement(
      '''
      INSERT INTO offline_packs(owner,deck_id,pack_id,downloaded_at,payload) VALUES (?,?,?,?,?)
      ON CONFLICT(owner,deck_id) DO UPDATE SET pack_id=excluded.pack_id,
        downloaded_at=excluded.downloaded_at,payload=excluded.payload
      ''',
      [
        owner,
        pack.deckId,
        pack.id,
        pack.downloadedAt.millisecondsSinceEpoch,
        jsonEncode(pack.data),
      ],
    );
  });

  Future<void> removePack(String owner, String pack) => transaction(() async {
    await customStatement(
      'DELETE FROM offline_packs WHERE owner=? AND pack_id=?',
      [owner, pack],
    );
    await customStatement(
      'DELETE FROM offline_events WHERE owner=? AND pack_id=? AND sent=1',
      [owner, pack],
    );
  });

  Future<List<OfflineEvent>> events(String owner) async {
    final rows = await customSelect(
      '''
      SELECT pack_id,deck_title,payload,error,sent FROM offline_events
      WHERE owner=? ORDER BY created_at,event_id
      ''',
      variables: [Variable(owner)],
    ).get();
    return [
      for (final row in rows)
        OfflineEvent(
          packId: row.read<String>('pack_id'),
          deckTitle: row.read<String>('deck_title'),
          data: jsonDecode(row.read<String>('payload')) as Json,
          error: row.readNullable<String>('error'),
          sent: row.read<int>('sent') != 0,
        ),
    ];
  }

  Future<void> record(
    String owner,
    OfflinePack pack,
    Json event,
    DateTime now,
  ) async {
    if (!pack.usable(now)) {
      throw ClientFailure('Gói đã hết hạn. Hãy tải lại khi có mạng.');
    }
    final count = await customUpdate(
      '''
      INSERT OR IGNORE INTO offline_events
      (owner,event_id,pack_id,deck_id,deck_title,card_id,created_at,payload)
      SELECT owner,?,pack_id,deck_id,?,?,?,? FROM offline_packs
      WHERE owner=? AND pack_id=?
      ''',
      variables: [
        Variable(event['eventId'] as String),
        Variable(pack.title),
        Variable(event['cardId'] as String),
        Variable(now.millisecondsSinceEpoch),
        Variable(jsonEncode(event)),
        Variable(owner),
        Variable(pack.id),
      ],
    );
    if (count != 1) {
      throw ClientFailure('Thẻ đã được đánh giá hoặc gói không còn trên máy.');
    }
  }

  Future<void> acknowledge(
    String owner,
    String event, {
    String? error,
  }) => customStatement(
    'UPDATE offline_events SET sent=?,error=? WHERE owner=? AND event_id=? AND sent=0',
    [error == null ? 1 : 0, error, owner, event],
  );

  Future<void> discardConflict(String owner, String event) => customStatement(
    'DELETE FROM offline_events WHERE owner=? AND event_id=? AND error IS NOT NULL',
    [owner, event],
  );
}
