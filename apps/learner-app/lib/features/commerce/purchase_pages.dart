import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';
import 'package:url_launcher/url_launcher.dart';

import '../assistant/assistant_ui.dart' show assistantRequestId;

const _sales = '$learningApi/orders';
const paymentStatuses = {
  'PENDING': 'Chờ thanh toán',
  'PAID': 'Đã thanh toán',
  'FAILED': 'Thanh toán thất bại',
  'CANCELED': 'Đã hủy',
  'EXPIRED': 'Đã hết hạn',
  'REFUNDED': 'Đã hoàn tiền',
};

String _total(Json row) =>
    moneyMinor(row['amountMinor'] as int, row['currency'] as String);

class PurchaseDeckPage extends StatefulWidget {
  const PurchaseDeckPage({super.key, required this.api, required this.deckId});
  final PlatformClient api;
  final String deckId;
  @override
  State<PurchaseDeckPage> createState() => _PurchaseDeckPageState();
}

class _PurchaseDeckPageState extends State<PurchaseDeckPage> {
  late Future<Json> data = load();
  String requestId = assistantRequestId();
  bool busy = false;
  String? error;

  Future<Json> load() => widget.api.get(
    '$learningApi/products',
    query: {'deckId': widget.deckId, 'size': 1},
  );
  void refresh() => setState(() => data = load());

  Future<void> buy(String productId) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.api.post(_sales, {
        'requestId': requestId,
        'productId': productId,
        'returnChannel': kIsWeb ? 'WEB' : 'MOBILE',
      });
      if (!mounted) return;
      await context.push('/purchases/${result['id']}');
      if (mounted) {
        requestId = assistantRequestId();
        refresh();
      }
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LearningLoad(
    future: data,
    retry: refresh,
    builder: (payload) {
      final product = jsonItems(payload['items']).firstOrNull;
      return LearningContent(
        title: 'Mua bộ thẻ',
        maxWidth: 680,
        children: [
          if (product == null)
            const Text('Bộ thẻ này chưa mở bán.')
          else ...[
            SeoulPanel(
              color: seoulPremiumSoft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SeoulPill('Premium', status: 'PREMIUM'),
                  const SizedBox(height: 10),
                  Text(
                    product['name'] as String,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    moneyMinor(
                      product['priceMinor'] as int,
                      product['currency'] as String,
                    ),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  const Text('Mua một lần cho bộ thẻ này'),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (product['purchased'] == true)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : context.go('/decks/${widget.deckId}'),
                  child: const Text('Mở bộ thẻ'),
                ),
              )
            else if (product['checkoutAvailable'] == true)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: busy ? null : () => buy(product['id'] as String),
                  child: Text(busy ? 'Đang tạo đơn…' : 'Tạo đơn mua'),
                ),
              )
            else
              const Text('Thanh toán hiện chưa khả dụng cho bộ thẻ này.'),
          ],
        ],
      );
    },
  );
}

class PurchaseOrderPage extends StatefulWidget {
  const PurchaseOrderPage({super.key, required this.api, required this.id});
  final PlatformClient api;
  final String id;
  @override
  State<PurchaseOrderPage> createState() => _PurchaseOrderPageState();
}

