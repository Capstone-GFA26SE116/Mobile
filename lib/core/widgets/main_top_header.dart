import 'package:flutter/material.dart';

import '../services/storage_service.dart';
import '../../features/assistant/screens/assistant_screen.dart';
import '../../features/notifications/screens/notifications_screen.dart';
import '../../features/notifications/logic/notification_controller.dart';
import '../../features/profile/screens/profile_screen.dart';

class MainTopHeader extends StatelessWidget implements PreferredSizeWidget {
  const MainTopHeader({super.key, required this.title});
  final String title;
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  @override
  Widget build(BuildContext context) {
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    final notifications = NotificationController();
    return AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: 16,
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: 'Voice assistant',
          icon: const Icon(Icons.record_voice_over_outlined),
          onPressed: () => open(const AssistantScreen()),
        ),
        ListenableBuilder(
          listenable: notifications,
          builder: (_, __) => IconButton(
            tooltip: 'Notifications',
            icon: Badge.count(
              count: notifications.unreadCount,
              isLabelVisible: notifications.unreadCount > 0,
              child: const Icon(Icons.notifications_outlined),
            ),
            onPressed: () => open(const NotificationsScreen()),
          ),
        ),
        IconButton(
          tooltip: 'Profile',
          icon: const _ProfileAvatar(),
          onPressed: () => open(const ProfileScreen()),
        ),
      ],
    );
  }
}

class _ProfileAvatar extends StatefulWidget {
  const _ProfileAvatar();
  @override
  State<_ProfileAvatar> createState() => _AvatarState();
}

class _AvatarState extends State<_ProfileAvatar> {
  late final name = StorageService().getFullName();
  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: name,
    builder: (_, s) {
      final initials = (s.data ?? '')
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .take(2)
          .map((w) => w.characters.first.toUpperCase())
          .join();
      return CircleAvatar(
        radius: 15,
        child: initials.isEmpty
            ? const Icon(Icons.person_outline, size: 18)
            : Text(initials, style: Theme.of(context).textTheme.labelSmall),
      );
    },
  );
}
