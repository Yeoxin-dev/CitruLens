import 'dart:convert';
import 'package:flutter/services.dart';

class ModelInfo {
  final String modelName;
  final String version;
  final String architecture;
  final String format;
  final List<int> inputSize;
  final String inputRange;
  final List<String> classes;
  final double fileSizeMb;
  final double testAccuracyTflite;
  final int totalImages;
  final Map<String, Map<String, double>> perClassMetrics;

  const ModelInfo({
    required this.modelName,
    required this.version,
    required this.architecture,
    required this.format,
    required this.inputSize,
    required this.inputRange,
    required this.classes,
    required this.fileSizeMb,
    required this.testAccuracyTflite,
    required this.totalImages,
    required this.perClassMetrics,
  });

  static Future<ModelInfo> load() async {
    final raw =
        await rootBundle.loadString('assets/models/model_metadata.json');
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final report = (j['classification_report'] as Map<String, dynamic>?) ?? {};
    final classes = List<String>.from(j['classes'] as List);
    final metrics = <String, Map<String, double>>{};
    for (final c in classes) {
      final entry = report[c];
      if (entry is Map<String, dynamic>) {
        metrics[c] = {
          'precision': (entry['precision'] as num).toDouble(),
          'recall': (entry['recall'] as num).toDouble(),
          'f1': (entry['f1-score'] as num).toDouble(),
        };
      }
    }
    return ModelInfo(
      modelName: j['model_name'] as String? ?? 'CitruLens MobileNetV2',
      version: j['version'] as String? ?? '1.0.0',
      architecture: j['architecture'] as String? ?? 'MobileNetV2',
      format: j['format'] as String? ?? 'LiteRT / TFLite FP16',
      inputSize: List<int>.from(j['input_size'] as List? ?? [224, 224, 3]),
      inputRange: j['input_range'] as String? ?? 'RGB float32 [0, 255]',
      classes: classes,
      fileSizeMb: (j['file_size_mb'] as num? ?? 0).toDouble(),
      testAccuracyTflite: (j['test_accuracy_tflite'] as num? ?? 0).toDouble(),
      totalImages: (j['total_images'] as num? ?? 0).toInt(),
      perClassMetrics: metrics,
    );
  }
}
