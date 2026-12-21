import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';
import 'package:image/image.dart' as img;

import '../models/scan_result.dart';

abstract class CitrusClassifier {
  bool get isReady;
  String? get loadError;
  List<String> get labels;
  Future<void> initialize();
  Future<ScanResult> classifyFile(File file, {required String source});
  Future<ScanResult> classifyAsset(String assetPath);
  void dispose();
}

/// On-device offline citrus peel disease classifier powered by Google LiteRT / TFLite.
/// Runs 100% locally on Android with zero network requests.
class LiteRtClassifierService implements CitrusClassifier {
  static const String modelAssetPath = 'assets/models/citrulens_model.tflite';
  static const String labelsAssetPath = 'assets/models/labels.txt';
  static const int inputSize = 224;

  Interpreter? _interpreter;
  List<String> _labels = const [];
  bool _isReady = false;
  String? _loadError;

  @override
  bool get isReady => _isReady;

  @override
  String? get loadError => _loadError;

  @override
  List<String> get labels => _labels;

  @override
  Future<void> initialize() async {
    if (_isReady) return;
    try {
      final rawLabels = await rootBundle.loadString(labelsAssetPath);
      _labels = rawLabels
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final options = InterpreterOptions()..threads = 4;
      _interpreter = await Interpreter.fromAsset(
        modelAssetPath,
        options: options,
      );
      _isReady = true;
      _loadError = null;
    } catch (e) {
      _isReady = false;
      _loadError = 'Gagal memuat model offline: $e';
      debugPrint(_loadError);
    }
  }

  @override
  Future<ScanResult> classifyFile(File file, {required String source}) async {
    final bytes = await file.readAsBytes();
    return _classifyBytes(
      bytes,
      imagePath: file.path,
      isAssetImage: false,
      source: source,
    );
  }

  @override
  Future<ScanResult> classifyAsset(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List();
    return _classifyBytes(
      bytes,
      imagePath: assetPath,
      isAssetImage: true,
      source: 'sample',
    );
  }

  Future<ScanResult> _classifyBytes(
    Uint8List bytes, {
    required String imagePath,
    required bool isAssetImage,
    required String source,
  }) async {
    if (!_isReady || _interpreter == null) {
      await initialize();
      if (!_isReady || _interpreter == null) {
        throw StateError(_loadError ?? 'Model AI belum siap.');
      }
    }

    final sw = Stopwatch()..start();

    // Decode, fix EXIF orientation, crop to reticle region, resize 224x224 in isolate
    final cropFraction = source == 'camera' ? 0.80 : 1.0;
    final inputTensor = await compute(
      _preprocessImageToTensor,
      _PreprocessRequest(bytes: bytes, cropFraction: cropFraction),
    );

    final numClasses = _labels.length;
    final outputBuffer =
        List.generate(1, (_) => List<double>.filled(numClasses, 0.0));

    _interpreter!.run(inputTensor, outputBuffer);
    sw.stop();

    final rawScores = outputBuffer[0];
    final predictions = <ClassPrediction>[];
    for (var i = 0; i < numClasses; i++) {
      predictions.add(
        ClassPrediction(
          label: _labels[i],
          probability: rawScores[i].clamp(0.0, 1.0),
        ),
      );
    }
    predictions.sort((a, b) => b.probability.compareTo(a.probability));

    final top = predictions.first;
    final id =
        '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';

    return ScanResult(
      id: id,
      predictedLabel: top.label,
      confidence: top.probability,
      probabilities: predictions,
      inferenceMs: sw.elapsedMilliseconds,
      imagePath: imagePath,
      isAssetImage: isAssetImage,
      timestamp: DateTime.now(),
      source: source,
    );
  }

  @override
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isReady = false;
  }
}

class _PreprocessRequest {
  final Uint8List bytes;
  final double cropFraction;
  const _PreprocessRequest({required this.bytes, required this.cropFraction});
}

/// Top-level isolate function: decodes photo bytes, corrects orientation,
/// center-crops to square peel region, resizes to 224x224 RGB float32 [0..255].
/// Our bundled MobileNetV2 v2 model applies Rescaling(1/127.5, offset=-1) internally.
List<List<List<List<double>>>> _preprocessImageToTensor(_PreprocessRequest req) {
  final decoded = img.decodeImage(req.bytes);
  if (decoded == null) {
    throw const FormatException('File gambar tidak dapat dibaca.');
  }

  final oriented = img.bakeOrientation(decoded);
  final maxSide = min(oriented.width, oriented.height);
  final minSide = (maxSide * req.cropFraction).round().clamp(32, maxSide).toInt();
  final cropX = (oriented.width - minSide) ~/ 2;
  final cropY = (oriented.height - minSide) ~/ 2;
  final squared = img.copyCrop(
    oriented,
    x: cropX,
    y: cropY,
    width: minSide,
    height: minSide,
  );
  final resized = img.copyResize(
    squared,
    width: LiteRtClassifierService.inputSize,
    height: LiteRtClassifierService.inputSize,
    interpolation: img.Interpolation.linear,
  );

  final size = LiteRtClassifierService.inputSize;
  return [
    List.generate(
      size,
      (y) => List.generate(
        size,
        (x) {
          final pixel = resized.getPixel(x, y);
          return [
            pixel.rNormalized * 255.0,
            pixel.gNormalized * 255.0,
            pixel.bNormalized * 255.0,
          ];
        },
        growable: false,
      ),
      growable: false,
    ),
  ];
}
