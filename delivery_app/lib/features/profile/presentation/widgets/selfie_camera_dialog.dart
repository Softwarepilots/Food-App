import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/loading_indicator.dart';

/// Takes a selfie with the front camera and returns the photo, or null when closed. There is
/// deliberately no gallery option: the photo has to be taken now.
Future<Uint8List?> showSelfieCamera(BuildContext context) {
  return showDialog<Uint8List>(
    context: context,
    builder: (_) => const Dialog.fullscreen(child: _SelfieCamera()),
  );
}

class _SelfieCamera extends StatefulWidget {
  const _SelfieCamera();

  @override
  State<_SelfieCamera> createState() => _SelfieCameraState();
}

class _SelfieCameraState extends State<_SelfieCamera> {
  CameraController? _controller;
  Uint8List? _photo;
  String? _error;
  bool _isTaking = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    CameraController? controller;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw CameraException('cameraNotFound', null);
      final front = cameras.where(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      controller = CameraController(
        front.isEmpty ? cameras.first : front.first,
        ResolutionPreset.high,
        enableAudio: false, // a photo only: never ask for the microphone
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } on Exception catch (e) {
      await controller?.dispose();
      if (mounted) setState(() => _error = _message(e));
    }
  }

  String _message(Exception e) {
    final code = e is CameraException ? e.code.toLowerCase() : '';
    if (code.contains('denied') ||
        code.contains('permission') ||
        code.contains('notallowed')) {
      return 'Allow camera access for Garuda in your settings, then try again.';
    }
    if (code.contains('notfound')) return 'No camera was found on this device.';
    return "The camera couldn't start. Close other apps that use it and try again.";
  }

  Future<void> _take() async {
    final controller = _controller;
    if (controller == null || _isTaking) return;
    setState(() => _isTaking = true);
    try {
      final bytes = await (await controller.takePicture()).readAsBytes();
      if (mounted) setState(() => _photo = bytes);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("The photo couldn't be taken. Please try again."),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isTaking = false);
    }
  }

  /// Debug builds only (the iOS simulator has no camera): a drawn placeholder, a gold head
  /// and shoulders on maroon, stands in for the selfie so Setup can be finished while
  /// testing. `kDebugMode` is a compile-time constant, so release builds don't contain it.
  Future<void> _useTestPhoto() async {
    const size = Size(600, 800);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.primary);
    final gold = Paint()..color = AppColors.secondary;
    canvas.drawCircle(const Offset(300, 300), 130, gold);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(300, 640), width: 420, height: 300),
      gold,
    );
    final image = await recorder.endRecording().toImage(
      size.width.toInt(),
      size.height.toInt(),
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (mounted && png != null) {
      setState(() => _photo = png.buffer.asUint8List());
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final photo = _photo;
    final error = _error;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Take a selfie'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Text(
                'Face the camera in good light, without a helmet or mask.',
                style: AppTextStyles.bodyMedium,
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Center(
                  child: switch ((photo, error, controller)) {
                    (final Uint8List bytes, _, _) => Image.memory(
                      bytes,
                      fit: BoxFit.contain,
                    ),
                    (_, final String message, _) => Text(
                      message,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.bodyMedium,
                    ),
                    (_, _, final CameraController c) => CameraPreview(c),
                    _ => const LoadingIndicator(),
                  },
                ),
              ),
              const SizedBox(height: 16),
              if (photo != null)
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        label: 'Retake',
                        variant: AppButtonVariant.outlined,
                        onPressed: () => setState(() => _photo = null),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppButton(
                        label: 'Use photo',
                        onPressed: () => Navigator.of(context).pop(photo),
                      ),
                    ),
                  ],
                )
              else if (error != null) ...[
                AppButton(label: 'Try again', onPressed: _start),
                if (kDebugMode) ...[
                  const SizedBox(height: 12),
                  AppButton(
                    label: 'Use a test photo (debug only)',
                    variant: AppButtonVariant.outlined,
                    onPressed: _useTestPhoto,
                  ),
                ],
              ] else
                AppButton(
                  label: 'Take photo',
                  icon: Icons.camera_alt_outlined,
                  isLoading: _isTaking,
                  onPressed: controller == null ? null : _take,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
