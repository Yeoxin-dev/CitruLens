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
  List<String> get leafLabels;
  Future<void> initialize();
  Future<ScanResult> classifyFile(File file, {required String source});
  Future<ScanResult> classifyAsset(String assetPath);
  Future<ScanResult> confirmWithFruit(
    ScanResult primaryLeaf,
    File fruitFile, {
    required String source,
  });
  void dispose();
}

/// On-device offline 3-model citrus diagnostic pipeline powered by Google LiteRT / TFLite:
///   Stage 1 (Gatekeeper v4): MobileNetV3-Small Dynamic-Range INT8 (1.15 MB, 3 classes:
///            [citrus_fruit, citrus_leaf, other_object], threshold=0.75) + dark-frame pre-check.
///   Stage 2a (Primary - Daun): MobileNetV3-Small Dynamic-Range INT8 (4 classes:
///            [black_spot, canker, greening, healthy]) on real-BG invariant leaf dataset.
///   Stage 2b (Secondary - Buah): MobileNetV2 v3 FP16 (4.72 MB, 5 classes incl. rotten_mold).
/// Runs 100% locally on Android with zero internet permission.
class LiteRtClassifierService implements CitrusClassifier {
  static const String gatekeeperAssetPath =
      'assets/models/citrus_gatekeeper.tflite';
  static const String gatekeeperLabelsPath =
      'assets/models/gatekeeper_labels.txt';
  static const String leafModelAssetPath =
      'assets/models/citrus_leaf_model.tflite';
  static const String leafLabelsAssetPath = 'assets/models/leaf_labels.txt';
  static const String fruitModelAssetPath =
      'assets/models/citrulens_model.tflite';
  static const String fruitLabelsAssetPath = 'assets/models/labels.txt';

  static const int inputSize = 224;
  static const double gatekeeperThreshold = 0.75;
  static const double minMeanLuminance = 28.0;
  static const String rejectMessage =
      'Objek bukan daun/buah jeruk atau gambar kurang jelas, silakan foto ulang.';

  static const double _leafFusionWeight = 0.65;
  static const double _fruitFusionWeight = 0.35;

  Interpreter? _gatekeeperInterpreter;
  Interpreter? _leafInterpreter;
  Interpreter? _fruitInterpreter;
  List<String> _fruitLabels = const [];
  List<String> _leafLabels = const [];
  bool _isReady = false;
  String? _loadError;

  @override
  bool get isReady => _isReady;

  @override
  String? get loadError => _loadError;

  @override
  List<String> get labels => _fruitLabels;

  @override
  List<String> get leafLabels => _leafLabels;