class _PurchaseOrderPageState extends State<PurchaseOrderPage>
    with WidgetsBindingObserver {
  Json? order;
  String? error;
  bool busy = true;
  Timer? poll;
  String get path => '$_sales/${widget.id}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(run(() => widget.api.get(path)));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        order != null &&
        _payable(order!) &&
        !busy) {
      unawaited(run(refreshStatus, automatic: true));
    }
  }

  Future<Json> verify() =>
      widget.api.post('$learningApi/payments/verify', {'orderId': widget.id});

  Future<Json> refreshStatus() async {
    final latest = await widget.api.get(path);
    if (latest['status'] == 'PENDING' && _payable(latest)) {
      return verify();
    }
    return latest;
  }

  Future<void> run(
    Future<Json> Function() request, {
    bool automatic = false,
  }) async {
    poll?.cancel();
    setState(() {
      busy = true;
      if (!automatic) error = null;
    });
    try {
      final next = await request();
      if (mounted) {
        setState(() {
          order = next;
          error = null;
        });
        if (_payable(next)) {
          poll = Timer(
            const Duration(seconds: 12),
            () => run(refreshStatus, automatic: true),
          );
        }
      }
    } catch (failure) {
      if (mounted) {
        setState(() => error = apiMessage(failure));
        if (order != null && _payable(order!)) {
          poll = Timer(
            const Duration(seconds: 12),
            () => run(refreshStatus, automatic: true),
          );
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool _payable(Json row) =>
      row['demoCheckoutAvailable'] == true || row['checkoutUrl'] is String;

  Future<void> openVnPay(String destination) async {
    await learningAction(context, () async {
      final target = Uri.tryParse(destination);
      if (target == null ||
          target.scheme != 'https' ||
          !const {
            'sandbox.vnpayment.vn',
            'sandbox.vnpaytest.vn',
          }.contains(target.host) ||
          target.path != '/paymentv2/vpcpay.html' ||
          target.userInfo.isNotEmpty ||
          target.hasPort) {
        throw ClientFailure('Địa chỉ VNPay Sandbox không hợp lệ.');
      }
      if (!await launchUrl(
        target,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      )) {
        throw ClientFailure('Không mở được VNPay Sandbox.');
      }
    });
  }

  Future<Json> simulate(String outcome) => widget.api.post(
    '$learningApi/payments/mock/orders/${widget.id}',
    {'outcome': outcome},
  );

  @override
  Widget build(BuildContext context) {
    final row = order;
    return LearningContent(
      title: 'Đơn mua bộ thẻ',
      children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (row == null)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: busy ? null : () => run(() => widget.api.get(path)),
              child: const Text('Tải lại đơn'),
            ),
          )
        else ...[
          Card(
            child: ListTile(
              title: Text(row['productName'] as String),
              subtitle: Text(paymentStatuses[row['status']] ?? ''),
              trailing: Text(_total(row)),
            ),
          ),
          SelectableText('Mã đơn ${row['id']}'),
          if (row['provider'] == 'FAKE_DEMO') ...[
            const SizedBox(height: 12),
            const Text('Thanh toán mô phỏng. Giao dịch dùng để kiểm thử.'),
          ],
          if (row['provider'] == 'VNPAY_SANDBOX' &&
              row['status'] == 'PENDING') ...[
            const SizedBox(height: 12),
            const Text(
              'Mở VNPay Sandbox để thanh toán. Sau khi hoàn tất, quay lại ứng dụng để tự động xác nhận đơn.',
            ),
          ],
          const SizedBox(height: 12),
          if (row['demoCheckoutAvailable'] == true)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: busy ? null : () => run(() => simulate('PAID')),
                  child: const Text('Mô phỏng thanh toán'),
                ),
                OutlinedButton(
                  onPressed: busy ? null : () => run(() => simulate('FAILED')),
                  child: const Text('Mô phỏng lỗi'),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => run(() => simulate('CANCELED')),
                  child: const Text('Hủy đơn'),
                ),
              ],
            ),
          Wrap(
            spacing: 8,
            children: [
              if (row['checkoutUrl'] case final String url)
                FilledButton.icon(
                  onPressed: () => openVnPay(url),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Mở VNPay Sandbox'),
                ),
              if (row['status'] == 'PAID')
                FilledButton(
                  onPressed: () => context.go('/decks/${row['deckId']}'),
                  child: const Text('Mở bộ thẻ'),
                ),
              if (const [
                'CANCELED',
                'FAILED',
                'EXPIRED',
              ].contains(row['status']))
                FilledButton(
                  onPressed: () => context.go('/purchase/${row['deckId']}'),
                  child: const Text('Thử mua lại'),
                ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => run(
                        _payable(row)
                            ? refreshStatus
                            : () => widget.api.get(path),
                      ),
                child: const Text('Cập nhật trạng thái'),
              ),
              TextButton(
                onPressed: () => context.go('/purchases'),
                child: const Text('Lịch sử mua'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class PurchaseHistoryPage extends StatefulWidget {
  const PurchaseHistoryPage({super.key, required this.api});
  final PlatformClient api;
  @override
  State<PurchaseHistoryPage> createState() => _PurchaseHistoryPageState();
}

class _PurchaseHistoryPageState extends State<PurchaseHistoryPage> {
  int page = 0;
  int accessPage = 0;
  bool access = false;
  bool restoring = false;
  late Future<Json> data = load();
  Future<Json> load() => widget.api.get(
    access ? '$learningApi/me/entitlements' : _sales,
    query: {'page': access ? accessPage : page},
  );

  void refresh([int? next]) => setState(() {
    if (next != null) {
      if (access) {
        accessPage = next;
      } else {
        page = next;
      }
    }
    data = load();
  });

  Future<void> restore() async {
    setState(() => restoring = true);
    await learningAction(context, () async {
      final result = await widget.api.post('$learningApi/payments/restore');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã kiểm tra ${result['checked']} đơn. Có ${result['active']} quyền đang hoạt động.',
          ),
        ),
      );
      refresh();
    });
    if (mounted) setState(() => restoring = false);
  }

  @override
  Widget build(BuildContext context) => LearningContent(
    title: 'Lịch sử mua',
    actions: [
      OutlinedButton.icon(
        onPressed: restoring ? null : restore,
        icon: const Icon(Icons.sync),
        label: const Text('Khôi phục giao dịch'),
      ),
    ],
    children: [
      Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Đơn hàng'),
            selected: !access,
            onSelected: (_) {
              if (access) {
                access = false;
                refresh();
              }
            },
          ),
          ChoiceChip(
            label: const Text('Quyền học'),
            selected: access,
            onSelected: (_) {
              if (!access) {
                access = true;
                refresh();
              }
            },
          ),
        ],
      ),
      LearningLoad(
        future: data,
        retry: refresh,
        builder: (result) {
          final items = jsonItems(result['items']);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (items.isEmpty) const Text('Chưa có giao dịch trong mục này.'),
              for (final row in items)
                Card(
                  child: ListTile(
                    title: Text(row['productName'] as String),
                    subtitle: Text(
                      access
                          ? row['status'] == 'ACTIVE'
                                ? 'Có quyền học'
                                : 'Quyền học đã kết thúc'
                          : '${paymentStatuses[row['status']]} · ${_total(row)}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      if (access) {
                        await context.push('/decks/${row['deckId']}');
                      } else {
                        await context.push('/purchases/${row['id']}');
                      }
                      if (mounted) refresh();
                    },
                  ),
                ),
              learningPager(
                access ? accessPage : page,
                result['total'] as int,
                result['size'] as int,
                refresh,
              ),
            ],
          );
        },
      ),
    ],
  );
}
