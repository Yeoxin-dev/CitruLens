import 'dart:io';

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
  Future<void> initialize() async {
    _ready = true;
  }

  @override
  Future<ScanResult> classifyAsset(String assetPath) async {
    return ScanResult(
      id: 'test_1',
      predictedLabel: 'canker',
      confidence: 0.94,
      probabilities: const [
        ClassPrediction(label: 'canker', probability: 0.94),
        ClassPrediction(label: 'black_spot', probability: 0.03),
        ClassPrediction(label: 'greening', probability: 0.015),
        ClassPrediction(label: 'healthy', probability: 0.01),
        ClassPrediction(label: 'rotten_mold', probability: 0.005),
      ],
      inferenceMs: 38,
      imagePath: assetPath,
      isAssetImage: true,
      timestamp: DateTime(2026, 12, 21, 10, 30),
      source: 'sample',
    );
  }

  @override
  Future<ScanResult> classifyFile(File file, {required String source}) {
    return classifyAsset('assets/samples/sample_canker.jpg');
  }

  @override
  void dispose() {}
}

void main() {
  testWidgets('CitruLens loads offline, shows home UI, and switches tabs',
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

    // Return to Beranda & trigger offline sample scan
    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Kanker Jeruk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kanker Jeruk'));
    await tester.pumpAndSettle();

    expect(find.text('Hasil Analisis AI'), findsOneWidget);
    expect(find.text('38 ms'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Kanker Jeruk (Citrus Canker)'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Kanker Jeruk (Citrus Canker)'), findsOneWidget);
    expect(find.text('94%'), findsOneWidget);
  });

  testWidgets('ResultScreen shows non-citrus warning when object is not orange',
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
      find.text('Objek yang terdeteksi bukan jeruk'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Objek yang terdeteksi bukan jeruk'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Pindai Ulang Jeruk'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Pindai Ulang Jeruk'), findsOneWidget);
  });
}
