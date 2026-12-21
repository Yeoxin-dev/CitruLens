import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_shell.dart';
import 'services/classifier_service.dart';
import 'services/history_storage_service.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(
    CitruLensApp(
      classifier: LiteRtClassifierService(),
      historyService: HistoryStorageService(),
    ),
  );
}

class CitruLensApp extends StatelessWidget {
  final CitrusClassifier classifier;
  final HistoryStorageService historyService;

  const CitruLensApp({
    super.key,
    required this.classifier,
    required this.historyService,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CitruLens',
      debugShowCheckedModeBanner: false,
      theme: CitruTheme.light(),
      home: HomeShell(
        classifier: classifier,
        historyService: historyService,
      ),
    );
  }
}
