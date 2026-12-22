import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/scan_result.dart';
import 'platform_store.dart';

class HistoryStorageService {
  static const String _historyKey = 'citrulens_scan_history_v1';
  static const int _maxEntries = 60;
  static const int _maxWebEntries = 18;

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

  /// On native: copies non-asset photos to the app's private offline documents folder
  /// so scan history thumbnails persist permanently even if temp cache is cleared.
  /// On web: encodes a compact resized JPEG data URL so history persists in localStorage.
  Future<ScanResult> saveScan(
    ScanResult result, {
    Uint8List? imageBytes,
    Uint8List? secondaryFruitBytes,
  }) async {
    var stored = result;
    if (!result.isAssetImage) {
      if (kIsWeb) {
        if (imageBytes != null && !result.imagePath.startsWith('data:')) {
          final dataUrl = _encodeThumbnailDataUrl(imageBytes);
          if (dataUrl != null) {
            stored = stored.copyWith(imagePath: dataUrl);
          }
        }
      } else {
        final destPath = await persistScanFile(result.imagePath, result.id);
        if (destPath != null) {
          stored = stored.copyWith(imagePath: destPath);
        }
      }
    }
    if (result.secondaryFruitImagePath != null &&
        !result.secondaryFruitIsAsset) {
      if (kIsWeb) {
        if (secondaryFruitBytes != null &&
            !result.secondaryFruitImagePath!.startsWith('data:')) {
          final dataUrl = _encodeThumbnailDataUrl(secondaryFruitBytes);
          if (dataUrl != null) {
            stored = stored.copyWith(secondaryFruitImagePath: dataUrl);
          }
        }
      } else {
        final destPath = await persistScanFile(
          result.secondaryFruitImagePath!,
          result.id,
          isSecondary: true,
        );
        if (destPath != null) {
          stored = stored.copyWith(secondaryFruitImagePath: destPath);
        }
      }
    }

    final current = await loadHistory();
    final filtered = current.where((e) => e.id != stored.id).toList();
    filtered.insert(0, stored);
    final limit = kIsWeb ? _maxWebEntries : _maxEntries;
    if (filtered.length > limit) {
      filtered.removeRange(limit, filtered.length);
    }
    await _persist(filtered);
    return stored;
  }

  String? _encodeThumbnailDataUrl(Uint8List bytes) {
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      final oriented = img.bakeOrientation(decoded);
      final maxSide = 360;
      final resized = (oriented.width > maxSide || oriented.height > maxSide)
          ? (oriented.width >= oriented.height
              ? img.copyResize(oriented, width: maxSide)
              : img.copyResize(oriented, height: maxSide))
          : oriented;
      final jpg = img.encodeJpg(resized, quality: 72);
      return 'data:image/jpeg;base64,${base64Encode(jpg)}';
    } catch (_) {
      return null;
    }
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
    if (!kIsWeb && !result.isAssetImage) {
      await deleteLocalScanFile(result.imagePath);
    }
  }

  Future<void> clearAll() async {
    final current = await loadHistory();
    if (!kIsWeb) {
      for (final item in current) {
        if (!item.isAssetImage) {
          await deleteLocalScanFile(item.imagePath);
        }
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  Future<void> _persist(List<ScanResult> list) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = list.map((e) => jsonEncode(e.toJson())).toList();
    try {
      await prefs.setStringList(_historyKey, encoded);
    } catch (_) {
      // Fallback for tight browser localStorage quota: keep fewer entries
      if (list.length > 5) {
        await prefs.setStringList(
          _historyKey,
          encoded.take(5).toList(),
        );
      }
    }
  }
}
