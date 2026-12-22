import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ScannerScreen extends StatefulWidget {
  final bool isActive;
  final bool isAnalyzing;
  final Future<void> Function(Uint8List bytes, String path, String source)
      onImageCaptured;
  final VoidCallback onPickGallery;
  final VoidCallback onPickCameraFallback;

  const ScannerScreen({
    super.key,
    required this.isActive,
    required this.isAnalyzing,
    required this.onImageCaptured,
    required this.onPickGallery,
    required this.onPickCameraFallback,
  });

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  bool _initializing = false;
  bool _cameraUnavailable = false;
  String? _errorMessage;
  bool _flashOn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.isActive) {
      _initCamera();
    }
  }

  @override
  void didUpdateWidget(covariant ScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _initCamera();
    } else if (!widget.isActive && oldWidget.isActive) {
      _disposeCamera();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.isActive) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    if (_initializing || (_controller != null && _controller!.value.isInitialized)) {
      return;
    }
    setState(() {
      _initializing = true;
      _cameraUnavailable = false;
      _errorMessage = null;
    });

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _initializing = false;
          _cameraUnavailable = true;
          _errorMessage = 'Tidak ada kamera terdeteksi di perangkat ini.';
        });
        return;
      }

      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      try {
        await controller.setFlashMode(FlashMode.off);
      } catch (_) {}

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _initializing = false;
        _flashOn = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _cameraUnavailable = true;
        _errorMessage =
            'Izin kamera belum diberikan atau kamera sedang digunakan aplikasi lain.';
      });
    }
  }

  Future<void> _disposeCamera() async {
    final c = _controller;
    _controller = null;
    if (c != null) {
      await c.dispose();
    }
  }

  Future<void> _toggleFlash() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    try {
      final next = !_flashOn;
      await c.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _flashOn = next);
    } catch (_) {}
  }

  Future<void> _capture() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || widget.isAnalyzing) return;
    try {
      final xfile = await c.takePicture();
      final bytes = await xfile.readAsBytes();
      if (!mounted) return;
      await widget.onImageCaptured(bytes, xfile.path, 'camera');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengambil foto: $e')),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeCamera();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final cameraReady = controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: const Color(0xFF0C1712),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (cameraReady)
            Center(child: CameraPreview(controller))
          else
            _buildFallbackBackground(),

          // Dimmed viewfinder cutout overlay
          if (cameraReady)
            IgnorePointer(
              child: CustomPaint(
                painter: _ReticlePainter(),
              ),
            ),

          // Top bar
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.offline_bolt_rounded,
                            size: 15,
                            color: Color(0xFF86EFAC),
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Scan Offline • LiteRT',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (cameraReady)
                      IconButton.filled(
                        onPressed: _toggleFlash,
                        style: IconButton.styleFrom(
                          backgroundColor: _flashOn
                              ? CitruColors.citrus
                              : Colors.black.withValues(alpha: 0.55),
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          _flashOn
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Guide hint above shutter
          if (cameraReady)
            Positioned(
              left: 24,
              right: 24,
              bottom: 132,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    'Fokuskan daun jeruk (primer) atau buah jeruk (sekunder) di bingkai',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),

          // Bottom controls
          Positioned(
            left: 0,
            right: 0,
            bottom: 24,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _circleAction(
                    icon: Icons.photo_library_outlined,
                    label: 'Galeri',
                    onTap: widget.isAnalyzing ? null : widget.onPickGallery,
                  ),
                  GestureDetector(
                    onTap: widget.isAnalyzing
                        ? null
                        : (cameraReady
                            ? _capture
                            : widget.onPickCameraFallback),
                    child: Container(
                      width: 78,
                      height: 78,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white,
                          width: 3.5,
                        ),
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.isAnalyzing
                              ? Colors.white54
                              : CitruColors.citrus,
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                  _circleAction(
                    icon: Icons.refresh_rounded,
                    label: 'Ulang',
                    onTap: widget.isAnalyzing ? null : _initCamera,
                  ),
                ],
              ),
            ),
          ),

          // Analyzing overlay
          if (widget.isAnalyzing)
            Container(
              color: Colors.black.withValues(alpha: 0.68),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: CitruColors.forest,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const CircularProgressIndicator(
                      color: Color(0xFFFBBF24),
                      strokeWidth: 3.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Memvalidasi & Menganalisis...',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Gatekeeper v6 + Model Daun/Buah berjalan offline',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFallbackBackground() {
    return Container(
      padding: const EdgeInsets.all(32),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: CitruColors.forest,
              borderRadius: BorderRadius.circular(26),
            ),
            child: _initializing
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : const Icon(
                    Icons.camera_alt_outlined,
                    size: 38,
                    color: Color(0xFFFBBF24),
                  ),
          ),
          const SizedBox(height: 18),
          Text(
            _initializing
                ? 'Menyiapkan Kamera...'
                : (_cameraUnavailable
                    ? 'Kamera Langsung Tidak Tersedia'
                    : 'Mode Pindai Offline'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _errorMessage ??
                'Gunakan tombol kamera atau upload foto dari galeri untuk menganalisis kulit jeruk secara offline.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13.5,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _circleAction({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filled(
          onPressed: onTap,
          style: IconButton.styleFrom(
            backgroundColor: Colors.black.withValues(alpha: 0.55),
            foregroundColor: Colors.white,
            minimumSize: const Size(52, 52),
          ),
          icon: Icon(icon, size: 23),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ReticlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final frameSize = size.width * 0.72;
    final left = (size.width - frameSize) / 2;
    final top = (size.height - frameSize) / 2 - 28;
    final rect = Rect.fromLTWH(left, top, frameSize, frameSize);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(28));

    // Translucent dark surround
    final overlayPath = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(rrect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.42),
    );

    // Crisp citrus corner brackets
    final paint = Paint()
      ..color = const Color(0xFFFBBF24)
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const len = 34.0;
    // Top-left
    canvas.drawLine(Offset(left, top + len), Offset(left, top + 14), paint);
    canvas.drawLine(Offset(left + 14, top), Offset(left + len, top), paint);
    // Top-right
    canvas.drawLine(
        Offset(left + frameSize - len, top), Offset(left + frameSize - 14, top), paint);
    canvas.drawLine(Offset(left + frameSize, top + 14),
        Offset(left + frameSize, top + len), paint);
    // Bottom-left
    canvas.drawLine(Offset(left, top + frameSize - len),
        Offset(left, top + frameSize - 14), paint);
    canvas.drawLine(Offset(left + 14, top + frameSize),
        Offset(left + len, top + frameSize), paint);
    // Bottom-right
    canvas.drawLine(Offset(left + frameSize - len, top + frameSize),
        Offset(left + frameSize - 14, top + frameSize), paint);
    canvas.drawLine(Offset(left + frameSize, top + frameSize - 14),
        Offset(left + frameSize, top + frameSize - len), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
