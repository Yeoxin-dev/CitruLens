import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/scan_result.dart';

class HistoryStorageService {
  static const String _historyKey = 'citrulens_scan_history_v1';
  static const int _maxEntries = 60;

  Future<List<ScanResult>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList(_historyKey) ?? [];
    final results = <ScanResult>[];
    for (final raw in rawList) {
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        results.add(ScanResult.fromJson(json));
      } catch (_) {
        // Ignore malformed entry
      }
    }
    results.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return results;
  }

  /// Copies non-asset photos to the app's private offline documents folder
  /// so scan history thumbnails persist permanently even if temp cache is cleared.
  Future<ScanResult> saveScan(ScanResult result) async {
    var stored = result;
    if (!result.isAssetImage) {
      try {
        final srcFile = File(result.imagePath);
        if (await srcFile.exists()) {
          final docsDir = await getApplicationDocumentsDirectory();
          final scansDir = Directory('${docsDir.path}/scans');
          if (!await scansDir.exists()) {
            await scansDir.create(recursive: true);
          }
          final ext = result.imagePath.toLowerCase().endsWith('.png')
              ? '.png'
              : '.jpg';
          final destPath = '${scansDir.path}/scan_${result.id}$ext';
          if (srcFile.path != destPath) {
            await srcFile.copy(destPath);
            stored = stored.copyWith(imagePath: destPath);
          }
        }
      } catch (_) {
        // Fallback to original path if copying fails
      }
    }
    if (result.secondaryFruitImagePath != null &&
        !result.secondaryFruitIsAsset) {
      try {
        final secFile = File(result.secondaryFruitImagePath!);
        if (await secFile.exists()) {
          final docsDir = await getApplicationDocumentsDirectory();
          final scansDir = Directory('${docsDir.path}/scans');
          if (!await scansDir.exists()) {
            await scansDir.create(recursive: true);
          }
          final ext = result.secondaryFruitImagePath!
                  .toLowerCase()
                  .endsWith('.png')
              ? '.png'
              : '.jpg';
          final destPath = '${scansDir.path}/scan_${result.id}_fruit$ext';
          if (secFile.path != destPath) {
            await secFile.copy(destPath);
            stored = stored.copyWith(secondaryFruitImagePath: destPath);
          }
        }
      } catch (_) {}
    }

    final current = await loadHistory();
    final filtered = current.where((e) => e.id != stored.id).toList();
    filtered.insert(0, stored);
    if (filtered.length > _maxEntries) {
      filtered.removeRange(_maxEntries, filtered.length);
    }
    await _persist(filtered);
    return stored;
  }

  Future<void> updateNote(String id, String note) async {
    final current = await loadHistory();
    final updated = current
        .map((e) => e.id == id ? e.copyWith(note: note.trim()) : e)
        .toList();
    await _persist(updated);
  }

  Future<void> deleteScan(ScanResult result) async {
    final current = await loadHistory();
    current.removeWhere((e) => e.id == result.id);
    await _persist(current);
    if (!result.isAssetImage) {
      try {
        final f = File(result.imagePath);
        if (await f.exists() && f.path.contains('/scans/')) {
          await f.delete();
        }
      } catch (_) {}
    }
  }

  Future<void> clearAll() async {
    final current = await loadHistory();
    for (final item in current) {
      if (!item.isAssetImage) {
        try {
          final f = File(item.imagePath);
          if (await f.exists() && f.path.contains('/scans/')) {
            await f.delete();
          }
        } catch (_) {}
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  Future<void> _persist(List<ScanResult> list) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = list.map((e) => jsonEncode(e.toJson())).toList();
    await prefs.setStringList(_historyKey, encoded);
  }
}
