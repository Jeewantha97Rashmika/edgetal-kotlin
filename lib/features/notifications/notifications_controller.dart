import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/models/app_notification.dart';
import '../jobs/jobs_controller.dart';

/// How long a candidate can sit in a non-terminal pipeline stage before it's
/// surfaced as a reminder.
const staleStageThreshold = Duration(days: 7);

/// One row in the notification feed — either backed by a persisted
/// [AppNotification] (import results, duplicate alerts; dismissible, has a
/// read state) or derived live from the job pipeline (stale-stage reminders;
/// disappears on its own once the candidate moves, so it's never dismissed).
class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.icon,
    required this.title,
    required this.body,
    required this.timestamp,
    required this.read,
    this.route,
    this.persistedId,
  });

  final String id;
  final IconData icon;
  final String title;
  final String body;
  final int timestamp;
  final bool read;
  final String? route;

  /// Non-null when this row can be marked read / deleted via the repository.
  final int? persistedId;
}

final notificationsProvider = FutureProvider<List<NotificationItem>>((ref) async {
  final repo = ref.watch(resumeRepositoryProvider);
  final jobsState = ref.watch(jobsControllerProvider);

  final persisted = await repo.getNotifications();
  final items = <NotificationItem>[
    for (final n in persisted)
      NotificationItem(
        id: 'n-${n.id}',
        icon: n.type == 'duplicate'
            ? Icons.content_copy_outlined
            : Icons.cloud_done_outlined,
        title: n.title,
        body: n.body,
        timestamp: n.createdAt,
        read: n.read,
        route: n.route,
        persistedId: n.id,
      ),
  ];

  final now = DateTime.now();
  for (final link in jobsState.links) {
    if (link.stage == 'Placed' || link.stage == 'Rejected') continue;
    final age = now.difference(link.updatedAt);
    if (age < staleStageThreshold) continue;
    final jobMatches = jobsState.jobs.where((j) => j.id == link.jobId);
    if (jobMatches.isEmpty) continue;
    final job = jobMatches.first;
    items.add(NotificationItem(
      id: 'stage-${link.jobId}-${link.candidateId}',
      icon: Icons.hourglass_bottom_outlined,
      title: 'Stuck in ${link.stage}',
      body: '${job.title} at ${job.company} — ${age.inDays}d in this stage',
      timestamp: link.updatedAt.millisecondsSinceEpoch,
      read: false,
      route: '/job/${link.jobId}',
    ));
  }

  items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
  return items;
});

final unreadNotificationCountProvider = Provider<int>((ref) {
  return ref
          .watch(notificationsProvider)
          .valueOrNull
          ?.where((n) => !n.read)
          .length ??
      0;
});
