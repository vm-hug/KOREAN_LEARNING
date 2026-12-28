import 'package:flutter/material.dart';
import 'package:platform_client/platform_client.dart';

const _products = '$learningApi/admin/products';
const _orders = '$learningApi/admin/orders';
const _commerce = '$learningApi/admin/commerce';

const _statuses = {
  'PENDING': 'Chờ thanh toán',
  'PAID': 'Đã thanh toán',
  'FAILED': 'Thất bại',
  'CANCELED': 'Đã hủy',
  'EXPIRED': 'Đã hết hạn',
  'REFUNDED': 'Đã hoàn tiền',
};

enum _CommerceTab { products, orders, revenue }

class CommercePage extends StatefulWidget {
  const CommercePage({super.key, required this.api});
  final PlatformClient api;
  @override
  State<CommercePage> createState() => _CommercePageState();
}

class _CommercePageState extends State<CommercePage> {
  _CommerceTab tab = _CommerceTab.products;
  late Future<Json> data = load();
  int page = 0;
  String? status;
  bool busy = false;
  String? error;

  Future<Json> load() async {
    return switch (tab) {
      _CommerceTab.products => widget.api.get(_products, query: {'page': page}),
      _CommerceTab.orders => widget.api.get(
        _orders,
        query: {'page': page, 'status': ?status},
      ),
      _CommerceTab.revenue => {
        'items': await widget.api.getList('$_commerce/revenue'),
      },
    };
  }

  void refresh([int? next]) => setState(() {
    page = next ?? page;
    data = load();
  });

