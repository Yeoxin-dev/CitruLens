import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/disease_info.dart';
import '../models/model_info.dart';
import '../models/scan_result.dart';
import '../services/classifier_service.dart';
import '../services/history_storage_service.dart';
import 'encyclopedia_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'model_info_sheet.dart';
import 'result_screen.dart';
import 'scanner_screen.dart';

class HomeShell extends StatefulWidget {
  final CitrusClassifier classifier;
  final HistoryStorageService historyService;

  const HomeShell({
    super.key,
    required this.classifier,
    required this.historyService,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final ImagePicker _picker = ImagePicker();
  int _tabIndex = 0;

  List<DiseaseInfo> _diseases = const [];
  ModelInfo? _modelInfo;
  List<ScanResult> _history = const [];
  bool _loadingBootstrap = true;
  bool _isAnalyzing = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final diseases = await DiseaseInfo.loadAll();
      ModelInfo? modelInfo;
      try {
        modelInfo = await ModelInfo.load();
      } catch (_) {}
      final history = await widget.historyService.loadHistory();
      await widget.classifier.initialize();

      if (!mounted) return;
      setState(() {
        _diseases = diseases;
        _modelInfo = modelInfo;
        _history = history;
        _loadingBootstrap = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingBootstrap = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyiapkan data lokal: $e')),
      );
    }
  }

  @override
  void dispose() {
    widget.classifier.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_isAnalyzing) return;
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 92,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      await _analyzeBytes(
        bytes,
        picked.path,
        source == ImageSource.camera ? 'camera' : 'gallery',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tidak dapat membuka foto: $e')),
      );
    }
  }

  Future<void> _analyzeBytes(
    Uint8List bytes,
    String imagePath,
    String source,
  ) async {
    setState(() => _isAnalyzing = true);
    try {
      final result = await widget.classifier.classifyBytes(
        bytes,
        imagePath: imagePath,
        source: source,
      );
      var displayed = result;
      var updatedHistory = _history;
      if (result.isCitrus) {
        displayed = await widget.historyService.saveScan(
          result,
          imageBytes: bytes,
        );
        updatedHistory = await widget.historyService.loadHistory();
      }
      if (!mounted) return;
      setState(() {
        _history = updatedHistory;
        _isAnalyzing = false;
      });
      _openResult(displayed);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAnalyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menganalisis gambar: $e')),
      );
    }
  }

  Future<void> _analyzeSample(String assetPath) async {
    setState(() => _isAnalyzing = true);
    try {
      final result = await widget.classifier.classifyAsset(assetPath);
      var displayed = result;
      var updatedHistory = _history;
      if (result.isCitrus) {
        displayed = await widget.historyService.saveScan(result);
        updatedHistory = await widget.historyService.loadHistory();
      }
      if (!mounted) return;
      setState(() {
        _history = updatedHistory;
        _isAnalyzing = false;
      });
      _openResult(displayed);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAnalyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menganalisis sampel: $e')),
      );
    }
  }

  Future<ScanResult?> _confirmWithFruit(
    ScanResult primaryLeaf,
    ImageSource source,
  ) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 92,
      );
      if (picked == null) return null;
      final bytes = await picked.readAsBytes();
      if (mounted) setState(() => _isAnalyzing = true);
      final combined = await widget.classifier.confirmWithFruitBytes(
        primaryLeaf,
        bytes,
        fruitPath: picked.path,
        source: source == ImageSource.camera ? 'camera' : 'gallery',
      );
      var displayed = combined;
      var updatedHistory = _history;
      if (combined.isCitrus) {
        displayed = await widget.historyService.saveScan(
          combined,
          secondaryFruitBytes: bytes,
        );
        updatedHistory = await widget.historyService.loadHistory();
      }
      if (!mounted) return null;
      setState(() {
        _history = updatedHistory;
        _isAnalyzing = false;
      });
      return displayed;
    } catch (e) {
      if (!mounted) return null;
      setState(() => _isAnalyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengonfirmasi foto buah: $e')),
      );
      return null;
    }
  }

  void _openResult(ScanResult result) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          result: result,
          diseases: _diseases,
          onSaveNote: (id, note) async {
            await widget.historyService.updateNote(id, note);
            final refreshed = await widget.historyService.loadHistory();
            if (mounted) setState(() => _history = refreshed);
          },
          onConfirmWithFruit: (primaryLeaf, useCamera) async {
            final confirmed = await _confirmWithFruit(
              primaryLeaf,
              useCamera ? ImageSource.camera : ImageSource.gallery,
            );
            if (confirmed != null && mounted) {
              _openResult(confirmed);
            }
          },
          onScanAgain: () => setState(() => _tabIndex = 1),
        ),
      ),
    );
  }

  void _openModelInfo() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ModelInfoSheet(
        modelInfo: _modelInfo,
        isReady: widget.classifier.isReady,
        loadError: widget.classifier.loadError,
        diseases: _diseases,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingBootstrap) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset(
                  'assets/images/citrulens_logo.png',
                  width: 80,
                  height: 80,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'CitruLens',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Menyiapkan model AI offline...',
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 16),
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        Scaffold(
          body: IndexedStack(
            index: _tabIndex,
            children: [
              HomeScreen(
                modelReady: widget.classifier.isReady,
                modelError: widget.classifier.loadError,
                modelInfo: _modelInfo,
                diseases: _diseases,
                recentHistory: _history,
                isAnalyzing: _isAnalyzing,
                onTapScanCamera: () => setState(() => _tabIndex = 1),
                onTapUploadGallery: () => _pickImage(ImageSource.gallery),
                onTapSample: _analyzeSample,
                onOpenResult: _openResult,
                onOpenModelInfo: _openModelInfo,
                onOpenAllHistory: () => setState(() => _tabIndex = 2),
              ),
              ScannerScreen(
                isActive: _tabIndex == 1,
                isAnalyzing: _isAnalyzing,
                onImageCaptured: _analyzeBytes,
                onPickGallery: () => _pickImage(ImageSource.gallery),
                onPickCameraFallback: () => _pickImage(ImageSource.camera),
              ),
              HistoryScreen(
                history: _history,
                diseases: _diseases,
                onOpenResult: _openResult,
                onDelete: (item) async {
                  await widget.historyService.deleteScan(item);
                  final refreshed = await widget.historyService.loadHistory();
                  if (mounted) setState(() => _history = refreshed);
                },
                onClearAll: () async {
                  await widget.historyService.clearAll();
                  if (mounted) setState(() => _history = const []);
                },
              ),
              EncyclopediaScreen(
                diseases: _diseases,
                onTrySample: _analyzeSample,
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (i) => setState(() => _tabIndex = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Beranda',
              ),
              NavigationDestination(
                icon: Icon(Icons.center_focus_strong_outlined),
                selectedIcon: Icon(Icons.center_focus_strong_rounded),
                label: 'Pindai',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_rounded),
                selectedIcon: Icon(Icons.history_rounded),
                label: 'Riwayat',
              ),
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book_rounded),
                label: 'Kamus',
              ),
            ],
          ),
        ),
        if (_isAnalyzing && _tabIndex != 1)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.55),
              child: const Center(
                child: Card(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 14),
                        Text(
                          'Menganalisis secara offline...',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
