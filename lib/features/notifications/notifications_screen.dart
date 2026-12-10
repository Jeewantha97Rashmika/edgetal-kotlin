import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/theme_x.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_widgets.dart';
import '../shared/page_scaffold.dart';
import 'notifications_controller.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(notificationsProvider);
    final repo = ref.watch(resumeRepositoryProvider);

    Future<void> refresh() async {
      ref.invalidate(notificationsProvider);
    }

    return PageScaffold(
      title: 'Notifications',
      subtitle: 'Import activity and pipeline reminders',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => context.pop(),
        icon: const Icon(Icons.arrow_back),
      ),
      actions: [
        IconButton(
          tooltip: 'Mark all read',
          onPressed: () async {
            await repo.markAllNotificationsRead();
            await refresh();
          },
          icon: const Icon(Icons.done_all_outlined),
        ),
      ],
      body: itemsAsync.when(
        loading: () => const Center(child: LoadingDots()),
        error: (e, _) => EmptyState(
          icon: Icons.error_outline,
          title: 'Could not load notifications',
          message: e.toString(),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_none_outlined,
              title: 'All caught up',
              message:
                  'Import results, duplicate alerts, and pipeline reminders show up here.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, i) {
              final item = items[i];
              final tile = StaggeredEntrance(
                index: i,
                child: _NotificationTile(
                  item: item,
                  onTap: () async {
                    if (item.persistedId != null) {
                      await repo.markNotificationRead(item.persistedId!);
                      await refresh();
                    }
                    if (item.route != null && context.mounted) {
                      context.push(item.route!);
                    }
                  },
                ),
              );
              if (item.persistedId == null) return tile;
              return Dismissible(
                key: ValueKey(item.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  child: Icon(Icons.delete_outline, color: context.scheme.error),
                ),
                onDismissed: (_) async {
                  await repo.deleteNotification(item.persistedId!);
                  await refresh();
                },
                child: tile,
              );
            },
          );
        },
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.onTap});

  final NotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.colors.brandSubtle,
              borderRadius: AppRadius.field,
            ),
            child: Icon(item.icon, size: 18, color: context.colors.brand),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.textPrimary,
                    fontWeight: item.read ? FontWeight.w500 : FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(item.body, style: context.text.labelSmall),
                const SizedBox(height: 4),
                Text(
                  formatRelative(item.timestamp),
                  style: context.text.labelSmall
                      ?.copyWith(color: context.colors.textMuted),
                ),
              ],
            ),
          ),
          if (!item.read)
            Container(
              margin: const EdgeInsets.only(left: AppSpacing.sm, top: 4),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: context.colors.brand,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }
}
