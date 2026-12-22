import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_shell.dart';
import 'services/classifier_service.dart';
import 'services/history_storage_service.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }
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
      builder: (context, child) {
        if (!kIsWeb || child == null) return child ?? const SizedBox.shrink();
        final size = MediaQuery.sizeOf(context);
        if (size.width <= 540) return child;
        // Center the exact mobile layout cleanly on wide desktop browsers
        const frameWidth = 430.0;
        final frameHeight = size.height;
        return ColoredBox(
          color: const Color(0xFFECE9E0),
          child: Center(
            child: Container(
              width: frameWidth,
              height: frameHeight,
              decoration: BoxDecoration(
                color: CitruColors.background,
                boxShadow: [
                  BoxShadow(
                    color: CitruColors.forest.withValues(alpha: 0.14),
                    blurRadius: 36,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  size: Size(frameWidth, frameHeight),
                ),
                child: child,
              ),
            ),
          ),
        );
      },
      home: HomeShell(
        classifier: classifier,
        historyService: historyService,
      ),
    );
  }
}
