import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/session.dart';
import '../widgets/campus_design.dart';

typedef CampusNotificationLoader = Future<List<Map<String, dynamic>>> Function({
  required String receiverId,
  required bool unreadOnly,
});

/// Read-only notification inbox backed by the existing authenticated API.
/// No local or server read status is changed simply by displaying a message.
class CampusNotificationsScreen extends StatefulWidget {
  const CampusNotificationsScreen({
    super.key,
    required this.isArabic,
    required this.receiverId,
    this.loadNotifications,
    this.receiverRole,
  });

  final bool isArabic;
  final String receiverId;
  final CampusNotificationLoader? loadNotifications;
  final String? receiverRole;

  @override
  State<CampusNotificationsScreen> createState() => _CampusNotificationsScreenState();
}

class _CampusNotificationsScreenState extends State<CampusNotificationsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _failed = false;
  static bool _unreadOnly = false;
  int _request = 0;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool _unread(Map<String, dynamic> row) =>
      (row['IsRead'] ?? row['isRead']) == false;

  DateTime? _date(Map<String, dynamic> row) =>
      DateTime.tryParse((row['CreatedAt'] ?? row['createdAt'] ?? '').toString());

  Future<void> _load() async {
    final request = ++_request;
    setState(() { _loading = true; _failed = false; });
    try {
      final CampusNotificationLoader loader = widget.loadNotifications ?? ApiService.getNotifications;
      final result = await loader(receiverId: widget.receiverId, unreadOnly: false);
      final rows = result.where((row) {
        final receiver = row['ReceiverID'] ?? row['receiverId'];
        final role = (row['ReceiverRole'] ?? row['receiverRole'] ?? '').toString().trim().toLowerCase();
        return (receiver == null || receiver.toString() == widget.receiverId ||
            (widget.receiverRole == 'supervisor' && receiver == 'SUPERVISOR')) &&
          (widget.receiverRole == null || role.isEmpty ||
            role == widget.receiverRole || (widget.receiverRole == 'technician' && role == 'worker'));
      }).toList();
      rows.sort((a, b) {
        final dateA = _date(a);
        final dateB = _date(b);
        if (dateA == null) return dateB == null ? 0 : 1;
        if (dateB == null) return -1;
        return dateB.compareTo(dateA);
      });
      if (!mounted || _request != request) return;
      setState(() { _rows = rows; _loading = false; });
    } catch (_) {
      if (!mounted || _request != request) return;
      setState(() { _loading = false; _failed = true; _rows = []; });
    }
  }

  Future<void> _markRead(Map<String, dynamic> row) async {
    final id = row['NotificationID'] ?? row['id'];
    // SOS يُغلق من زر تأكيد الاستلام في لوحة المشرف، لا من هنا.
    if (id == null || !_unread(row) || row['NotificationType'] == 'SOS') return;
    try {
      await api.request('PATCH', '/notifications/$id/read');
      if (mounted) setState(() => row['IsRead'] = true);
    } catch (_) {
      // يبقى غير مقروء، ويمكن الضغط عليه مرة أخرى.
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _unreadOnly ? _rows.where(_unread).toList() : _rows;
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: campusBg,
        appBar: campusAppBar(context,
          title: t('الإشعارات', 'Notifications'),
          isArabic: widget.isArabic, illustrated: true),
        body: RefreshIndicator(
          onRefresh: _load, color: campusGreen,
          child: CampusPageScroll(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Center(child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CampusCard(
                      padding: EdgeInsets.zero,
                      child: SwitchListTile(
                        key: const ValueKey('notifications_unread_only'),
                        title: Text(t('غير المقروءة فقط', 'Unread only')),
                        value: _unreadOnly,
                        onChanged: (value) => setState(() => _unreadOnly = value),
                        activeThumbColor: campusGreen,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_loading)
                      const Center(child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(color: campusGreen)))
                    else if (_failed)
                      CampusCard(child: Column(children: [
                        Text(t('تعذّر تحميل الإشعارات.', 'Could not load notifications.')),
                        TextButton(onPressed: _load, child: Text(t('إعادة المحاولة', 'Retry'))),
                      ]))
                    else if (rows.isEmpty)
                      CampusCard(child: Column(children: [
                        const Icon(Icons.notifications_none_rounded, size: 34, color: campusGreen),
                        const SizedBox(height: 8),
                        Text(t('لا توجد إشعارات هنا.', 'No notifications here.')),
                      ]))
                    else
                      for (final row in rows) Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: GestureDetector(
                          onTap: () => _markRead(row),
                          child: CampusCard(
                          color: _unread(row) ? const Color(0xFFF0FAF3) : Colors.white,
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Icon(_unread(row) ? Icons.notifications_active : Icons.notifications_none,
                              size: 25, color: campusGreen),
                            const SizedBox(width: 10),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text((row['Title'] ?? row['title'] ?? t('إشعار', 'Notification')).toString(),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: campusDark)),
                              const SizedBox(height: 5),
                              Text(row['NotificationType'] == 'SOS'
                                  ? t('نداء طوارئ. افتح لوحة المشرف للتفاصيل.', 'Emergency alert. See the dashboard.')
                                  : (row['MessageContent'] ?? row['messageContent'] ?? row['message'] ?? '').toString(),
                                style: const TextStyle(color: campusMuted, fontSize: 13)),
                              if (_date(row) != null) ...[
                                const SizedBox(height: 6),
                                Text(MaterialLocalizations.of(context).formatCompactDate(_date(row)!.toLocal()),
                                  style: const TextStyle(color: campusMuted, fontSize: 11)),
                              ],
                            ])),
                            if (_unread(row)) Container(
                              width: 8, height: 8,
                              decoration: const BoxDecoration(color: campusGreen, shape: BoxShape.circle),
                            ),
                          ]),
                        )),
                      ),
                  ],
                ),
              ),
            )),
          ),
        ),
      ),
    );
  }
}

