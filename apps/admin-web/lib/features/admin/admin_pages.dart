import 'package:flutter/material.dart';
import 'package:platform_client/platform_client.dart';

const _roles = {
  'USER': 'Học viên',
  'CONTENT_MANAGER': 'Biên soạn',
  'ADMIN': 'Quản trị',
};
const _statuses = {'ACTIVE': 'Đang hoạt động', 'SUSPENDED': 'Tạm khóa'};
const _pageSize = 20;

class UserDirectory extends StatefulWidget {
  const UserDirectory({required this.session, super.key});

  final SessionController session;

  @override
  State<UserDirectory> createState() => _UserDirectoryState();
}

class _UserDirectoryState extends State<UserDirectory> {
  final _search = TextEditingController();
  int _page = 0;
  late Future<_Result<ManagedAccount>> _data = _load();

  Future<_Result<ManagedAccount>> _load() async {
    final data = await widget.session.api.get(
      '/api/v1/admin/users',
      query: {'page': _page, 'size': _pageSize, 'q': _search.text.trim()},
    );
    return _Result.fromJson(data, ManagedAccount.fromJson);
  }

  void _go(int page) => setState(() {
    _page = page;
    _data = _load();
  });

  Future<void> _change(ManagedAccount account) async {
    final revised = await showDialog<({String role, String status})>(
      context: context,
      builder: (context) => _AccessDialog(account: account),
    );
    if (revised == null || !mounted) return;
    try {
      await widget.session.api.patch('/api/v1/admin/users/${account.id}', {
        'role': revised.role,
        'status': revised.status,
      });
      if (!mounted) return;
      _go(_page);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã cập nhật quyền tài khoản.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(ClientFailure.messageFor(error))));
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PageLayout(
    title: 'Tài khoản',
    children: [
      TextField(
        controller: _search,
        onSubmitted: (_) => _go(0),
        decoration: InputDecoration(
          labelText: 'Tìm theo tên hoặc email',
          suffixIcon: IconButton(
            tooltip: 'Tìm',
            onPressed: () => _go(0),
            icon: const Icon(Icons.search),
          ),
        ),
      ),
      const SizedBox(height: 14),
      _ResultsView(
        data: _data,
        page: _page,
        empty: 'Không tìm thấy tài khoản.',
        onPage: _go,
        item: (item) {
          final action = item.id == widget.session.profile?['id']
              ? const Text('Bạn')
              : IconButton(
                  tooltip: 'Sửa quyền ${item.email ?? item.id}',
                  onPressed: () => _change(item),
                  icon: const Icon(Icons.edit_outlined),
                );
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final identity = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayName ?? item.email ?? item.id,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (item.displayName != null && item.email != null)
                      Text(
                        item.email!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                );
                final role = SeoulPill(_roles[item.role] ?? item.role);
                final status = SeoulPill(
                  _statuses[item.status] ?? item.status,
                  status: item.status,
                );
                return constraints.maxWidth >= 600
                    ? Row(
                        children: [
                          Expanded(flex: 5, child: identity),
                          Expanded(
                            flex: 2,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: role,
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: status,
                            ),
                          ),
                          action,
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                identity,
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [role, status],
                                ),
                              ],
                            ),
                          ),
                          action,
                        ],
                      );
              },
            ),
          );
        },
      ),
    ],
  );
}

class ManagedAccount {
  ManagedAccount.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      email = json['email'] as String?,
      displayName = json['displayName'] as String?,
      role = json['role'] as String,
      status = json['status'] as String;

  final String id;
  final String? email;
  final String? displayName;
  final String role;
  final String status;
}

class _AccessDialog extends StatefulWidget {
  const _AccessDialog({required this.account});

  final ManagedAccount account;

  @override
  State<_AccessDialog> createState() => _AccessDialogState();
}

class _AccessDialogState extends State<_AccessDialog> {
  late String _role = widget.account.role;
  late String _status = widget.account.status;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Cập nhật quyền tài khoản'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.account.email != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(widget.account.email!),
          ),
        DropdownButtonFormField(
          initialValue: _role,
          decoration: const InputDecoration(labelText: 'Vai trò'),
          items: _roles.entries
              .map(
                (item) =>
                    DropdownMenuItem(value: item.key, child: Text(item.value)),
              )
              .toList(),
          onChanged: (value) => setState(() => _role = value ?? _role),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField(
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Trạng thái'),
          items: _statuses.entries
              .map(
                (item) =>
                    DropdownMenuItem(value: item.key, child: Text(item.value)),
              )
              .toList(),
          onChanged: (value) => setState(() => _status = value ?? _status),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () =>
            Navigator.of(context).pop((role: _role, status: _status)),
        child: const Text('Lưu thay đổi'),
      ),
    ],
  );
}

class AuditDirectory extends StatefulWidget {
  const AuditDirectory({required this.session, super.key});

  final SessionController session;

  @override
  State<AuditDirectory> createState() => _AuditDirectoryState();
}

class _AuditDirectoryState extends State<AuditDirectory> {
  int _page = 0;
  late Future<_Result<AuditEvent>> _data = _load();

