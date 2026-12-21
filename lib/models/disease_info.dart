import 'dart:convert';
import 'package:flutter/services.dart';

class DiseaseInfo {
  final String id;
  final String nameId;
  final String shortName;
  final String scientificName;
  final String pathogenType;
  final String severity;
  final int severityLevel;
  final bool isHealthy;
  final String sampleAsset;
  final Color accentColor;
  final Color bgColor;
  final String summary;
  final List<String> symptoms;
  final List<String> causes;
  final List<String> organicTreatment;
  final List<String> chemicalTreatment;
  final List<String> prevention;
  final String consumptionSafety;

  const DiseaseInfo({
    required this.id,
    required this.nameId,
    required this.shortName,
    required this.scientificName,
    required this.pathogenType,
    required this.severity,
    required this.severityLevel,
    required this.isHealthy,
    required this.sampleAsset,
    required this.accentColor,
    required this.bgColor,
    required this.summary,
    required this.symptoms,
    required this.causes,
    required this.organicTreatment,
    required this.chemicalTreatment,
    required this.prevention,
    required this.consumptionSafety,
  });

  factory DiseaseInfo.fromJson(Map<String, dynamic> json) {
    return DiseaseInfo(
      id: json['id'] as String,
      nameId: json['nameId'] as String,
      shortName: json['shortName'] as String,
      scientificName: json['scientificName'] as String,
      pathogenType: json['pathogenType'] as String,
      severity: json['severity'] as String,
      severityLevel: json['severityLevel'] as int,
      isHealthy: json['isHealthy'] as bool,
      sampleAsset: json['sampleAsset'] as String,
      accentColor: _parseHex(json['accentColor'] as String),
      bgColor: _parseHex(json['bgColor'] as String),
      summary: json['summary'] as String,
      symptoms: List<String>.from(json['symptoms'] as List),
      causes: List<String>.from(json['causes'] as List),
      organicTreatment: List<String>.from(json['organicTreatment'] as List),
      chemicalTreatment: List<String>.from(json['chemicalTreatment'] as List),
      prevention: List<String>.from(json['prevention'] as List),
      consumptionSafety: json['consumptionSafety'] as String,
    );
  }

  static Color _parseHex(String hex) {
    final clean = hex.replaceFirst('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  static Future<List<DiseaseInfo>> loadAll() async {
    final raw = await rootBundle.loadString('assets/data/diseases_id.json');
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => DiseaseInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
