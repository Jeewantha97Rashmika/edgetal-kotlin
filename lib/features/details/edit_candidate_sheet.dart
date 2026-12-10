import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/theme/theme_x.dart';
import '../../data/models/resume.dart';
import 'details_controller.dart';

/// Lets a recruiter correct an imported candidate's details in place —
/// everything stays editable even after the CSV/folder import that created it.
Future<void> showEditCandidateSheet(
  BuildContext context,
  WidgetRef ref,
  Resume resume,
) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (sheetContext) => _EditCandidateSheet(resume: resume, ref: ref),
  );
}

class _EditCandidateSheet extends StatefulWidget {
  const _EditCandidateSheet({required this.resume, required this.ref});
  final Resume resume;
  final WidgetRef ref;

  @override
  State<_EditCandidateSheet> createState() => _EditCandidateSheetState();
}

class _EditCandidateSheetState extends State<_EditCandidateSheet> {
  late final _fullName = TextEditingController(text: widget.resume.fullName);
  late final _email = TextEditingController(text: widget.resume.email);
  late final _phone = TextEditingController(text: widget.resume.phoneNumber);
  late final _category = TextEditingController(text: widget.resume.category);
  late final _summary = TextEditingController(text: widget.resume.summary);
  late final List<String> _skillTags = widget.resume.skills
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  late final _experience = TextEditingController(
    text: widget.resume.experience,
  );
  late final _education = TextEditingController(text: widget.resume.education);
  late final _certifications = TextEditingController(
    text: widget.resume.certifications,
  );
  bool _saving = false;

  @override
  void dispose() {
    _fullName.dispose();
    _email.dispose();
    _phone.dispose();
    _category.dispose();
    _summary.dispose();
    _experience.dispose();
    _education.dispose();
    _certifications.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final updated = widget.resume.copyWith(
      fullName: _fullName.text.trim(),
      email: _email.text.trim(),
      phoneNumber: _phone.text.trim(),
      category: _category.text.trim(),
      summary: _summary.text.trim(),
      skills: _skillTags.join(', '),
      experience: _experience.text.trim(),
      education: _education.text.trim(),
      certifications: _certifications.text.trim(),
    );
    await widget.ref
        .read(
          detailsControllerProvider((
            id: widget.resume.id,
            highlight: null,
          )).notifier,
        )
        .save(updated);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _promptAddSkill() async {
    final controller = TextEditingController();
    final skill = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add skill'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. Kubernetes'),
          onSubmitted: (v) => Navigator.pop(dialogContext, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    final trimmed = skill?.trim() ?? '';
    if (trimmed.isEmpty) return;
    setState(() {
      if (!_skillTags.any((s) => s.toLowerCase() == trimmed.toLowerCase())) {
        _skillTags.add(trimmed);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.colors.borderStrong,
                  borderRadius: AppRadius.chip,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                IconButton(
                  tooltip: 'Close',
                  onPressed: _saving ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
                Expanded(
                  child: Text(
                    'Edit candidate',
                    textAlign: TextAlign.center,
                    style: context.text.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            _field(_fullName, 'Full name'),
            _field(_email, 'Email'),
            _field(_phone, 'Phone'),
            _field(_category, 'Category / role'),
            _field(_summary, 'Summary', maxLines: 3),
            _SkillTagsField(
              skills: _skillTags,
              onRemove: (skill) => setState(() => _skillTags.remove(skill)),
              onAdd: _promptAddSkill,
            ),
            _field(_experience, 'Experience', maxLines: 4),
            _field(_education, 'Education', maxLines: 3),
            _field(_certifications, 'Certifications', maxLines: 2),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }
}

/// Skills as removable tags instead of a raw comma-separated text field —
/// typing "Java, Kotlin" by hand is easy to get wrong (stray commas, typos
/// that don't match any real skill).
class _SkillTagsField extends StatelessWidget {
  const _SkillTagsField({
    required this.skills,
    required this.onRemove,
    required this.onAdd,
  });

  final List<String> skills;
  final ValueChanged<String> onRemove;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Skills', style: context.text.labelMedium),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final skill in skills)
                InputChip(label: Text(skill), onDeleted: () => onRemove(skill)),
              ActionChip(
                avatar: const Icon(Icons.add, size: 16),
                label: const Text('Add'),
                onPressed: onAdd,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
