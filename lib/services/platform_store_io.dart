import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

Future<Uint8List> readPlatformFileBytes(String path) => File(path).readAsBytes();

Future<String?> persistScanFile(
  String srcPath,
  String scanId, {
  bool isSecondary = false,
}) async {
  try {
    final srcFile = File(srcPath);
    if (!await srcFile.exists()) return null;
    final docsDir = await getApplicationDocumentsDirectory();
    final scansDir = Directory('${docsDir.path}/scans');
    if (!await scansDir.exists()) {
      await scansDir.create(recursive: true);
    }
    final ext = srcPath.toLowerCase().endsWith('.png') ? '.png' : '.jpg';
    final suffix = isSecondary ? '_fruit' : '';
    final destPath = '${scansDir.path}/scan_$scanId$suffix$ext';
    if (srcFile.path != destPath) {
      await srcFile.copy(destPath);
    }
    return destPath;
  } catch (_) {
    return null;
  }
}

Future<void> deleteLocalScanFile(String path) async {
  try {
    final f = File(path);
    if (await f.exists() && f.path.contains('/scans/')) {
      await f.delete();
    }
  } catch (_) {}
}

Widget buildPlatformFileImage(
  String path, {
  required BoxFit fit,
  double? width,
  double? height,
  required Widget Function() errorBuilder,
}) {
  return Image.file(
    File(path),
    fit: fit,
    width: width,
    height: height,
    errorBuilder: (_, _, _) => errorBuilder(),
  );
}
