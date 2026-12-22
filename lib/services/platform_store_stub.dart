import 'dart:typed_data';
import 'package:flutter/material.dart';

Future<Uint8List> readPlatformFileBytes(String path) {
  throw UnsupportedError('Direct file reads are not supported on web.');
}

Future<String?> persistScanFile(
  String srcPath,
  String scanId, {
  bool isSecondary = false,
}) async =>
    null;

Future<void> deleteLocalScanFile(String path) async {}

Widget buildPlatformFileImage(
  String path, {
  required BoxFit fit,
  double? width,
  double? height,
  required Widget Function() errorBuilder,
}) {
  return errorBuilder();
}
