import 'package:flutter/material.dart';
import '../models/disease_info.dart';
import '../models/model_info.dart';
import '../theme/app_theme.dart';

class ModelInfoSheet extends StatelessWidget {
  final ModelInfo? modelInfo;
  final bool isReady;
  final String? loadError;
  final List<DiseaseInfo> diseases;

  const ModelInfoSheet({
    super.key,
    required this.modelInfo,
    required this.isReady,
    required this.loadError,
    required this.diseases,
  });

  @override
  Widget build(BuildContext context) {
    final info = modelInfo;
    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, controller) {
        return Container(
          decoration: const BoxDecoration(
            color: CitruColors.background,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: CitruColors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: CitruColors.forest,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.memory_rounded,
                            color: Color(0xFFFBBF24),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Spesifikasi Model AI Offline',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: CitruColors.ink,
                                ),
                              ),
                              Text(
                                info?.modelName ?? 'CitruLens MobileNetV2',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: CitruColors.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isReady
                            ? CitruColors.emeraldSoft
                            : CitruColors.dangerSoft,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isReady
                              ? CitruColors.emerald.withValues(alpha: 0.25)
                              : CitruColors.danger.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isReady
                                ? Icons.offline_pin_rounded
                                : Icons.error_outline_rounded,
                            color: isReady
                                ? CitruColors.emerald
                                : CitruColors.danger,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isReady
                                  ? 'Model aktif & tertanam di perangkat. Pemindaian berjalan 100% offline tanpa izin internet.'
                                  : (loadError ?? 'Model belum dimuat.'),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isReady
                                    ? CitruColors.forest
                                    : CitruColors.danger,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (info != null) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              _specRow('Tahap 1 (Gatekeeper v6)', 'MobileNetV3-S INT8 3-view (99.3%, 1.15 MB)'),
                              _divider(),
                              _specRow('Tahap 2a (Daun Primer)', 'MobileNetV3-S INT8 (79.8–83.5%, 1.16 MB)'),
                              _divider(),
                              _specRow('Tahap 2b (Buah Sekunder)', 'MobileNetV2 v4.1 FP16 (97.5%, hijau 93.8%)'),
                              _divider(),
                              _specRow('Runtime Mobile', 'LiteRT / TFLite (XNNPACK OK)'),
                              _divider(),
                              _specRow(
                                'Total Ukuran 3 Model',
                                '7.03 MB',
                              ),
                              _divider(),
                              _specRow(
                                'Resolusi Input',
                                '${info.inputSize[0]} × ${info.inputSize[1]} RGB',
                              ),
                              _divider(),
                              _specRow(
                                'Jumlah Dataset Buah',
                                '${info.totalImages} foto kulit jeruk',
                              ),
                              _divider(),
                              _specRow(
                                'Akurasi Gatekeeper v6',
                                '99.3% (FPR@0.65: 0.6%)',
                                highlight: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Performa per Kelas (Data Uji)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: CitruColors.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: info.classes.map((cls) {
                              final metric = info.perClassMetrics[cls];
                              final f1 = (metric?['f1'] ?? 0) * 100;
                              final infoObj = diseases.firstWhere(
                                (d) => d.id == cls,
                                orElse: () => diseases.first,
                              );
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          infoObj.shortName,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: CitruColors.ink,
                                          ),
                                        ),
                                        Text(
                                          'F1 ${f1.toStringAsFixed(1)}%',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: CitruColors.emerald,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(99),
                                      child: LinearProgressIndicator(
                                        value: (f1 / 100).clamp(0.0, 1.0),
                                        minHeight: 7,
                                        backgroundColor:
                                            CitruColors.surfaceWarm,
                                        valueColor:
                                            const AlwaysStoppedAnimation(
                                          CitruColors.emerald,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: CitruColors.surfaceWarm,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        'Catatan akurasi: Hasil AI adalah alat bantu identifikasi awal berbasis citra permukaan kulit jeruk. Pencahayaan cukup dan foto fokus jarak dekat akan meningkatkan akurasi.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: CitruColors.inkMuted,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _specRow(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: CitruColors.inkMuted,
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                color: highlight ? CitruColors.emerald : CitruColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() =>
      const Divider(height: 1, thickness: 1, color: CitruColors.surfaceWarm);
}
