import 'package:flutter/material.dart';

enum NotificationType { approved, rejected, comment, schedule }

class AppNotificationItem {
  final String id;
  final String title;
  final String subtitle;
  final NotificationType type;
  final String? targetSessionId;
  bool isRead;

  AppNotificationItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.type,
    this.targetSessionId,
    this.isRead = false,
  });

  /// Dari JSON GET /notifikasi: { id, tipe, judul, isi, sesi_id, dibaca }
  factory AppNotificationItem.fromApi(Map<String, dynamic> j) {
    final NotificationType type;
    switch (j['tipe']) {
      case 'approved':
        type = NotificationType.approved;
        break;
      case 'rejected':
        type = NotificationType.rejected;
        break;
      case 'comment':
        type = NotificationType.comment;
        break;
      default:
        type = NotificationType.schedule;
    }
    return AppNotificationItem(
      id: j['id'].toString(),
      title: j['judul'] as String,
      subtitle: j['isi'] as String,
      type: type,
      targetSessionId: j['sesi_id']?.toString(),
      isRead: j['dibaca'] == true,
    );
  }
}

class NotificationsPage extends StatefulWidget {
  final List<AppNotificationItem> notifications;
  final ValueChanged<String>? onOpenSessionById;
  final ValueChanged<String>? onMarkRead; // satu notifikasi dibuka
  final VoidCallback? onMarkAllRead; // tombol "Baca semua"

  const NotificationsPage({
    super.key,
    required this.notifications,
    this.onOpenSessionById,
    this.onMarkRead,
    this.onMarkAllRead,
  });

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  IconData _iconFor(NotificationType type) {
    switch (type) {
      case NotificationType.approved:
        return Icons.check_circle_outline;
      case NotificationType.rejected:
        return Icons.cancel_outlined;
      case NotificationType.comment:
        return Icons.chat_bubble_outline;
      case NotificationType.schedule:
        return Icons.event_available_outlined;
    }
  }

  Color _colorFor(NotificationType type) {
    switch (type) {
      case NotificationType.approved:
        return Colors.green.shade700;
      case NotificationType.rejected:
        return Colors.red.shade700;
      case NotificationType.comment:
        return const Color(0xFF1565C0);
      case NotificationType.schedule:
        return Colors.orange.shade800;
    }
  }

  void _markAllAsRead() {
    setState(() {
      for (final item in widget.notifications) {
        item.isRead = true;
      }
    });
    widget.onMarkAllRead?.call();
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = widget.notifications.where((n) => !n.isRead).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifikasi'),
        actions: [
          if (unreadCount > 0)
            TextButton(
              onPressed: _markAllAsRead,
              child: const Text('Baca semua'),
            ),
        ],
      ),
      body: widget.notifications.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Belum ada notifikasi aktivitas.',
                  style: TextStyle(color: Colors.grey[600]),
                ),
              ),
            )
          : ListView.separated(
              itemCount: widget.notifications.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = widget.notifications[index];
                final iconColor = _colorFor(item.type);

                return ListTile(
                  tileColor: item.isRead
                      ? null
                      : const Color(0xFF1565C0).withValues(alpha: 0.06),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: iconColor.withValues(alpha: 0.12),
                    child: Icon(_iconFor(item.type), color: iconColor, size: 20),
                  ),
                  title: Text(
                    item.title,
                    style: TextStyle(
                      fontWeight:
                          item.isRead ? FontWeight.normal : FontWeight.w600,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      item.subtitle,
                      style: TextStyle(color: Colors.grey[700], fontSize: 13),
                    ),
                  ),
                  trailing: item.isRead
                      ? null
                      : Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF1565C0),
                            shape: BoxShape.circle,
                          ),
                        ),
                  onTap: () {
                    setState(() => item.isRead = true);
                    widget.onMarkRead?.call(item.id);
                    if (item.targetSessionId != null &&
                        widget.onOpenSessionById != null) {
                      widget.onOpenSessionById!(item.targetSessionId!);
                    }
                  },
                );
              },
            ),
    );
  }
}