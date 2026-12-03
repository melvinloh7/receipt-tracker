import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

/// The one live camera, shared by the Capture screen and the chat's camera
/// strip. Released whenever nothing shows it (Spending tab, app in background).
class CameraService {
  CameraService._();
  static final instance = CameraService._();

  CameraController? _controller;
  final state = ValueNotifier<CameraState>(CameraState.off);
  String? error;
  final torchOn = ValueNotifier<bool>(false);
  Future<void>? _starting;

  CameraController? get controller =>
      state.value == CameraState.ready ? _controller : null;

  Future<void> start() {
    if (state.value == CameraState.ready) return Future.value();
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  Future<void> _start() async {
    state.value = CameraState.starting;
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw Exception('No camera found on this phone.');
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      // Full resolution: the photo is cropped to the frame guide before it's
      // shrunk, so small print keeps enough pixels.
      final c = CameraController(back, ResolutionPreset.max,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await c.initialize();
      await c.setFlashMode(FlashMode.off);
      try {
        await c.setFocusMode(FocusMode.auto);
      } catch (_) {}
      _controller = c;
      torchOn.value = false;
      error = null;
      state.value = CameraState.ready;
    } on CameraException catch (e) {
      error = e.code.contains('Denied') || e.code.contains('denied')
          ? 'Camera access is off. Allow it in Android settings, or use Gallery or Type.'
          : 'Camera unavailable: ${e.description ?? e.code}';
      state.value = CameraState.failed;
    } catch (e) {
      error = 'Camera unavailable: $e';
      state.value = CameraState.failed;
    }
  }

  Future<void> stop() async {
    await _starting;
    final c = _controller;
    _controller = null;
    torchOn.value = false;
    if (state.value != CameraState.failed) state.value = CameraState.off;
    await c?.dispose();
  }

  Future<void> setTorch(bool on) async {
    final c = controller;
    if (c == null) return;
    await c.setFlashMode(on ? FlashMode.torch : FlashMode.off);
    torchOn.value = on;
  }

  /// Takes a full-resolution photo; returns its file path.
  Future<String> takePicture() async {
    final c = controller;
    if (c == null) throw Exception(error ?? 'The camera is not ready yet.');
    final file = await c.takePicture();
    return file.path;
  }
}

enum CameraState { off, starting, ready, failed }