  Future<void> edit(Json? product) async {
    List<Json> decks = [];
    if (product == null) {
      setState(() {
        busy = true;
        error = null;
      });
      try {
        final list = await widget.api.get(
          '$learningApi/admin/decks',
          query: {'size': 100},
        );
        decks = jsonItems(
          list['items'],
        ).where((row) => row['accessType'] == 'PAID').toList();
      } catch (failure) {
        if (mounted) setState(() => error = apiMessage(failure));
        return;
      } finally {
        if (mounted) setState(() => busy = false);
      }
      if (decks.isEmpty) {
        if (mounted) {
          setState(
            () => error = 'Hãy tạo một bộ thẻ trả phí trong mục Bộ thẻ trước.',
          );
        }
        return;
      }
    }
    if (!mounted) return;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => _ProductEditor(
        product: product,
        decks: decks,
        save: (input) async {
          if (product == null) {
            await widget.api.post(_products, input);
          } else {
            await widget.api.put('$_products/${product['id']}', input);
          }
        },
      ),
    );
    if (result == true && mounted) refresh();
  }

  Future<void> refund(Json order) async {
    if (!await confirmLearning(
          context,
          'Hoàn giao dịch mô phỏng này và thu hồi quyền học bộ thẻ?',
        ) ||
        !mounted) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.post('$_commerce/mock/orders/${order['id']}/refund');
      if (mounted) refresh();
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reconcile(Json order) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.post('$_commerce/vnpay/orders/${order['id']}/verify');
      if (mounted) refresh();
    } catch (failure) {
      if (mounted) setState(() => error = apiMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LearningContent(
    title: 'Thương mại',
    actions: [
      if (tab == _CommerceTab.products)
        FilledButton.icon(
          onPressed: busy ? null : () => edit(null),
          icon: const Icon(Icons.add),
          label: const Text('Tạo sản phẩm'),
        ),
      TextButton(
        onPressed: busy ? null : refresh,
        child: const Text('Làm mới'),
      ),
    ],
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final (value, label) in const [
            (_CommerceTab.products, 'Sản phẩm'),
            (_CommerceTab.orders, 'Đơn hàng'),
            (_CommerceTab.revenue, 'Doanh thu'),
          ])
            ChoiceChip(
              label: Text(label),
              selected: tab == value,
              onSelected: busy
                  ? null
                  : (_) {
                      if (tab == value) return;
                      tab = value;
                      refresh(0);
                    },
            ),
        ],
      ),
      const SizedBox(height: 10),
      if (tab == _CommerceTab.orders)
        DropdownButtonFormField<String>(
          initialValue: status ?? '',
          decoration: const InputDecoration(labelText: 'Trạng thái đơn'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Tất cả')),
            for (final entry in _statuses.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: busy
              ? null
              : (value) {
                  status = value == '' ? null : value;
                  refresh(0);
                },
        ),
      if (busy) const LinearProgressIndicator(),
      if (error != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      LearningLoad(
        future: data,
        retry: refresh,
        builder: (result) {
          final rows = jsonItems(result['items']);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (rows.isEmpty) const Text('Chưa có dữ liệu.'),
              for (final row in rows)
                switch (tab) {
                  _CommerceTab.products => Card(
                    child: ListTile(
                      title: Text(row['name'] as String),
                      subtitle: Text(
                        '${row['active'] == true ? 'Đang bật' : 'Đã tắt'} · ${moneyMinor(row['priceMinor'] as int, row['currency'] as String)}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Sửa sản phẩm',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: busy ? null : () => edit(row),
                      ),
                    ),
                  ),
                  _CommerceTab.orders => Card(
                    child: ExpansionTile(
                      title: Text(row['productName'] as String),
                      subtitle: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SeoulPill(
                            _statuses[row['status']] ?? '',
                            status: row['status'] as String?,
                          ),
                          Text(
                            moneyMinor(
                              row['amountMinor'] as int,
                              row['currency'] as String,
                            ),
                          ),
                          if (row['provider'] == 'FAKE_DEMO')
                            const Text('Mô phỏng'),
                        ],
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SelectableText('Mã đơn ${row['id']}'),
                        SelectableText('Học viên ${row['userId']}'),
                        Text('Cập nhật ${row['updatedAt']}'),
                        if (row['provider'] == 'FAKE_DEMO' &&
                            row['status'] == 'PAID')
                          OutlinedButton(
                            onPressed: busy ? null : () => refund(row),
                            child: const Text('Hoàn tiền mô phỏng'),
                          ),
                        if (row['provider'] == 'VNPAY_SANDBOX' &&
                            ['PENDING', 'PAID'].contains(row['status']))
                          OutlinedButton(
                            onPressed: busy ? null : () => reconcile(row),
                            child: const Text('Đối soát VNPay Sandbox'),
                          ),
                      ],
                    ),
                  ),
                  _CommerceTab.revenue => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${row['provider'] == 'FAKE_DEMO'
                                ? 'Giao dịch mô phỏng'
                                : row['provider'] == 'VNPAY_SANDBOX'
                                ? 'VNPay Sandbox'
                                : row['provider']} · ${row['currency']}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          for (final (field, label) in const [
                            ('grossMinor', 'Tổng đã thu'),
                            ('refundedMinor', 'Đã hoàn'),
                            ('netMinor', 'Doanh thu ròng'),
                          ])
                            Text(
                              '$label ${moneyMinor(row[field] as int, row['currency'] as String)}',
                            ),
                          const SizedBox(height: 6),
                          Text(
                            '${row['paidCount']} đơn đã thanh toán · ${row['refundedCount']} đã hoàn · ${row['pendingCount']} đang chờ',
                          ),
                        ],
                      ),
                    ),
                  ),
                },
              if (tab != _CommerceTab.revenue)
                learningPager(
                  page,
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

class _ProductEditor extends StatefulWidget {
  const _ProductEditor({
    required this.product,
    required this.decks,
    required this.save,
  });
  final Json? product;
  final List<Json> decks;
  final Future<void> Function(Json data) save;
  @override
  State<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<_ProductEditor> {
  late final name = TextEditingController(
    text: widget.product?['name'] as String?,
  );
  late final price = TextEditingController(
    text: widget.product?['priceMinor']?.toString(),
  );
  late final currency = TextEditingController(
    text: widget.product?['currency'] as String? ?? 'VND',
  );
  late final mapping = TextEditingController(
    text: widget.product?['providerProductId'] as String?,
  );
  late String? deck = widget.product?['deckId'] as String?;
  late bool active = widget.product?['active'] as bool? ?? true;

  @override
  void dispose() {
    for (final field in [name, price, currency, mapping]) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LearningDialog(
    title: widget.product == null ? 'Tạo sản phẩm' : 'Sửa sản phẩm',
    fields: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (widget.product == null)
          DropdownButtonFormField<String>(
            initialValue: deck,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Bộ thẻ trả phí'),
            items: [
              for (final row in widget.decks)
                DropdownMenuItem(
                  value: row['id'] as String,
                  child: Text(row['title'] as String),
                ),
            ],
            onChanged: (value) {
              deck = value;
              if (name.text.trim().isEmpty && value != null) {
                name.text =
                    widget.decks.firstWhere(
                          (item) => item['id'] == value,
                        )['title']
                        as String;
              }
            },
          ),
        learningInput('Tên sản phẩm', name, required: true, maxLength: 120),
        learningInput(
          'Giá theo đơn vị nhỏ nhất của tiền tệ',
          price,
          required: true,
          maxLength: 9,
        ),
        learningInput('Mã tiền tệ ISO', currency, required: true, maxLength: 3),
        learningInput(
          'Mã sản phẩm của cổng thanh toán',
          mapping,
          maxLength: 120,
        ),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: active,
          onChanged: (value) => setState(() => active = value),
          title: const Text('Mở bán'),
        ),
      ],
    ),
    save: () async {
      final amount = int.tryParse(price.text.trim());
      if (deck == null || amount == null || amount < 1) {
        throw ClientFailure(
          'Chọn bộ thẻ và nhập giá là số nguyên dương. Với VND, nhập số đồng.',
        );
      }
      await widget.save({
        'deckId': deck,
        'name': name.text.trim(),
        'priceMinor': amount,
        'currency': currency.text.trim().toUpperCase(),
        'active': active,
        'providerProductId': mapping.text.trim(),
        if (widget.product != null) 'version': widget.product!['version'],
      });
      return true;
    },
  );
}
