import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/theme_x.dart';
import '../../core/widgets/app_widgets.dart';
import '../../data/models/job.dart';
import '../shared/page_scaffold.dart';
import 'job_form_dialog.dart';
import 'jobs_controller.dart';

class JobsScreen extends ConsumerWidget {
  const JobsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobsState = ref.watch(jobsControllerProvider);
    final jobs = jobsState.jobs;

    return PageScaffold(
      title: 'Jobs',
      subtitle: "Roles you're hiring for — tracked on this device",
      actions: [
        AppGradientButton(
          onPressed: () => _showAddJobDialog(context, ref),
          icon: Icons.add,
          label: 'New job',
        ),
      ],
      scrollableBody: true,
      body: Column(
        children: [
          for (final job in jobs) ...[
            _JobCard(job: job),
            const SizedBox(height: AppSpacing.md),
          ],
        ],
      ),
    );
  }

  Future<void> _showAddJobDialog(BuildContext context, WidgetRef ref) async {
    final result = await showJobFormDialog(context);
    if (result == null) return;
    await ref
        .read(jobsControllerProvider.notifier)
        .addJob(
          title: result.title,
          company: result.company,
          description: result.description,
          requiredSkills: result.requiredSkills,
          location: result.location,
          employmentType: result.employmentType,
        );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({required this.job});

  final JobRole job;

  @override
  Widget build(BuildContext context) {
    final isOpen = job.status == 'Open';

    return Material(
      color: Colors.transparent,
      borderRadius: AppRadius.cardXl,
      child: InkWell(
        onTap: () => context.push('/job/${job.id}'),
        borderRadius: AppRadius.cardXl,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: isOpen
                ? context.colors.brandSubtle
                : context.colors.surfaceSubtle,
            borderRadius: AppRadius.cardXl,
            border: Border.all(color: context.colors.border, width: 1),
            boxShadow: AppShadow.soft(
              isOpen ? AppPalette.oceanTeal : AppPalette.midnightNavy,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      job.title,
                      style: context.text.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isOpen
                          ? AppPalette.oceanTeal
                          : AppPalette.midnightNavy,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      job.status,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${job.company} · ${job.location} (${job.employmentType})',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.textMuted,
                ),
              ),
              if (job.requiredSkills.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final skill in job.requiredSkills.take(4))
                      AppPill(
                        label: skill,
                        color: context.colors.brand,
                        background: context.colors.brandSubtle,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              _PipelineSummary(job: job),
            ],
          ),
        ),
      ),
    );
  }
}

class _PipelineSummary extends StatelessWidget {
  const _PipelineSummary({required this.job});

  final JobRole job;

  @override
  Widget build(BuildContext context) {
    final stages = [
      (job.shortlisted, AppPalette.oceanTeal, 'shortlisted'),
      (job.contacted, AppPalette.indigo500, 'contacted'),
      (job.interviewing, AppPalette.warmGold, 'interviewing'),
      (job.offer, AppPalette.vibrantAmber, 'offer'),
      (job.placed, AppPalette.privacyEmerald, 'placed'),
      (job.rejected, AppPalette.red500, 'rejected'),
    ];
    final active = stages.where((s) => s.$1 > 0).toList();

    if (active.isEmpty) {
      return Text(
        'No candidates in pipeline yet',
        style: context.text.labelSmall?.copyWith(
          color: context.colors.textMuted,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 6,
            child: Row(
              children: [
                for (final s in active)
                  Expanded(flex: s.$1, child: Container(color: s.$2)),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            for (final s in active)
              _StageDot(color: s.$2, label: '${s.$1} ${s.$3}'),
          ],
        ),
      ],
    );
  }
}

class _StageDot extends StatelessWidget {
  const _StageDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: context.text.labelSmall?.copyWith(
            color: context.colors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
