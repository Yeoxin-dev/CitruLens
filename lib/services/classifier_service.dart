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
  Future<ScanResult> classifyBytes(
    Uint8List bytes, {
    required String imagePath,
    required String source,
  });
  Future<ScanResult> classifyAsset(String assetPath);
  Future<ScanResult> confirmWithFruitBytes(
    ScanResult primaryLeaf,
    Uint8List fruitBytes, {
    required String fruitPath,
    required String source,
  });
  void dispose();
}

/// On-device offline 3-model citrus diagnostic pipeline powered by Google LiteRT / TFLite:
///   - Native (Android): LiteRT classic `Interpreter` (XNNPACK CPU, 4 threads).
///   - Web (Browser): Google official LiteRT.js (`CompiledModel` via `@litertjs/core` WASM).
///
///   Stage 1 (Gatekeeper v6): Orchard + white-BG invariant MobileNetV3-Small Dyn-INT8 (1.15 MB,
///            [citrus_fruit, citrus_leaf, other_object], 99.3% test acc).
///            Uses total_citrus = pFruit + pLeaf >= 0.65 && pOther <= 0.42 and 3-view mean.
///   Stage 2a (Primary - Daun): MobileNetV3-Small Dyn-INT8 (1.16 MB, 4 classes).
///   Stage 2b (Secondary - Buah): MobileNetV2 v4.1 FP16 (4.72 MB, 5 classes incl. rotten_mold).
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
  static const double minTotalCitrus = 0.65;
  static const double maxOtherProb = 0.42;
  static const double minMeanLuminance = 18.0;
  static const String rejectMessage =
      'Objek bukan daun/buah jeruk atau gambar kurang jelas, silakan foto ulang.';

  static const double _leafFusionWeight = 0.65;
  static const double _fruitFusionWeight = 0.35;

  // Native runtimes
  Interpreter? _gatekeeperInterpreter;
  Interpreter? _leafInterpreter;
  Interpreter? _fruitInterpreter;

  // Web LiteRT.js (@litertjs/core) runtimes
  CompiledModel? _gatekeeperModel;
  CompiledModel? _leafModel;
  CompiledModel? _fruitModel;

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

  bool get _modelsLoaded => kIsWeb
      ? (_gatekeeperModel != null && _leafModel != null && _fruitModel != null)
      : (_gatekeeperInterpreter != null &&
          _leafInterpreter != null &&
          _fruitInterpreter != null);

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

      if (kIsWeb) {
        final gkData = await rootBundle.load(gatekeeperAssetPath);
        final leafData = await rootBundle.load(leafModelAssetPath);
        final fruitData = await rootBundle.load(fruitModelAssetPath);

        _gatekeeperModel = await CompiledModel.fromBufferAsync(
          gkData.buffer.asUint8List(gkData.offsetInBytes, gkData.lengthInBytes),
          accelerators: const {Accelerator.cpu},
        );
        _leafModel = await CompiledModel.fromBufferAsync(
          leafData.buffer
              .asUint8List(leafData.offsetInBytes, leafData.lengthInBytes),
          accelerators: const {Accelerator.cpu},
        );
        _fruitModel = await CompiledModel.fromBufferAsync(
          fruitData.buffer
              .asUint8List(fruitData.offsetInBytes, fruitData.lengthInBytes),
          accelerators: const {Accelerator.cpu},
        );
      } else {
        final options = InterpreterOptions()..threads = 4;
        _gatekeeperInterpreter = await Interpreter.fromAsset(
          gatekeeperAssetPath,
          options: options,
        );
        _leafInterpreter = await Interpreter.fromAsset(
          leafModelAssetPath,
          options: options,
        );
        _fruitInterpreter = await Interpreter.fromAsset(
          fruitModelAssetPath,
          options: options,
        );
      }
      _isReady = true;
      _loadError = null;
    } catch (e) {
      _isReady = false;
      _loadError = 'Gagal memuat model offline: $e';
      debugPrint(_loadError);
    }
  }

  @override
  Future<ScanResult> classifyBytes(
    Uint8List bytes, {
    required String imagePath,
    required String source,
  }) {
    return _classifyBytes(
      bytes,
      imagePath: imagePath,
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
  Future<ScanResult> confirmWithFruitBytes(
    ScanResult primaryLeaf,
    Uint8List fruitBytes, {
    required String fruitPath,
    required String source,
  }) async {
    final fruitScan = await classifyBytes(
      fruitBytes,
      imagePath: fruitPath,
      source: source,
    );
    if (!fruitScan.isCitrus) {
      return fruitScan;
    }
    if (fruitScan.partType == 'leaf') {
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

  Future<List<double>> _runSingleModel(
    CompiledModel? webModel,
    Interpreter? nativeInterpreter,
    Float32List flatInput,
    int numClasses,
  ) async {
    if (kIsWeb) {
      final outputs = await webModel!.runAsync([flatInput]);
      final raw = outputs[0];
      return List<double>.generate(
        numClasses,
        (i) => raw[i].clamp(0.0, 1.0),
        growable: false,
      );
    }
    final out = List.generate(1, (_) => List<double>.filled(numClasses, 0.0));
    nativeInterpreter!.run(_flatTo4D(flatInput), out);
    return List<double>.generate(
      numClasses,
      (i) => out[0][i].clamp(0.0, 1.0),
      growable: false,
    );
  }

  Future<ScanResult> _classifyBytes(
    Uint8List bytes, {
    required String imagePath,
    required bool isAssetImage,
    required String source,
  }) async {
    if (!_isReady || !_modelsLoaded) {
      await initialize();
      if (!_isReady || !_modelsLoaded) {
        throw StateError(_loadError ?? 'Model AI belum siap.');
      }
    }

    final sw = Stopwatch()..start();
    final prep = await compute(
      _preprocessDualView,
      _PreprocessRequest(bytes: bytes),
    );

    final id =
        '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';

    // Fast pre-check for extreme dark/underexposed frames (< 1 ms)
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
        rejectionMessage:
            'Gambar terlalu gelap (${prep.meanLuminance.round()}/255), silakan foto ulang di tempat terang.',
        meanLuminance: prep.meanLuminance,
      );
    }

    // Stage 1: Gatekeeper v6 3-view mean (pad-to-square preserves wide winged leaves,
    //          center 1.0 & 0.75 zoom onto round fruits hanging in dense foliage).
    final gpPad = await _runSingleModel(
      _gatekeeperModel,
      _gatekeeperInterpreter,
      prep.padTensor,
      3,
    );
    final gpCen = await _runSingleModel(
      _gatekeeperModel,
      _gatekeeperInterpreter,
      prep.centerTensor,
      3,
    );
    final gpZoom = await _runSingleModel(
      _gatekeeperModel,
      _gatekeeperInterpreter,
      prep.zoomTensor,
      3,
    );

    final pFruit = ((gpPad[0] + gpCen[0] + gpZoom[0]) / 3.0).clamp(0.0, 1.0);
    final pLeaf = ((gpPad[1] + gpCen[1] + gpZoom[1]) / 3.0).clamp(0.0, 1.0);
    final pOther = ((gpPad[2] + gpCen[2] + gpZoom[2]) / 3.0).clamp(0.0, 1.0);
    final totalCitrus = (pFruit + pLeaf).clamp(0.0, 1.0);

    // Orchard-aware validation: accepts mixed frames (green fruit surrounded by leaves)
    // as long as combined citrus evidence >= 0.65 and non-citrus probability <= 0.42.
    final isValidCitrus = totalCitrus >= minTotalCitrus && pOther <= maxOtherProb;

    if (!isValidCitrus) {
      sw.stop();
      return ScanResult(
        id: id,
        predictedLabel: 'not_citrus',
        confidence: pOther.clamp(0.0, 1.0),
        probabilities: const [],
        inferenceMs: sw.elapsedMilliseconds,
        imagePath: imagePath,
        isAssetImage: isAssetImage,
        timestamp: DateTime.now(),
        source: source,
        isCitrus: false,
        citrusScore: totalCitrus,
        partType: 'other',
        rejectionMessage: rejectMessage,
        meanLuminance: prep.meanLuminance,
      );
    }

    if (pLeaf >= pFruit) {
      // Primary: Citrus Leaf Disease Model (average pad-to-square + center-crop for stability!)
      final numClasses = _leafLabels.length;
      final outPad = await _runSingleModel(
        _leafModel,
        _leafInterpreter,
        prep.padTensor,
        numClasses,
      );

      final avgScores = List<double>.from(outPad);
      if (prep.hasDistinctCenterView) {
        final outCen = await _runSingleModel(
          _leafModel,
          _leafInterpreter,
          prep.centerTensor,
          numClasses,
        );
        for (var i = 0; i < numClasses; i++) {
          avgScores[i] = (avgScores[i] + outCen[i]) * 0.5;
        }
      }
      sw.stop();

      final preds = <ClassPrediction>[
        for (var i = 0; i < numClasses; i++)
          ClassPrediction(
            label: _leafLabels[i],
            probability: avgScores[i].clamp(0.0, 1.0),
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
        citrusScore: totalCitrus,
        partType: 'leaf',
        meanLuminance: prep.meanLuminance,
      );
    } else {
      // Secondary: Citrus Fruit Disease Model v4.1 (sharp-pore debiased, average pad + center 1.0)
      final numClasses = _fruitLabels.length;
      final outPad = await _runSingleModel(
        _fruitModel,
        _fruitInterpreter,
        prep.padTensor,
        numClasses,
      );

      final avgScores = List<double>.from(outPad);
      if (prep.hasDistinctCenterView) {
        final outCen = await _runSingleModel(
          _fruitModel,
          _fruitInterpreter,
          prep.centerTensor,
          numClasses,
        );
        for (var i = 0; i < numClasses; i++) {
          avgScores[i] = (avgScores[i] + outCen[i]) * 0.5;
        }
      }
      sw.stop();

      final preds = <ClassPrediction>[
        for (var i = 0; i < numClasses; i++)
          ClassPrediction(
            label: _fruitLabels[i],
            probability: avgScores[i].clamp(0.0, 1.0),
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
        citrusScore: totalCitrus,
        partType: 'fruit',
        meanLuminance: prep.meanLuminance,
      );
    }
  }

  @override
  void dispose() {
    _gatekeeperInterpreter?.close();
    _gatekeeperInterpreter = null;
    _leafInterpreter?.close();
    _leafInterpreter = null;
    _fruitInterpreter?.close();
    _fruitInterpreter = null;
    _gatekeeperModel?.close();
    _gatekeeperModel = null;
    _leafModel?.close();
    _leafModel = null;
    _fruitModel?.close();
    _fruitModel = null;
    _isReady = false;
  }
}

class _PreprocessRequest {
  final Uint8List bytes;
  const _PreprocessRequest({required this.bytes});
}

class _PreprocessOutput {
  final Float32List padTensor;
  final Float32List centerTensor;
  final Float32List zoomTensor;
  final bool hasDistinctCenterView;
  final double meanLuminance;
  const _PreprocessOutput({
    required this.padTensor,
    required this.centerTensor,
    required this.zoomTensor,
    required this.hasDistinctCenterView,
    required this.meanLuminance,
  });
}

List<double> _pixelRgbOnWhite(img.Pixel pixel) {
  final a = pixel.aNormalized.clamp(0.0, 1.0);
  final invA = 1.0 - a;
  return [
    ((pixel.rNormalized * 255.0) * a + 255.0 * invA).clamp(0.0, 255.0),
    ((pixel.gNormalized * 255.0) * a + 255.0 * invA).clamp(0.0, 255.0),
    ((pixel.bNormalized * 255.0) * a + 255.0 * invA).clamp(0.0, 255.0),
  ];
}

Float32List _imageToFlatTensor(img.Image resized) {
  const size = LiteRtClassifierService.inputSize;
  final out = Float32List(size * size * 3);
  int idx = 0;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final p = resized.getPixel(x, y);
      final a = p.aNormalized.clamp(0.0, 1.0);
      final invA = 1.0 - a;
      out[idx++] =
          ((p.rNormalized * 255.0) * a + 255.0 * invA).clamp(0.0, 255.0);
      out[idx++] =
          ((p.gNormalized * 255.0) * a + 255.0 * invA).clamp(0.0, 255.0);
      out[idx++] =
          ((p.bNormalized * 255.0) * a + 255.0 * invA).clamp(0.0, 255.0);
    }
  }
  return out;
}

List<List<List<List<double>>>> _flatTo4D(Float32List flat) {
  const size = LiteRtClassifierService.inputSize;
  int idx = 0;
  return [
    List.generate(
      size,
      (_) => List.generate(
        size,
        (_) {
          final r = flat[idx++];
          final g = flat[idx++];
          final b = flat[idx++];
          return [r, g, b];
        },
        growable: false,
      ),
      growable: false,
    ),
  ];
}

/// Flattens transparent PNG/WebP images onto solid white before resizing/cropping
/// so transparent cutouts (alpha=0) never turn pitch black RGB(0,0,0).
img.Image _flattenAlphaOnWhite(img.Image src) {
  if (src.numChannels < 4) return src;
  final white = img.Image(width: src.width, height: src.height);
  img.fill(white, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(white, src);
  return white;
}

/// Top-level isolate function: decodes bytes, fixes EXIF orientation, flattens alpha onto white,
/// and builds 3 views:
/// 1) aspect-preserving pad-to-square (never chops wide winged citrus leaves!)
/// 2) square center-crop 100% (balanced framing)
/// 3) square center-crop 75% (zooms onto round fruit when surrounded by orchard leaves!)
_PreprocessOutput _preprocessDualView(_PreprocessRequest req) {
  final decoded = img.decodeImage(req.bytes);
  if (decoded == null) {
    throw const FormatException('File gambar tidak dapat dibaca.');
  }
  final oriented = _flattenAlphaOnWhite(img.bakeOrientation(decoded));
  final w = oriented.width;
  final h = oriented.height;
  final isSquareish = (max(w, h) / max(1, min(w, h))) < 1.12;

  // View 1: center-crop 100% square
  final minSide = min(w, h);
  final cx = (w - minSide) ~/ 2;
  final cy = (h - minSide) ~/ 2;
  final cropped = img.copyCrop(
    oriented,
    x: cx,
    y: cy,
    width: minSide,
    height: minSide,
  );
  final centerResized = img.copyResize(
    cropped,
    width: LiteRtClassifierService.inputSize,
    height: LiteRtClassifierService.inputSize,
    interpolation: img.Interpolation.linear,
  );
  final centerTensor = _imageToFlatTensor(centerResized);

  // View 2: center-crop 75% square (drops surrounding orchard leaves for fruits on tree!)
  final zSide = (minSide * 0.75).round().clamp(32, minSide).toInt();
  final zx = (w - zSide) ~/ 2;
  final zy = (h - zSide) ~/ 2;
  final zCropped = img.copyCrop(
    oriented,
    x: zx,
    y: zy,
    width: zSide,
    height: zSide,
  );
  final zoomResized = img.copyResize(
    zCropped,
    width: LiteRtClassifierService.inputSize,
    height: LiteRtClassifierService.inputSize,
    interpolation: img.Interpolation.linear,
  );
  final zoomTensor = _imageToFlatTensor(zoomResized);

  // Mean luminance from alpha-flattened center view
  double lumSum = 0.0;
  for (var i = 0; i < centerTensor.length; i += 3) {
    lumSum += 0.299 * centerTensor[i] +
        0.587 * centerTensor[i + 1] +
        0.114 * centerTensor[i + 2];
  }
  final meanLum = lumSum /
      (LiteRtClassifierService.inputSize * LiteRtClassifierService.inputSize);

  if (isSquareish) {
    return _PreprocessOutput(
      padTensor: centerTensor,
      centerTensor: centerTensor,
      zoomTensor: zoomTensor,
      hasDistinctCenterView: false,
      meanLuminance: meanLum,
    );
  }

  // View 3: pad-to-square with border-average color (never distorts aspect ratio!)
  final maxSide = max(w, h);
  double rSum = 0, gSum = 0, bSum = 0;
  int sampleN = 0;
  for (var x = 0; x < w; x += max(1, w ~/ 16)) {
    final top = _pixelRgbOnWhite(oriented.getPixel(x, 0));
    final bot = _pixelRgbOnWhite(oriented.getPixel(x, h - 1));
    rSum += top[0] + bot[0];
    gSum += top[1] + bot[1];
    bSum += top[2] + bot[2];
    sampleN += 2;
  }
  final bgR = (rSum / max(1, sampleN)).round().clamp(0, 255).toInt();
  final bgG = (gSum / max(1, sampleN)).round().clamp(0, 255).toInt();
  final bgB = (bSum / max(1, sampleN)).round().clamp(0, 255).toInt();

  final padded = img.Image(width: maxSide, height: maxSide);
  img.fill(padded, color: img.ColorRgb8(bgR, bgG, bgB));
  img.compositeImage(
    padded,
    oriented,
    dstX: (maxSide - w) ~/ 2,
    dstY: (maxSide - h) ~/ 2,
  );
  final padResized = img.copyResize(
    padded,
    width: LiteRtClassifierService.inputSize,
    height: LiteRtClassifierService.inputSize,
    interpolation: img.Interpolation.linear,
  );
  final padTensor = _imageToFlatTensor(padResized);

  return _PreprocessOutput(
    padTensor: padTensor,
    centerTensor: centerTensor,
    zoomTensor: zoomTensor,
    hasDistinctCenterView: true,
    meanLuminance: meanLum,
  );
}
