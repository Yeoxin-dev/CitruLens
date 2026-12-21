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

/// On-device offline 2-stage citrus peel disease classifier powered by Google LiteRT / TFLite.
/// Stage 1: ImageNet-1000 MobileNetV2 gatekeeper verifies whether the object is citrus (orange/lemon).
/// Stage 2: Custom fine-tuned CitruLens MobileNetV2 v2 classifies peel disease across 5 classes.
/// Runs 100% locally on Android with zero network requests.
class LiteRtClassifierService implements CitrusClassifier {
  static const String modelAssetPath = 'assets/models/citrulens_model.tflite';
  static const String gatekeeperAssetPath =
      'assets/models/citrus_gatekeeper.tflite';
  static const String labelsAssetPath = 'assets/models/labels.txt';
  static const int inputSize = 224;

  // ImageNet-1000 class indices
  static const int _imagenetGrannySmith = 948;
  static const int _imagenetOrange = 950;
  static const int _imagenetLemon = 951;
  static const int _imagenetNumClasses = 1000;

  Interpreter? _interpreter;
  Interpreter? _gatekeeperInterpreter;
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
      _gatekeeperInterpreter = await Interpreter.fromAsset(
        gatekeeperAssetPath,
        options: options,
      );
      _interpreter = await Interpreter.fromAsset(
        modelAssetPath,
        options: InterpreterOptions()..threads = 4,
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
    if (!_isReady || _interpreter == null || _gatekeeperInterpreter == null) {
      await initialize();
      if (!_isReady || _interpreter == null || _gatekeeperInterpreter == null) {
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

    // Stage 1: Verify object is citrus (orange/lemon) using ImageNet-1000 gatekeeper
    final gateOutput = List.generate(
      1,
      (_) => List<double>.filled(_imagenetNumClasses, 0.0),
    );
    _gatekeeperInterpreter!.run(inputTensor, gateOutput);
    final gateProbs = gateOutput[0];
    final citrusScore = (gateProbs[_imagenetOrange] + gateProbs[_imagenetLemon])
        .clamp(0.0, 1.0);
    final appleScore = gateProbs[_imagenetGrannySmith];

    // Check whether orange or lemon appears in top-5 ImageNet predictions
    final topIndices = List<int>.generate(_imagenetNumClasses, (i) => i)
      ..sort((a, b) => gateProbs[b].compareTo(gateProbs[a]));
    final inTop5 = topIndices
        .take(5)
        .any((idx) => idx == _imagenetOrange || idx == _imagenetLemon);

    final isAppleDominant = appleScore > citrusScore * 1.4 && appleScore > 0.12;
    final isCitrus = !isAppleDominant &&
        (citrusScore >= 0.12 || (inTop5 && citrusScore >= 0.045));

    final id =
        '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';

    if (!isCitrus) {
      sw.stop();
      return ScanResult(
        id: id,
        predictedLabel: 'not_citrus',
        confidence: (1.0 - citrusScore).clamp(0.0, 1.0),
        probabilities: const [],
        inferenceMs: sw.elapsedMilliseconds,
        imagePath: imagePath,
        isAssetImage: isAssetImage,
        timestamp: DateTime.now(),
        source: source,
        isCitrus: false,
        citrusScore: citrusScore,
      );
    }

    // Stage 2: Run CitruLens disease classifier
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
      isCitrus: true,
      citrusScore: citrusScore,
    );
  }

  @override
  void dispose() {
    _gatekeeperInterpreter?.close();
    _gatekeeperInterpreter = null;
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