  Future<_Result<AuditEvent>> _load() async {
    final data = await widget.session.api.get(
      '/api/v1/admin/audit',
      query: {'page': _page, 'size': _pageSize},
    );
    return _Result.fromJson(data, AuditEvent.fromJson);
  }

  void _go(int page) => setState(() {
    _page = page;
    _data = _load();
  });

  @override
  Widget build(BuildContext context) => _PageLayout(
    title: 'Nhật ký quản trị',
    children: [
      _ResultsView(
        data: _data,
        page: _page,
        empty: 'Chưa có hoạt động quản trị.',
        onPage: _go,
        item: (event) {
          final date = event.occurredAt.toLocal();
          final dateLabel = MaterialLocalizations.of(
            context,
          ).formatShortDate(date);
          final timeLabel = MaterialLocalizations.of(
            context,
          ).formatTimeOfDay(TimeOfDay.fromDateTime(date));
          final status = event.status;
          final previousStatus = event.previousStatus;
          final role = event.role;
          final publicationStatus = status == null
              ? null
              : publicationLabels[status] ?? status;
          final entity = switch (event.entityType) {
            'USER' => 'Tài khoản',
            'WORD' => 'Từ vựng',
            'DECK' => 'Bộ thẻ',
            'GRAMMAR' => 'Ngữ pháp',
            'EXERCISE' => 'Bài tập',
            'STORY' => 'Truyện',
            'TOPIK' => 'Đề TOPIK',
            'PRODUCT' => 'Sản phẩm',
            'ORDER' => 'Đơn hàng',
            _ => event.entityType,
          };
          return ListTile(
            leading: const Icon(Icons.history),
            title: Text(switch (event.action) {
              'BOOTSTRAP_ADMIN' => 'Cấp quản trị đầu tiên',
              'PROVISION_TEST_ADMIN' => 'Cấp quyền quản trị thử',
              'CHANGE_USER_ACCESS' => 'Thay đổi quyền tài khoản',
              'CHANGE_PUBLICATION' => 'Đổi trạng thái xuất bản',
              'CREATE_PRODUCT' => 'Tạo sản phẩm',
              'UPDATE_PRODUCT' => 'Cập nhật sản phẩm',
              'REFUND_MOCK_ORDER' => 'Hoàn tiền mô phỏng',
              _ => event.action,
            }),
            subtitle: Text(
              [
                '$dateLabel · $timeLabel',
                'Người thực hiện ${event.actorId}',
                '$entity ${event.entityId}',
                if (event.entityType == 'USER') ...[
                  if (role != null) _roles[role] ?? role,
                  if (status != null) _statuses[status] ?? status,
                ] else if (publicationStatus != null)
                  previousStatus == null
                      ? publicationStatus
                      : '${publicationLabels[previousStatus] ?? previousStatus} → $publicationStatus',
              ].join('\n'),
            ),
            isThreeLine: true,
          );
        },
      ),
    ],
  );
}

class AuditEvent {
  AuditEvent.fromJson(Map<String, dynamic> json)
    : action = json['action'] as String,
      actorId = json['actorId'] as String,
      entityType = json['entityType'] as String,
      entityId = json['entityId'] as String,
      role = json['role'] as String?,
      previousStatus = json['previousStatus'] as String?,
      status = json['status'] as String?,
      occurredAt = DateTime.parse(json['occurredAt'] as String);

  final String action;
  final String actorId;
  final String entityType;
  final String entityId;
  final String? role;
  final String? previousStatus;
  final String? status;
  final DateTime occurredAt;
}

class _Result<T> {
  _Result.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) decode,
  ) : items = (json['items'] as List)
          .cast<Map<String, dynamic>>()
          .map(decode)
          .toList(),
      total = json['total'] as int;

  final List<T> items;
  final int total;
}

class _ResultsView<T> extends StatelessWidget {
  const _ResultsView({
    required this.data,
    required this.page,
    required this.empty,
    required this.onPage,
    required this.item,
  });

  final Future<_Result<T>> data;
  final int page;
  final String empty;
  final ValueChanged<int> onPage;
  final Widget Function(T) item;

  @override
  Widget build(BuildContext context) => FutureBuilder<_Result<T>>(
    future: data,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: CircularProgressIndicator(),
          ),
        );
      }
      if (snapshot.hasError) {
        return Column(
          children: [
            Text(ClientFailure.messageFor(snapshot.error!)),
            TextButton(
              onPressed: () => onPage(page),
              child: const Text('Thử lại'),
            ),
          ],
        );
      }
      final result = snapshot.data!;
      return Column(
        children: [
          if (result.items.isEmpty)
            Text(empty)
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < result.items.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    item(result.items[i]),
                  ],
                ],
              ),
            ),
          if (result.total > _pageSize || page > 0)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Trang trước',
                  onPressed: page > 0 ? () => onPage(page - 1) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('Trang ${page + 1}'),
                IconButton(
                  tooltip: 'Trang sau',
                  onPressed: (page + 1) * _pageSize < result.total
                      ? () => onPage(page + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      );
    },
  );
}

class _PageLayout extends StatelessWidget {
  const _PageLayout({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1080),
      child: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 18),
          ...children,
        ],
      ),
    ),
  );
}
