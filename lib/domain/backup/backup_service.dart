import 'dart:convert';

import 'package:csv/csv.dart';

import '../../data/models/resume.dart';
import '../../data/repository/resume_repository.dart';

class RestoreResult {
  const RestoreResult({required this.restored, required this.updated});
  final int restored;
  final int updated;
}

/// Builds local export files and restores from them — the on-device
/// counterpart to [ResumeRepository]'s normal read/write paths. No network
/// call is ever made; every byte stays on the handset.
class BackupService {
  BackupService(this._repo);

  final ResumeRepository _repo;

  static const _csvColumns = [
    'name',
    'email',
    'phone',
    'category',
    'summary',
    'skills',
    'experience',
    'education',
    'certifications',
  ];

  /// Same columns as the import template, so a CSV export can be re-imported
  /// through the normal Import flow on another device.
  Future<String> buildCsv() async {
    final resumes = await _repo.getAllResumes();
    final rows = [
      _csvColumns,
      for (final r in resumes)
        [
          r.fullName,
          r.email,
          r.phoneNumber,
          r.category,
          r.summary,
          r.skills,
          r.experience,
          r.education,
          r.certifications,
        ],
    ];
    return const ListToCsvConverter().convert(rows);
  }

  /// Full-fidelity dump (every field, including [Resume.resumeId] used to
  /// de-duplicate on restore) — the format [restoreFromJson] expects back.
  Future<String> buildJson() async {
    final resumes = await _repo.getAllResumes();
    return jsonEncode(resumes.map((r) => r.toJson()).toList());
  }

  /// Inserts every resume from a previous [buildJson] export. A record whose
  /// `resumeId` matches an existing candidate updates it in place instead of
  /// creating a duplicate; everything else is inserted as new.
  Future<RestoreResult> restoreFromJson(String content) async {
    final decoded = jsonDecode(content);
    if (decoded is! List) {
      throw const FormatException('Not a valid EdgeTal backup file.');
    }

    var restored = 0;
    var updated = 0;
    for (final entry in decoded) {
      if (entry is! Map<String, dynamic>) continue;
      var resume = Resume.fromJson(entry);

      final externalId = resume.resumeId;
      final existing = externalId.isNotEmpty
          ? await _repo.getResumeByExternalId(externalId)
          : null;
      if (existing != null) {
        resume.id = existing.id;
        updated++;
      } else {
        resume.id = 0;
        restored++;
      }
      await _repo.insertOrUpdateResume(resume);
    }
    return RestoreResult(restored: restored, updated: updated);
  }
}
