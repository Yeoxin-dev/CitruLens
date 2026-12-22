import 'package:flutter/material.dart';
import '../services/platform_store.dart';
import '../theme/app_theme.dart';

class ScanImage extends StatelessWidget {
  final String path;
  final bool isAsset;
  final BoxFit fit;
  final double? width;
  final double? height;

  const ScanImage({
    super.key,
    required this.path,
    required this.isAsset,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    if (isAsset) {
      return Image.asset(
        path,
        fit: fit,
        width: width,
        height: height,
        errorBuilder: (_, _, _) => _fallback(),
      );
    }
    if (path.startsWith('data:') ||
        path.startsWith('blob:') ||
        path.startsWith('http://') ||
        path.startsWith('https://')) {
      return Image.network(
        path,
        fit: fit,
        width: width,
        height: height,
        errorBuilder: (_, _, _) => _fallback(),
      );
    }
    return buildPlatformFileImage(
      path,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: _fallback,
    );
  }

  Widget _fallback() {
    return Container(
      width: width,
      height: height,
      color: CitruColors.surfaceWarm,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_not_supported_outlined,
        color: CitruColors.inkLight,
        size: 28,
      ),
    );
  }
}

class SeverityBadge extends StatelessWidget {
  final String label;
  final Color color;
  final Color backgroundColor;
  final bool compact;

  const SeverityBadge({
    super.key,
    required this.label,
    required this.color,
    required this.backgroundColor,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 11,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}
