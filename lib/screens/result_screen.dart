import 'package:flutter/material.dart';
import '../models/disease_info.dart';
import '../models/scan_result.dart';
import '../theme/app_theme.dart';
import '../utils/date_format_id.dart';
import '../widgets/common_widgets.dart';

class ResultScreen extends StatefulWidget {
  final ScanResult result;
  final List<DiseaseInfo> diseases;
  final Future<void> Function(String id, String note)? onSaveNote;
  final VoidCallback? onScanAgain;

  const ResultScreen({
    super.key,
    required this.result,
    required this.diseases,
    this.onSaveNote,
    this.onScanAgain,
  });

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  int _selectedSection = 0;
  late TextEditingController _noteController;
  bool _savingNote = false;

  DiseaseInfo _diseaseFor(String label) {
    return widget.diseases.firstWhere(
      (d) => d.id == label,
      orElse: () => widget.diseases.first,
    );
  }

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(text: widget.result.note);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _saveNote() async {
    if (widget.onSaveNote == null) return;
    setState(() => _savingNote = true);
    await widget.onSaveNote!(widget.result.id, _noteController.text);
    if (!mounted) return;
    setState(() => _savingNote = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Catatan berhasil disimpan secara offline.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final res = widget.result;
    if (!res.isCitrus || res.predictedLabel == 'not_citrus') {
      return _buildNotCitrusScaffold(res);
    }
    final disease = _diseaseFor(res.predictedLabel);
    final pct = (res.confidence * 100).clamp(0.0, 100.0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hasil Analisis AI'),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: CitruColors.emeraldSoft,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.offline_bolt_rounded,
                  size: 14,
                  color: CitruColors.emerald,
                ),
                const SizedBox(width: 4),
                Text(
                  '${res.inferenceMs} ms',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: CitruColors.emerald,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // Photo preview card
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 1.15,
                  child: ScanImage(
                    path: res.imagePath,
                    isAsset: res.isAssetImage,
                    fit: BoxFit.cover,
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${sourceLabelId(res.source)} • ${formatTimestampId(res.timestamp)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Text(
                          '100% Offline',
                          style: TextStyle(
                            color: Color(0xFF86EFAC),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Low confidence advisory
          if (res.isLowConfidence) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: CitruColors.amberSoft,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: CitruColors.amber.withValues(alpha: 0.35),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.light_mode_outlined,
                    color: CitruColors.amber,
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tingkat keyakinan model di bawah 55%. Coba foto ulang lebih dekat pada kulit jeruk dengan cahaya terang dan fokus tajam.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF78350F),
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Primary Diagnosis Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SeverityBadge(
                        label: disease.isHealthy
                            ? 'Kondisi Sehat'
                            : 'Tingkat: ${disease.severity}',
                        color: disease.accentColor,
                        backgroundColor: disease.bgColor,
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: CitruColors.surfaceWarm,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          disease.pathogenType,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CitruColors.inkMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              disease.nameId,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: CitruColors.ink,
                                letterSpacing: -0.5,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              disease.scientificName,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontStyle: FontStyle.italic,
                                color: CitruColors.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _ConfidenceRing(
                        value: res.confidence,
                        color: disease.accentColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    disease.summary,
                    style: const TextStyle(
                      fontSize: 14,
                      color: CitruColors.ink,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: disease.isHealthy
                          ? CitruColors.emeraldSoft
                          : CitruColors.surfaceWarm,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          disease.isHealthy
                              ? Icons.verified_rounded
                              : Icons.health_and_safety_outlined,
                          size: 18,
                          color: disease.accentColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            disease.consumptionSafety,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: CitruColors.ink,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Keyakinan AI: ${pct.toStringAsFixed(1)}% • Dieksekusi lokal via LiteRT MobileNetV2',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: CitruColors.inkLight,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Probability Breakdown
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Distribusi Probabilitas AI',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: CitruColors.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...res.probabilities.map((pred) {
                    final info = _diseaseFor(pred.label);
                    final isTop = pred.label == res.predictedLabel;
                    final probPct = (pred.probability * 100).clamp(0.0, 100.0);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                info.shortName,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight:
                                      isTop ? FontWeight.w700 : FontWeight.w500,
                                  color: isTop
                                      ? CitruColors.ink
                                      : CitruColors.inkMuted,
                                ),
                              ),
                              Text(
                                '${probPct.toStringAsFixed(1)}%',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: isTop
                                      ? info.accentColor
                                      : CitruColors.inkMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: pred.probability.clamp(0.0, 1.0),
                              minHeight: 8,
                              backgroundColor: CitruColors.surfaceWarm,
                              valueColor: AlwaysStoppedAnimation(
                                isTop
                                    ? info.accentColor
                                    : CitruColors.inkLight.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Guidance tabs
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _tabPill(0, 'Gejala', Icons.visibility_outlined),
                const SizedBox(width: 8),
                _tabPill(1, 'Penanganan', Icons.healing_outlined),
                const SizedBox(width: 8),
                _tabPill(2, 'Pencegahan', Icons.shield_outlined),
                const SizedBox(width: 8),
                _tabPill(3, 'Penyebab', Icons.bug_report_outlined),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: _buildGuidanceContent(disease),
            ),
          ),
          const SizedBox(height: 16),

          // Optional offline field note
          if (widget.onSaveNote != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Catatan Kebun / Lapangan',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: CitruColors.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _noteController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText:
                            'Contoh: Blok B pohon #12, sudah mulai pemangkasan...',
                        hintStyle: const TextStyle(
                          fontSize: 13,
                          color: CitruColors.inkLight,
                        ),
                        filled: true,
                        fillColor: CitruColors.background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: _savingNote ? null : _saveNote,
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: Text(
                          _savingNote ? 'Menyimpan...' : 'Simpan Catatan',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          if (widget.onScanAgain != null)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onScanAgain!();
                },
                icon: const Icon(Icons.center_focus_strong_rounded),
                label: const Text('Pindai Jeruk Lainnya'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tabPill(int index, String label, IconData icon) {
    final active = _selectedSection == index;
    return ChoiceChip(
      selected: active,
      onSelected: (_) => setState(() => _selectedSection = index),
      avatar: Icon(
        icon,
        size: 16,
        color: active ? Colors.white : CitruColors.forest,
      ),
      label: Text(label),
      selectedColor: CitruColors.forest,
      backgroundColor: CitruColors.surface,
      side: BorderSide(
        color: active ? CitruColors.forest : CitruColors.border,
      ),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: active ? Colors.white : CitruColors.ink,
      ),
      showCheckmark: false,
    );
  }

  Widget _buildGuidanceContent(DiseaseInfo d) {
    if (_selectedSection == 0) {
      return _bulletList('Gejala Visual Khas', d.symptoms, CitruColors.forest);
    } else if (_selectedSection == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bulletList(
            'Pengendalian Organik & Kultur Teknis',
            d.organicTreatment,
            CitruColors.emerald,
          ),
          const SizedBox(height: 16),
          _bulletList(
            'Pengendalian Kimia / Terpadu',
            d.chemicalTreatment,
            CitruColors.amber,
          ),
        ],
      );
    } else if (_selectedSection == 2) {
      return _bulletList(
        'Langkah Pencegahan & Pascapanen',
        d.prevention,
        CitruColors.emerald,
      );
    } else {
      return _bulletList(
        'Penyebab & Faktor Pemicu',
        d.causes,
        CitruColors.danger,
      );
    }
  }

  Widget _bulletList(String title, List<String> items, Color dotColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: CitruColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        ...items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: CitruColors.ink,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNotCitrusScaffold(ScanResult res) {
    final citrusPct = (res.citrusScore * 100).clamp(0.0, 100.0);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hasil Pemindaian'),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: CitruColors.surfaceWarm,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.offline_bolt_rounded,
                  size: 14,
                  color: CitruColors.inkMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  '${res.inferenceMs} ms',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: CitruColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 1.15,
                  child: ScanImage(
                    path: res.imagePath,
                    isAsset: res.isAssetImage,
                    fit: BoxFit.cover,
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${sourceLabelId(res.source)} • ${formatTimestampId(res.timestamp)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: CitruColors.danger,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Text(
                          'Bukan Jeruk',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: CitruColors.dangerSoft,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: CitruColors.danger.withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: CitruColors.danger.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.block_rounded,
                        color: CitruColors.danger,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Objek yang terdeteksi bukan jeruk',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF7F1D1D),
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Filter AI offline CitruLens (skor kemiripan jeruk: ${citrusPct.toStringAsFixed(1)}%) mendeteksi bahwa foto ini bukan buah jeruk/lemon, sehingga analisis penyakit tidak dijalankan agar hasil tidak salah.',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFF7F1D1D),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: _bulletList(
                'Tips agar jeruk terdeteksi dengan tepat',
                const [
                  'Pastikan objek utama di tengah foto adalah buah jeruk, jeruk nipis, atau lemon.',
                  'Dekatkan kamera sehingga buah jeruk memenuhi sebagian besar bingkai kuning.',
                  'Gunakan pencahayaan terang dan fokus tajam pada permukaan kulit buah.',
                  'Hindari memotret layar monitor, dinding, tangan saja, atau buah lain selain jeruk.',
                ],
                CitruColors.citrus,
              ),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                widget.onScanAgain?.call();
              },
              icon: const Icon(Icons.camera_alt_rounded),
              label: const Text('Pindai Ulang Jeruk'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Kembali ke Beranda'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfidenceRing extends StatelessWidget {
  final double value;
  final Color color;

  const _ConfidenceRing({required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final pct = (value * 100).round();
    return SizedBox(
      width: 68,
      height: 68,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: value.clamp(0.0, 1.0),
            strokeWidth: 7,
            backgroundColor: CitruColors.surfaceWarm,
            valueColor: AlwaysStoppedAnimation(color),
            strokeCap: StrokeCap.round,
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const Text(
                'cocok',
                style: TextStyle(
                  fontSize: 9.5,
                  color: CitruColors.inkMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