/// Small foreground-only unread indicator. Reads the existing inbox and does
/// not claim to register push notifications or create server-side messages.
class CampusNotificationBell extends StatefulWidget {
  const CampusNotificationBell({
    super.key, required this.receiverId, required this.receiverRole,
    required this.label, required this.onOpen, this.compact = false, this.color,
  });
  final Color? color;
  final String receiverId;
  final String receiverRole;
  final String label;
  final Future<void> Function() onOpen;
  final bool compact;

  @override
  State<CampusNotificationBell> createState() => _CampusNotificationBellState();
}

class _CampusNotificationBellState extends State<CampusNotificationBell>
    with WidgetsBindingObserver {
  Timer? _poll;
  bool _busy = false;
  int _unread = 0;

  bool get _canRead => widget.receiverId.isNotEmpty &&
      activeUser?.id == widget.receiverId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  void _start() {
    _poll?.cancel();
    if (!_canRead) return;
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 45), (_) => _refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
    } else {
      _poll?.cancel();
    }
  }

  @override
  void didUpdateWidget(covariant CampusNotificationBell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.receiverId != widget.receiverId || oldWidget.receiverRole != widget.receiverRole) {
      _unread = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _start();
      });
    }
  }

  Future<void> _refresh() async {
    if (!mounted || !_canRead || _busy || ModalRoute.of(context)?.isCurrent == false) return;
    _busy = true;
    final receiverId = widget.receiverId;
    final receiverRole = widget.receiverRole;
    try {
      final rows = await ApiService.getNotifications(receiverId: receiverId, unreadOnly: true);
      final count = rows.where((row) {
        final receiver = row['ReceiverID'] ?? row['receiverId'];
        final role = (row['ReceiverRole'] ?? row['receiverRole'] ?? '').toString().trim().toLowerCase();
        final unread = (row['IsRead'] ?? row['isRead']) == false;
        return unread && (receiver == null || receiver.toString() == receiverId ||
                (receiverRole == 'supervisor' && receiver == 'SUPERVISOR')) &&
            (role.isEmpty || role == receiverRole || (receiverRole == 'technician' && role == 'worker'));
      }).length;
      if (mounted && _canRead && widget.receiverId == receiverId && widget.receiverRole == receiverRole) {
        setState(() => _unread = count);
      }
    } catch (_) {
      // Inbox failures are shown only in the inbox, not as distracting errors
      // on every background refresh of the dashboard.
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: widget.label,
    color: widget.color,
    constraints: widget.compact ? const BoxConstraints(minWidth: 36, minHeight: 44) : null,
    padding: widget.compact ? const EdgeInsets.symmetric(horizontal: 5) : null,
    iconSize: widget.compact ? 21 : 24,
    onPressed: widget.receiverId.isEmpty ? null : () async {
      await widget.onOpen();
      if (mounted) await _refresh();
    },
    icon: Badge(
      isLabelVisible: _unread > 0,
      label: Text(_unread > 99 ? '99+' : '$_unread'),
      child: const Icon(Icons.notifications_none_rounded),
    ),
  );
}
