import 'package:flutter/material.dart';
import '../models/disease_info.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class EncyclopediaScreen extends StatefulWidget {
  final List<DiseaseInfo> diseases;
  final void Function(String assetPath)? onTrySample;

  const EncyclopediaScreen({
    super.key,
    required this.diseases,
    this.onTrySample,
  });

  @override
  State<EncyclopediaScreen> createState() => _EncyclopediaScreenState();
}

class _EncyclopediaScreenState extends State<EncyclopediaScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.diseases.where((d) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return d.nameId.toLowerCase().contains(q) ||
          d.scientificName.toLowerCase().contains(q) ||
          d.pathogenType.toLowerCase().contains(q) ||
          d.summary.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kamus Penyakit Jeruk'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: 'Cari penyakit, jamur, atau bakteri...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              filled: true,
              fillColor: CitruColors.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: CitruColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: CitruColors.border),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${filtered.length} kondisi kulit jeruk tersedia offline',
            style: const TextStyle(
              fontSize: 12.5,
              color: CitruColors.inkMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          ...filtered.map(
            (d) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _openDetail(context, d),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SizedBox(
                            width: 78,
                            height: 78,
                            child: ScanImage(
                              path: d.sampleAsset,
                              isAsset: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SeverityBadge(
                                label: d.severity,
                                color: d.accentColor,
                                backgroundColor: d.bgColor,
                                compact: true,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                d.nameId,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: CitruColors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                d.scientificName,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic,
                                  color: CitruColors.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                d.summary,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: CitruColors.inkMuted,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: CitruColors.inkLight,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openDetail(BuildContext context, DiseaseInfo d) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, controller) => Container(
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
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: AspectRatio(
                        aspectRatio: 1.5,
                        child: ScanImage(path: d.sampleAsset, isAsset: true),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        SeverityBadge(
                          label: d.severity,
                          color: d.accentColor,
                          backgroundColor: d.bgColor,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          d.pathogenType,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: CitruColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      d.nameId,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: CitruColors.ink,
                      ),
                    ),
                    Text(
                      d.scientificName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontStyle: FontStyle.italic,
                        color: CitruColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      d.summary,
                      style: const TextStyle(
                        fontSize: 14,
                        color: CitruColors.ink,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _detailSection('Gejala Visual', d.symptoms, CitruColors.forest),
                    _detailSection(
                      'Penyebab & Penularan',
                      d.causes,
                      CitruColors.danger,
                    ),
                    _detailSection(
                      'Penanganan Organik',
                      d.organicTreatment,
                      CitruColors.emerald,
                    ),
                    _detailSection(
                      'Penanganan Kimia',
                      d.chemicalTreatment,
                      CitruColors.amber,
                    ),
                    _detailSection(
                      'Pencegahan',
                      d.prevention,
                      CitruColors.emerald,
                    ),
                    const SizedBox(height: 12),
                    if (widget.onTrySample != null)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            widget.onTrySample!(d.sampleAsset);
                          },
                          icon: const Icon(Icons.auto_awesome_rounded),
                          label: const Text('Uji AI pada Sampel Ini'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailSection(String title, List<String> items, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: CitruColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              ...items.map(
                (t) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 6),
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          t,
                          style: const TextStyle(
                            fontSize: 13,
                            color: CitruColors.ink,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