  @override
  Future<void> initialize() async {
    if (_isReady) return;
    try {
      final rawFruitLabels = await rootBundle.loadString(fruitLabelsAssetPath);
      _fruitLabels = rawFruitLabels
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final rawLeafLabels = await rootBundle.loadString(leafLabelsAssetPath);
      _leafLabels = rawLeafLabels
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final opts = InterpreterOptions()..threads = 4;
      _gatekeeperInterpreter = await Interpreter.fromAsset(
        gatekeeperAssetPath,
        options: opts,
      );
      _leafInterpreter = await Interpreter.fromAsset(
        leafModelAssetPath,
        options: InterpreterOptions()..threads = 4,
      );
      _fruitInterpreter = await Interpreter.fromAsset(
        fruitModelAssetPath,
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

  @override
  Future<ScanResult> confirmWithFruit(
    ScanResult primaryLeaf,
    File fruitFile, {
    required String source,
  }) async {
    final fruitScan = await classifyFile(fruitFile, source: source);
    if (!fruitScan.isCitrus) {
      return fruitScan;
    }
    if (fruitScan.partType == 'leaf') {
      // User uploaded another leaf during fruit confirmation step: return leaf result with clear guidance.
      return ScanResult(
        id: fruitScan.id,
        predictedLabel: 'not_citrus',
        confidence: fruitScan.confidence,
        probabilities: const [],
        inferenceMs: fruitScan.inferenceMs,
        imagePath: fruitScan.imagePath,
        isAssetImage: fruitScan.isAssetImage,
        timestamp: fruitScan.timestamp,
        source: source,
        isCitrus: false,
        citrusScore: fruitScan.citrusScore,
        partType: 'other',
        rejectionMessage:
            'Foto kedua terdeteksi sebagai daun. Silakan foto atau unggah buah jeruk untuk konfirmasi sekunder.',
      );
    }

    // Fuse primary leaf probabilities (65%) + secondary fruit probabilities (35%) on 4 shared classes.
    final leafMap = <String, double>{
      for (final p in primaryLeaf.probabilities) p.label: p.probability,
    };
    final fruitMap = <String, double>{
      for (final p in fruitScan.probabilities) p.label: p.probability,
    };

    final fruitRotProb = fruitMap['rotten_mold'] ?? 0.0;
    String agreement;
    if (fruitScan.predictedLabel == 'rotten_mold' && fruitRotProb >= 0.65) {
      agreement = 'fruit_only_rot';
    } else if (fruitScan.predictedLabel == primaryLeaf.predictedLabel) {
      agreement = 'agreed';
    } else {
      agreement = 'mixed';
    }

    final sharedClasses = _leafLabels.isNotEmpty
        ? _leafLabels
        : const ['black_spot', 'canker', 'greening', 'healthy'];
    final fused = <ClassPrediction>[];
    double sum = 0.0;
    for (final cls in sharedClasses) {
      final score = _leafFusionWeight * (leafMap[cls] ?? 0.0) +
          _fruitFusionWeight * (fruitMap[cls] ?? 0.0);
      fused.add(ClassPrediction(label: cls, probability: score));
      sum += score;
    }
    final normalized = fused
        .map(
          (e) => ClassPrediction(
            label: e.label,
            probability: sum > 0 ? (e.probability / sum).clamp(0.0, 1.0) : 0.0,
          ),
        )
        .toList()
      ..sort((a, b) => b.probability.compareTo(a.probability));

    final top = normalized.first;
    final id =
        '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';

    return ScanResult(
      id: id,
      predictedLabel: top.label,
      confidence: top.probability,
      probabilities: normalized,
      inferenceMs: primaryLeaf.inferenceMs + fruitScan.inferenceMs,
      imagePath: primaryLeaf.imagePath,
      isAssetImage: primaryLeaf.isAssetImage,
      timestamp: DateTime.now(),
      source: primaryLeaf.source,
      note: primaryLeaf.note,
      isCitrus: true,
      citrusScore: (primaryLeaf.citrusScore + fruitScan.citrusScore) / 2.0,
      partType: 'leaf',
      isConfirmedWithFruit: true,
      secondaryFruitLabel: fruitScan.predictedLabel,
      secondaryFruitConfidence: fruitScan.confidence,
      secondaryFruitImagePath: fruitScan.imagePath,
      secondaryFruitIsAsset: fruitScan.isAssetImage,
      agreementStatus: agreement,
    );
  }

  Future<ScanResult> _classifyBytes(
    Uint8List bytes, {
    required String imagePath,
    required bool isAssetImage,
    required String source,
  }) async {
    if (!_isReady ||
        _gatekeeperInterpreter == null ||
        _leafInterpreter == null ||
        _fruitInterpreter == null) {
      await initialize();
      if (!_isReady ||
          _gatekeeperInterpreter == null ||
          _leafInterpreter == null ||
          _fruitInterpreter == null) {
        throw StateError(_loadError ?? 'Model AI belum siap.');
      }
    }

    final sw = Stopwatch()..start();
    final cropFraction = source == 'camera' ? 0.85 : 1.0;
    final prep = await compute(
      _preprocessImageToTensor,
      _PreprocessRequest(bytes: bytes, cropFraction: cropFraction),
    );

    final id =
        '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';

    // Fast pre-check for extreme underexposed frames (< 1 ms, prevents dark citrus leaks)
    if (prep.meanLuminance < minMeanLuminance) {
      sw.stop();
      return ScanResult(
        id: id,
        predictedLabel: 'not_citrus',
        confidence: 1.0,
        probabilities: const [],
        inferenceMs: sw.elapsedMilliseconds,
        imagePath: imagePath,
        isAssetImage: isAssetImage,
        timestamp: DateTime.now(),
        source: source,
        isCitrus: false,
        citrusScore: 0.0,
        partType: 'other',
        rejectionMessage: rejectMessage,
        meanLuminance: prep.meanLuminance,
      );
    }

    // Stage 1: Gatekeeper v4 [0: citrus_fruit, 1: citrus_leaf, 2: other_object]
    final gateOut = List.generate(1, (_) => List<double>.filled(3, 0.0));
    _gatekeeperInterpreter!.run(prep.tensor, gateOut);
    final pFruit = gateOut[0][0].clamp(0.0, 1.0);
    final pLeaf = gateOut[0][1].clamp(0.0, 1.0);
    final pOther = gateOut[0][2].clamp(0.0, 1.0);

    int bestIdx = 0;
    double bestConf = pFruit;
    if (pLeaf > bestConf) {
      bestIdx = 1;
      bestConf = pLeaf;
    }
    if (pOther > bestConf) {
      bestIdx = 2;
      bestConf = pOther;
    }

    // Routing logic per Stage 1 Gatekeeper v4 specification
    if (bestIdx == 1 && bestConf >= gatekeeperThreshold) {
      // Primary: Citrus Leaf Disease Model
      final numClasses = _leafLabels.length;
      final outBuf =
          List.generate(1, (_) => List<double>.filled(numClasses, 0.0));
      _leafInterpreter!.run(prep.tensor, outBuf);
      sw.stop();

      final preds = <ClassPrediction>[
        for (var i = 0; i < numClasses; i++)
          ClassPrediction(
            label: _leafLabels[i],
            probability: outBuf[0][i].clamp(0.0, 1.0),
          ),
      ]..sort((a, b) => b.probability.compareTo(a.probability));

      return ScanResult(
        id: id,
        predictedLabel: preds.first.label,
        confidence: preds.first.probability,
        probabilities: preds,
        inferenceMs: sw.elapsedMilliseconds,
        imagePath: imagePath,
        isAssetImage: isAssetImage,
        timestamp: DateTime.now(),
        source: source,
        isCitrus: true,
        citrusScore: pLeaf,
        partType: 'leaf',
        meanLuminance: prep.meanLuminance,
      );
    }

    if (bestIdx == 0 && bestConf >= gatekeeperThreshold) {
      // Secondary: Citrus Fruit Disease Model v3
      final numClasses = _fruitLabels.length;
      final outBuf =
          List.generate(1, (_) => List<double>.filled(numClasses, 0.0));
      _fruitInterpreter!.run(prep.tensor, outBuf);
      sw.stop();

      final preds = <ClassPrediction>[
        for (var i = 0; i < numClasses; i++)
          ClassPrediction(
            label: _fruitLabels[i],
            probability: outBuf[0][i].clamp(0.0, 1.0),
          ),
      ]..sort((a, b) => b.probability.compareTo(a.probability));

      return ScanResult(
        id: id,
        predictedLabel: preds.first.label,
        confidence: preds.first.probability,
        probabilities: preds,
        inferenceMs: sw.elapsedMilliseconds,
        imagePath: imagePath,
        isAssetImage: isAssetImage,
        timestamp: DateTime.now(),
        source: source,
        isCitrus: true,
        citrusScore: pFruit,
        partType: 'fruit',
        meanLuminance: prep.meanLuminance,
      );
    }

    // Rejected: non-citrus object or low-confidence/unclear image
    sw.stop();
    return ScanResult(
      id: id,
      predictedLabel: 'not_citrus',
      confidence: bestIdx == 2 ? bestConf : (1.0 - max(pFruit, pLeaf)).clamp(0.0, 1.0),
      probabilities: const [],
      inferenceMs: sw.elapsedMilliseconds,
      imagePath: imagePath,
      isAssetImage: isAssetImage,
      timestamp: DateTime.now(),
      source: source,
      isCitrus: false,
      citrusScore: max(pFruit, pLeaf),
      partType: 'other',
      rejectionMessage: rejectMessage,
      meanLuminance: prep.meanLuminance,
    );
  }

  @override
  void dispose() {
    _gatekeeperInterpreter?.close();
    _gatekeeperInterpreter = null;
    _leafInterpreter?.close();
    _leafInterpreter = null;
    _fruitInterpreter?.close();
    _fruitInterpreter = null;
    _isReady = false;
  }
}

class _PreprocessRequest {
  final Uint8List bytes;
  final double cropFraction;
  const _PreprocessRequest({required this.bytes, required this.cropFraction});
}

class _PreprocessOutput {
  final List<List<List<List<double>>>> tensor;
  final double meanLuminance;
  const _PreprocessOutput({required this.tensor, required this.meanLuminance});
}

/// Top-level isolate function: decodes photo bytes, corrects EXIF orientation,
/// center-crops square region, resizes to 224x224 RGB float32 [0..255], and computes mean luminance.
/// All 3 CitruLens models apply Rescaling(1/127.5, offset=-1) internally.
_PreprocessOutput _preprocessImageToTensor(_PreprocessRequest req) {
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
  double lumSum = 0.0;
  final tensor = [
    List.generate(
      size,
      (y) => List.generate(
        size,
        (x) {
          final pixel = resized.getPixel(x, y);
          final r = pixel.rNormalized * 255.0;
          final g = pixel.gNormalized * 255.0;
          final b = pixel.bNormalized * 255.0;
          lumSum += 0.299 * r + 0.587 * g + 0.114 * b;
          return [r, g, b];
        },
        growable: false,
      ),
      growable: false,
    ),
  ];

  return _PreprocessOutput(
    tensor: tensor,
    meanLuminance: lumSum / (size * size),
  );
}
