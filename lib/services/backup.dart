import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../data/app_state.dart';
import '../utils/dates.dart';

/// SET-2: export to / import from a JSON file via the system file picker.
class BackupService {
  BackupService._();

  /// Returns true when the file was saved.
  static Future<bool> export(AppState state) async {
    final json = await state.exportData();
    final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent(' ').convert(json)));
    final uri = await FilePicker.saveFile(
      fileName: 'habit-builder-backup-${todayKey()}.json',
      bytes: bytes,
      mimeType: 'application/json',
    );
    if (uri == null) return false;
    await state.setMeta('lastBackupAt', DateTime.now().toIso8601String());
    return true;
  }

  /// Lets the user pick a backup file and parses it. Returns null if cancelled.
  /// Throws [FormatException] for files that are not valid backups.
  static Future<Map<String, Object?>?> pickBackup() async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const FormatException('This file is not a Habit Builder backup.');
    }
    if (decoded is! Map || decoded['app'] != 'habit_builder') {
      throw const FormatException('This file is not a Habit Builder backup.');
    }
    return decoded.cast<String, Object?>();
  }
}
