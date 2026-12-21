import 'package:flutter/material.dart';
import '../models/disease_info.dart';
import '../models/scan_result.dart';
import '../theme/app_theme.dart';
import '../utils/date_format_id.dart';
import '../widgets/common_widgets.dart';

class HistoryScreen extends StatefulWidget {
  final List<ScanResult> history;
  final List<DiseaseInfo> diseases;
  final void Function(ScanResult result) onOpenResult;
  final Future<void> Function(ScanResult result) onDelete;
  final Future<void> Function() onClearAll;

  const HistoryScreen({
    super.key,
    required this.history,
    required this.diseases,
    required this.onOpenResult,
    required this.onDelete,
    required this.onClearAll,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _filter = 'all';

  DiseaseInfo _diseaseFor(String label) {
    return widget.diseases.firstWhere(
      (d) => d.id == label,
      orElse: () => widget.diseases.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.history.length;
    final healthyCount =
        widget.history.where((e) => e.predictedLabel == 'healthy').length;
    final infectedCount = total - healthyCount;

    final filtered = _filter == 'all'
        ? widget.history
        : widget.history.where((e) => e.predictedLabel == _filter).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Pindai'),
        actions: [
          if (widget.history.isNotEmpty)
            IconButton(
              tooltip: 'Hapus semua riwayat',
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Hapus semua riwayat?'),
                    content: const Text(
                      'Seluruh hasil pemindaian yang tersimpan secara offline akan dihapus.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Batal'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: CitruColors.danger,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Hapus'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await widget.onClearAll();
                }
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          if (total > 0) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Row(
                children: [
                  _statTile('Total', '$total', CitruColors.forest),
                  const SizedBox(width: 10),
                  _statTile('Sehat', '$healthyCount', CitruColors.emerald),
                  const SizedBox(width: 10),
                  _statTile('Bergejala', '$infectedCount', CitruColors.citrus),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _filterChip('all', 'Semua'),
                  ...widget.diseases.map((d) => _filterChip(d.id, d.shortName)),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              color: CitruColors.surfaceWarm,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Icon(
                              Icons.history_rounded,
                              size: 32,
                              color: CitruColors.inkLight,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            total == 0
                                ? 'Belum Ada Riwayat Pindai'
                                : 'Tidak ada hasil untuk filter ini',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: CitruColors.ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Semua hasil scan disimpan lokal di perangkat Anda dan dapat dibuka kapan saja tanpa internet.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: CitruColors.inkMuted,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = filtered[index];
                      final d = _diseaseFor(item.predictedLabel);
                      final pct = (item.confidence * 100).toStringAsFixed(1);
                      return Dismissible(
                        key: ValueKey(item.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          decoration: BoxDecoration(
                            color: CitruColors.dangerSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Icon(
                            Icons.delete_rounded,
                            color: CitruColors.danger,
                          ),
                        ),
                        onDismissed: (_) => widget.onDelete(item),
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => widget.onOpenResult(item),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: SizedBox(
                                      width: 68,
                                      height: 68,
                                      child: ScanImage(
                                        path: item.imagePath,
                                        isAsset: item.isAssetImage,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                d.shortName,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                  color: CitruColors.ink,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              '$pct%',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                                color: d.accentColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${sourceLabelId(item.source)} • ${formatTimestampId(item.timestamp)}',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: CitruColors.inkMuted,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            SeverityBadge(
                                              label: d.severity,
                                              color: d.accentColor,
                                              backgroundColor: d.bgColor,
                                              compact: true,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              '${item.inferenceMs} ms',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: CitruColors.inkLight,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statTile(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: CitruColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: CitruColors.border),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: CitruColors.inkMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String id, String label) {
    final active = _filter == id;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        onSelected: (_) => setState(() => _filter = id),
        selectedColor: CitruColors.forest,
        backgroundColor: CitruColors.surface,
        showCheckmark: false,
        side: BorderSide(
          color: active ? CitruColors.forest : CitruColors.border,
        ),
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: active ? Colors.white : CitruColors.ink,
        ),
      ),
    );
  }
}
