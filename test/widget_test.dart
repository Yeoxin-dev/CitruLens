import 'dart:typed_data';

import 'package:citrulens/main.dart';
import 'package:citrulens/models/scan_result.dart';
import 'package:citrulens/screens/result_screen.dart';
import 'package:citrulens/services/classifier_service.dart';
import 'package:citrulens/services/history_storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeClassifier implements CitrusClassifier {
  bool _ready = false;

  @override
  bool get isReady => _ready;

  @override
  String? get loadError => null;

  @override
  List<String> get labels =>
      const ['black_spot', 'canker', 'greening', 'healthy', 'rotten_mold'];

  @override
  List<String> get leafLabels =>
      const ['black_spot', 'canker', 'greening', 'healthy'];

  @override
  Future<void> initialize() async {
    _ready = true;
  }

  @override
  Future<ScanResult> classifyAsset(String assetPath) async {
    final isLeaf = assetPath.contains('sample_leaf_');
    return ScanResult(
      id: isLeaf ? 'leaf_test_1' : 'fruit_test_1',
      predictedLabel: 'canker',
      confidence: 0.94,
      probabilities: const [
        ClassPrediction(label: 'canker', probability: 0.94),
        ClassPrediction(label: 'black_spot', probability: 0.03),
        ClassPrediction(label: 'greening', probability: 0.02),
        ClassPrediction(label: 'healthy', probability: 0.01),
      ],
      inferenceMs: 38,
      imagePath: assetPath,
      isAssetImage: true,
      timestamp: DateTime(2026, 12, 21, 10, 30),
      source: 'sample',
      partType: isLeaf ? 'leaf' : 'fruit',
    );
  }

  @override
  Future<ScanResult> classifyBytes(
    Uint8List bytes, {
    required String imagePath,
    required String source,
  }) {
    return classifyAsset('assets/samples/sample_leaf_canker.jpg');
  }

  @override
  Future<ScanResult> confirmWithFruitBytes(
    ScanResult primaryLeaf,
    Uint8List fruitBytes, {
    required String fruitPath,
    required String source,
  }) async {
    return ScanResult(
      id: 'fused_1',
      predictedLabel: primaryLeaf.predictedLabel,
      confidence: 0.96,
      probabilities: primaryLeaf.probabilities,
      inferenceMs: primaryLeaf.inferenceMs + 42,
      imagePath: primaryLeaf.imagePath,
      isAssetImage: primaryLeaf.isAssetImage,
      timestamp: DateTime(2026, 12, 21, 10, 31),
      source: source,
      partType: 'leaf',
      isConfirmedWithFruit: true,
      secondaryFruitLabel: 'canker',
      secondaryFruitConfidence: 0.92,
      secondaryFruitImagePath: 'assets/samples/sample_canker.jpg',
      secondaryFruitIsAsset: true,
      agreementStatus: 'agreed',
    );
  }

  @override
  void dispose() {}
}

void main() {
  testWidgets('CitruLens v2.0 loads offline, shows leaf-first UI, and scans leaf',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      CitruLensApp(
        classifier: _FakeClassifier(),
        historyService: HistoryStorageService(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CitruLens'), findsOneWidget);
    expect(find.text('Offline Siap'), findsOneWidget);
    expect(find.text('Pindai HP'), findsOneWidget);
    expect(find.text('Upload Foto'), findsOneWidget);
    expect(find.text('Uji Cepat Daun (Primer)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Uji Cepat Sampel Offline'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Uji Cepat Sampel Offline'), findsOneWidget);

    // Switch to Kamus tab
    await tester.tap(find.text('Kamus'));
    await tester.pumpAndSettle();
    expect(find.text('Kamus Penyakit Jeruk'), findsOneWidget);
    expect(find.textContaining('Bintik Hitam'), findsWidgets);

    // Switch to Riwayat tab
    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.text('Riwayat Pindai'), findsOneWidget);

    // Return to Beranda & trigger primary LEAF offline sample scan
    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Daun Kanker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daun Kanker'));
    await tester.pumpAndSettle();

    expect(find.text('Hasil Analisis AI'), findsOneWidget);
    expect(find.text('38 ms'), findsOneWidget);
    expect(find.text('Daun (Primer)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Tahap 1 (Primer): Analisis Daun Selesai'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      find.text('Tahap 1 (Primer): Analisis Daun Selesai'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Kanker Jeruk (Citrus Canker)'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Kanker Jeruk (Citrus Canker)'), findsOneWidget);
    expect(find.text('94%'), findsOneWidget);
  });

  testWidgets('ResultScreen shows Gatekeeper v4 rejection message',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ResultScreen(
                        result: ScanResult(
                          id: 'nc_1',
                          predictedLabel: 'not_citrus',
                          confidence: 0.99,
                          probabilities: const [],
                          inferenceMs: 42,
                          imagePath: 'assets/samples/sample_healthy.jpg',
                          isAssetImage: true,
                          timestamp: DateTime(2026, 12, 21, 10, 45),
                          source: 'camera',
                          isCitrus: false,
                          citrusScore: 0.012,
                          partType: 'other',
                          rejectionMessage:
                              LiteRtClassifierService.rejectMessage,
                        ),
                        diseases: const [],
                      ),
                    ),
                  );
                },
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();

    expect(find.text('Bukan Jeruk'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(LiteRtClassifierService.rejectMessage),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text(LiteRtClassifierService.rejectMessage), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Foto Ulang Daun / Buah Jeruk'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Foto Ulang Daun / Buah Jeruk'), findsOneWidget);
  });
}
