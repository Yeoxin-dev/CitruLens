import 'package:flutter/material.dart';
import '../models/disease_info.dart';
import '../models/model_info.dart';
import '../models/scan_result.dart';
import '../theme/app_theme.dart';
import '../utils/date_format_id.dart';
import '../widgets/common_widgets.dart';

class HomeScreen extends StatelessWidget {
  final bool modelReady;
  final String? modelError;
  final ModelInfo? modelInfo;
  final List<DiseaseInfo> diseases;
  final List<ScanResult> recentHistory;
  final bool isAnalyzing;
  final VoidCallback onTapScanCamera;
  final VoidCallback onTapUploadGallery;
  final void Function(String assetPath) onTapSample;
  final void Function(ScanResult result) onOpenResult;
  final VoidCallback onOpenModelInfo;
  final VoidCallback onOpenAllHistory;

  const HomeScreen({
    super.key,
    required this.modelReady,
    required this.modelError,
    required this.modelInfo,
    required this.diseases,
    required this.recentHistory,
    required this.isAnalyzing,
    required this.onTapScanCamera,
    required this.onTapUploadGallery,
    required this.onTapSample,
    required this.onOpenResult,
    required this.onOpenModelInfo,
    required this.onOpenAllHistory,
  });

  DiseaseInfo _diseaseFor(String label) {
    return diseases.firstWhere(
      (d) => d.id == label,
      orElse: () => diseases.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final accPct = modelInfo != null
        ? '${(modelInfo!.testAccuracyTflite * 100).toStringAsFixed(1)}%'
        : '—';
    final sizeLabel = modelInfo != null
        ? '${modelInfo!.fileSizeMb.toStringAsFixed(1)} MB'
        : '—';

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            // Header
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/images/citrulens_logo.png',
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CitruLens',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: CitruColors.ink,
                          letterSpacing: -0.5,
                        ),
                      ),
                      Text(
                        'Deteksi Penyakit Jeruk • Daun & Buah',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: CitruColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: onOpenModelInfo,
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: modelReady
                          ? CitruColors.emeraldSoft
                          : CitruColors.amberSoft,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: modelReady
                            ? CitruColors.emerald.withValues(alpha: 0.25)
                            : CitruColors.amber.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: modelReady
                                ? CitruColors.emerald
                                : CitruColors.amber,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          modelReady ? 'Offline Siap' : 'Memuat...',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: modelReady
                                ? CitruColors.forest
                                : const Color(0xFF92400E),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Hero Scan Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF17412F),
                    Color(0xFF0E291E),
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.offline_pin_rounded,
                          size: 14,
                          color: Color(0xFFFBBF24),
                        ),
                        SizedBox(width: 6),
                        Text(
                          '100% Tanpa Koneksi Internet',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Scan daun jeruk dulu, konfirmasi lewat buahnya',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Gatekeeper v6 (tahan latar kebun, putih & buah hijau) otomatis mengenali daun jeruk (primer), buah jeruk (sekunder), atau menolak benda asing offline.',
                    style: TextStyle(
                      color: Color(0xFFD1DBD5),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isAnalyzing ? null : onTapScanCamera,
                          icon: const Icon(Icons.camera_alt_rounded, size: 19),
                          label: const Text('Pindai HP'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isAnalyzing ? null : onTapUploadGallery,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.08),
                          ),
                          icon: const Icon(
                            Icons.upload_rounded,
                            size: 19,
                          ),
                          label: const Text('Upload Foto'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Model quick stats strip
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onOpenModelInfo,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: [
                      _miniMetric('Akurasi Uji', accPct, CitruColors.emerald),
                      _vDivider(),
                      _miniMetric(
                        'Kelas Deteksi',
                        '${diseases.length} kondisi',
                        CitruColors.forest,
                      ),
                      _vDivider(),
                      _miniMetric('Ukuran AI', sizeLabel, CitruColors.citrus),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: CitruColors.inkLight,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),

            // Offline quick-test LEAF samples (Primary)
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Uji Cepat Daun (Primer)',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: CitruColors.ink,
                    letterSpacing: -0.2,
                  ),
                ),
                Text(
                  'Ketuk untuk scan',
                  style: TextStyle(
                    fontSize: 12,
                    color: CitruColors.emerald,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 124,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: const [
                  ('assets/samples/sample_leaf_black_spot.jpg', 'Daun Bintik'),
                  ('assets/samples/sample_leaf_canker.jpg', 'Daun Kanker'),
                  ('assets/samples/sample_leaf_greening.jpg', 'Daun CVPD'),
                  ('assets/samples/sample_leaf_healthy.jpg', 'Daun Sehat'),
                ].map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: GestureDetector(
                      onTap: isAnalyzing ? null : () => onTapSample(item.$1),
                      child: Container(
                        width: 104,
                        decoration: BoxDecoration(
                          color: CitruColors.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: CitruColors.emerald.withValues(alpha: 0.35),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: ScanImage(path: item.$1, isAsset: true),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 7,
                              ),
                              child: Text(
                                item.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w700,
                                  color: CitruColors.forest,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 20),

            // Offline quick-test samples (Fruit secondary)
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Uji Cepat Sampel Offline',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: CitruColors.ink,
                    letterSpacing: -0.2,
                  ),
                ),
                Text(
                  'Ketuk untuk scan',
                  style: TextStyle(
                    fontSize: 12,
                    color: CitruColors.inkMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 132,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: diseases.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, idx) {
                  final d = diseases[idx];
                  return GestureDetector(
                    onTap: isAnalyzing ? null : () => onTapSample(d.sampleAsset),
                    child: Container(
                      width: 106,
                      decoration: BoxDecoration(
                        color: CitruColors.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: CitruColors.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: ScanImage(
                              path: d.sampleAsset,
                              isAsset: true,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            child: Text(
                              d.shortName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: CitruColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 22),

            // Recent history
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Pemindaian Terakhir',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: CitruColors.ink,
                    letterSpacing: -0.2,
                  ),
                ),
                if (recentHistory.isNotEmpty)
                  TextButton(
                    onPressed: onOpenAllHistory,
                    child: const Text(
                      'Lihat Semua',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: CitruColors.emerald,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (recentHistory.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: CitruColors.citrusSoft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.document_scanner_outlined,
                          color: CitruColors.citrus,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Belum ada hasil pindai',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: CitruColors.ink,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Coba pindai foto jeruk atau ketuk salah satu sampel di atas.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: CitruColors.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...recentHistory.take(3).map((item) {
                final d = _diseaseFor(item.predictedLabel);
                final pct = (item.confidence * 100).toStringAsFixed(1);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onOpenResult(item),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox(
                                width: 58,
                                height: 58,
                                child: ScanImage(
                                  path: item.imagePath,
                                  isAsset: item.isAssetImage,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    d.shortName,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: CitruColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    formatTimestampId(item.timestamp),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: CitruColors.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '$pct%',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: d.accentColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                SeverityBadge(
                                  label: d.severity,
                                  color: d.accentColor,
                                  backgroundColor: d.bgColor,
                                  compact: true,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _miniMetric(String label, String value, Color valueColor) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: CitruColors.inkMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _vDivider() => Container(
        width: 1,
        height: 28,
        color: CitruColors.border,
      );
}
