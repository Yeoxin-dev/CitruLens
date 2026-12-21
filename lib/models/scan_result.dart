class ClassPrediction {
  final String label;
  final double probability;

  const ClassPrediction({
    required this.label,
    required this.probability,
  });

  Map<String, dynamic> toJson() => {
        'label': label,
        'probability': probability,
      };

  factory ClassPrediction.fromJson(Map<String, dynamic> json) =>
      ClassPrediction(
        label: json['label'] as String,
        probability: (json['probability'] as num).toDouble(),
      );
}

class ScanResult {
  final String id;
  final String predictedLabel;
  final double confidence;
  final List<ClassPrediction> probabilities;
  final int inferenceMs;
  final String imagePath;
  final bool isAssetImage;
  final DateTime timestamp;
  final String source; // 'camera' | 'gallery' | 'sample'
  final String note;
  final bool isCitrus;
  final double citrusScore;

  const ScanResult({
    required this.id,
    required this.predictedLabel,
    required this.confidence,
    required this.probabilities,
    required this.inferenceMs,
    required this.imagePath,
    required this.isAssetImage,
    required this.timestamp,
    required this.source,
    this.note = '',
    this.isCitrus = true,
    this.citrusScore = 1.0,
  });

  bool get isLowConfidence => isCitrus && confidence < 0.55;

  ScanResult copyWith({String? note, String? imagePath}) {
    return ScanResult(
      id: id,
      predictedLabel: predictedLabel,
      confidence: confidence,
      probabilities: probabilities,
      inferenceMs: inferenceMs,
      imagePath: imagePath ?? this.imagePath,
      isAssetImage: isAssetImage,
      timestamp: timestamp,
      source: source,
      note: note ?? this.note,
      isCitrus: isCitrus,
      citrusScore: citrusScore,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'predictedLabel': predictedLabel,
        'confidence': confidence,
        'probabilities': probabilities.map((e) => e.toJson()).toList(),
        'inferenceMs': inferenceMs,
        'imagePath': imagePath,
        'isAssetImage': isAssetImage,
        'timestamp': timestamp.toIso8601String(),
        'source': source,
        'note': note,
        'isCitrus': isCitrus,
        'citrusScore': citrusScore,
      };

  factory ScanResult.fromJson(Map<String, dynamic> json) => ScanResult(
        id: json['id'] as String,
        predictedLabel: json['predictedLabel'] as String,
        confidence: (json['confidence'] as num).toDouble(),
        probabilities: (json['probabilities'] as List<dynamic>)
            .map((e) => ClassPrediction.fromJson(e as Map<String, dynamic>))
            .toList(),
        inferenceMs: json['inferenceMs'] as int,
        imagePath: json['imagePath'] as String,
        isAssetImage: (json['isAssetImage'] as bool?) ?? false,
        timestamp: DateTime.parse(json['timestamp'] as String),
        source: (json['source'] as String?) ?? 'gallery',
        note: (json['note'] as String?) ?? '',
        isCitrus: (json['isCitrus'] as bool?) ??
            (json['predictedLabel'] != 'not_citrus'),
        citrusScore: (json['citrusScore'] as num?)?.toDouble() ?? 1.0,
      );
}
