import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/theme_x.dart';
import '../../core/widgets/app_widgets.dart';
import '../shared/page_scaffold.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  String _selectedFormat = 'CSV';
  bool _busy = false;
  String? _lastResultMessage;

  Future<void> _runExport() async {
    setState(() {
      _busy = true;
      _lastResultMessage = null;
    });
    try {
      final service = ref.read(backupServiceProvider);
      final isCsv = _selectedFormat == 'CSV';
      final content = isCsv ? await service.buildCsv() : await service.buildJson();
      final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save candidate export',
        fileName: 'edgetal_export_$stamp.${isCsv ? 'csv' : 'json'}',
        type: FileType.custom,
        allowedExtensions: [isCsv ? 'csv' : 'json'],
        bytes: Uint8List.fromList(utf8.encode(content)),
      );
      if (!mounted) return;
      if (savedPath == null) {
        setState(() => _lastResultMessage = null);
        return;
      }
      setState(() => _lastResultMessage = 'Export complete — saved as $_selectedFormat');
      _showSnack('Export complete — saved as $_selectedFormat', AppPalette.privacyEmerald);
    } catch (e) {
      if (!mounted) return;
      _showSnack('Export failed: $e', Theme.of(context).colorScheme.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runRestore() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final path = result?.files.single.path;
    if (path == null) return;

    setState(() {
      _busy = true;
      _lastResultMessage = null;
    });
    try {
      final content = await File(path).readAsString();
      final restoreResult =
          await ref.read(backupServiceProvider).restoreFromJson(content);
      await ref.read(ingestionServiceProvider).embedAllPending();
      ref.read(libraryRevisionProvider.notifier).state++;
      if (!mounted) return;
      final message = 'Restored ${restoreResult.restored} new, '
          'updated ${restoreResult.updated} existing candidate(s)';
      setState(() => _lastResultMessage = message);
      _showSnack(message, AppPalette.privacyEmerald);
    } catch (e) {
      if (!mounted) return;
      _showSnack('Restore failed: $e', Theme.of(context).colorScheme.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSnack(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: color, content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Backup & Export',
      subtitle: 'Export your candidate data — no cloud involved',
      leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        onPressed: () => Navigator.pop(context),
      ),
      scrollableBody: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('CSV Format')),
                  selected: _selectedFormat == 'CSV',
                  selectedColor: AppPalette.midnightNavy,
                  labelStyle: TextStyle(
                    color: _selectedFormat == 'CSV'
                        ? Colors.white
                        : context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (selected) {
                    if (selected) setState(() => _selectedFormat = 'CSV');
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('JSON Format')),
                  selected: _selectedFormat == 'JSON',
                  selectedColor: AppPalette.midnightNavy,
                  labelStyle: TextStyle(
                    color: _selectedFormat == 'JSON'
                        ? Colors.white
                        : context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (selected) {
                    if (selected) setState(() => _selectedFormat = 'JSON');
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _selectedFormat == 'CSV'
                ? 'CSV can be re-imported on another device through Import.'
                : 'JSON keeps every field and can be restored below, including '
                    'matching existing candidates instead of duplicating them.',
            style: context.text.bodySmall?.copyWith(color: context.colors.textMuted),
          ),
          const SizedBox(height: AppSpacing.xl),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: context.colors.brandSubtle,
              borderRadius: AppRadius.cardXl,
              border: Border.all(color: context.colors.border),
              boxShadow: AppShadow.soft(AppPalette.midnightNavy),
            ),
            child: Row(
              children: [
                Icon(Icons.folder_open, color: context.colors.textPrimary),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Destination: wherever you choose on this device',
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: context.colors.textPrimary,
                        ),
                      ),
                      Text(
                        'Nothing is uploaded — you pick the save location',
                        style: context.text.bodySmall?.copyWith(
                          color: context.colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppGradientButton(
            onPressed: _busy ? null : _runExport,
            icon: Icons.ios_share,
            label: 'Export All Candidate Data',
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: _busy ? null : _runRestore,
            icon: const Icon(Icons.restore_outlined),
            label: const Text('Restore from JSON backup'),
          ),
          if (_busy) ...[
            const SizedBox(height: AppSpacing.lg),
            const Center(child: LoadingDots()),
          ],
          if (_lastResultMessage != null) ...[
            const SizedBox(height: AppSpacing.lg),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppPalette.privacyEmerald.withAlpha(30),
                borderRadius: AppRadius.cardXl,
                border: Border.all(color: AppPalette.privacyEmerald),
                boxShadow: AppShadow.soft(AppPalette.privacyEmerald),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: AppPalette.privacyEmerald),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      _lastResultMessage!,
                      style: context.text.labelLarge?.copyWith(
                        color: AppPalette.privacyEmerald,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
