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
  final String partType; // 'leaf' | 'fruit' | 'other'
  final bool isConfirmedWithFruit;
  final String? secondaryFruitLabel;
  final double? secondaryFruitConfidence;
  final String? secondaryFruitImagePath;
  final bool secondaryFruitIsAsset;
  final String agreementStatus; // 'none' | 'agreed' | 'mixed' | 'fruit_only_rot'
  final String? rejectionMessage;
  final double? meanLuminance;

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
    this.partType = 'fruit',
    this.isConfirmedWithFruit = false,
    this.secondaryFruitLabel,
    this.secondaryFruitConfidence,
    this.secondaryFruitImagePath,
    this.secondaryFruitIsAsset = false,
    this.agreementStatus = 'none',
    this.rejectionMessage,
    this.meanLuminance,
  });

  bool get isLeaf => partType == 'leaf';
  bool get isFruit => partType == 'fruit';
  bool get isLowConfidence => isCitrus && confidence < 0.55;

  ScanResult copyWith({
    String? note,
    String? imagePath,
    String? secondaryFruitImagePath,
  }) {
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
      partType: partType,
      isConfirmedWithFruit: isConfirmedWithFruit,
      secondaryFruitLabel: secondaryFruitLabel,
      secondaryFruitConfidence: secondaryFruitConfidence,
      secondaryFruitImagePath:
          secondaryFruitImagePath ?? this.secondaryFruitImagePath,
      secondaryFruitIsAsset: secondaryFruitIsAsset,
      agreementStatus: agreementStatus,
      rejectionMessage: rejectionMessage,
      meanLuminance: meanLuminance,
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
        'partType': partType,
        'isConfirmedWithFruit': isConfirmedWithFruit,
        'secondaryFruitLabel': secondaryFruitLabel,
        'secondaryFruitConfidence': secondaryFruitConfidence,
        'secondaryFruitImagePath': secondaryFruitImagePath,
        'secondaryFruitIsAsset': secondaryFruitIsAsset,
        'agreementStatus': agreementStatus,
        'rejectionMessage': rejectionMessage,
        'meanLuminance': meanLuminance,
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
        partType: (json['partType'] as String?) ??
            ((json['predictedLabel'] == 'not_citrus') ? 'other' : 'fruit'),
        isConfirmedWithFruit: (json['isConfirmedWithFruit'] as bool?) ?? false,
        secondaryFruitLabel: json['secondaryFruitLabel'] as String?,
        secondaryFruitConfidence:
            (json['secondaryFruitConfidence'] as num?)?.toDouble(),
        secondaryFruitImagePath: json['secondaryFruitImagePath'] as String?,
        secondaryFruitIsAsset:
            (json['secondaryFruitIsAsset'] as bool?) ?? false,
        agreementStatus: (json['agreementStatus'] as String?) ?? 'none',
        rejectionMessage: json['rejectionMessage'] as String?,
        meanLuminance: (json['meanLuminance'] as num?)?.toDouble(),
      );
}
