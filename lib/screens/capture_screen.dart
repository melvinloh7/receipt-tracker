import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';

import '../data/db.dart';
import '../data/expense.dart';
import '../services/background.dart';
import '../services/camera_service.dart';
import '../services/chat_session.dart';
import '../services/google_auth.dart';
import '../services/image_pipeline.dart';
import '../ui/theme.dart';
import 'chat_screen.dart';
import 'settings_screen.dart';

/// Home: a live camera with a frame guide. Snap, pick from the gallery, or
/// swipe up (or tap Type) to type an expense into the chat.
///
/// Interim: our own camera, cropped to the frame. Google's document scanner
/// (exact edges, auto-snap) may replace the shutter later; see
/// docs/decisions.md.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, required this.active, required this.onOpenSpending});

  /// True while the Capture tab is showing and the app is in front.
  final bool active;
  final VoidCallback onOpenSpending;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  final _camera = CameraService.instance;
  int _reading = 0;
  int _toReview = 0;
  bool _authSettled = false;
  bool _snapping = false;
  bool _chatOpen = false;
  Timer? _authTimer;

  /// Viewfinder size and frame guide, from the last layout (for the crop).
  Size _viewfinder = Size.zero;
  Rect _guide = Rect.zero;

  @override
  void initState() {
    super.initState();
    Db.instance.changes.addListener(_loadCounts);
    _loadCounts();
    // Sign-in is restored quietly at start; don't flash "Not syncing" meanwhile.
    _authTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _authSettled = true);
    });
    if (widget.active) _camera.start();
  }

  @override
  void didUpdateWidget(CaptureScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _camera.start();
  }

  @override
  void dispose() {
    Db.instance.changes.removeListener(_loadCounts);
    _authTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadCounts() async {
    final all = await Db.instance.all();
    var reading = 0, review = 0;
    for (final e in all) {
      if (e.aiState == AiState.reading) {
        reading++;
      } else if (e.aiState == AiState.failed || e.status == 'Needs review') {
        review++;
      }
    }
    if (mounted) {
      setState(() {
        _reading = reading;
        _toReview = review;
      });
    }
  }

  Future<void> _openChat({bool focus = false}) async {
    if (_chatOpen) return;
    _chatOpen = true;
    await Navigator.of(context).push(ChatScreen.route(autofocus: focus));
    _chatOpen = false;
    if (mounted && widget.active) _camera.start();
  }

  /// The frame guide as fractions of the photo, allowing for the preview being
  /// scaled to fill the viewfinder.
  CropFraction? _cropFor(CameraController c) {
    final preview = c.value.previewSize;
    if (preview == null || _viewfinder.isEmpty || _guide.isEmpty) return null;
    // previewSize is landscape; the phone is held upright.
    final pw = math.min(preview.width, preview.height);
    final ph = math.max(preview.width, preview.height);
    final scale = math.max(_viewfinder.width / pw, _viewfinder.height / ph);
    final dw = pw * scale, dh = ph * scale;
    final ox = (dw - _viewfinder.width) / 2, oy = (dh - _viewfinder.height) / 2;
    // A little extra margin, so a receipt touching the frame isn't clipped.
    final g = _guide.inflate(12);
    return CropFraction((g.left + ox) / dw, (g.top + oy) / dh, g.width / dw, g.height / dh,
        previewAspect: pw / ph);
  }

  Future<void> _snap() async {
    final c = _camera.controller;
    if (c == null || _snapping) return;
    setState(() => _snapping = true);
    try {
      await Background.ensurePermission();
      final path = await _camera.takePicture();
      ChatSession.instance.addPhoto(path, crop: _cropFor(c));
      if (_camera.torchOn.value) await _camera.setTorch(false);
      if (mounted) _openChat();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Camera: $e')));
      }
    } finally {
      if (mounted) setState(() => _snapping = false);
    }
  }

  /// Screenshots and e-receipts are already flat: no frame crop.
  Future<void> _fromGallery() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null || !mounted) return;
      ChatSession.instance.addPhoto(picked.path, fromGallery: true);
      _openChat();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gallery: $e')));
      }
    }
  }

  void _openSettings() => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const SettingsScreen()));

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    const panelHeight = 186.0;
    return ColoredBox(
      color: AppColors.cameraBg,
      child: Stack(children: [
        // Viewfinder with the frame guide.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: panelHeight - 24,
          child: LayoutBuilder(builder: (context, box) {
            _viewfinder = box.biggest;
            _guide = Rect.fromLTRB(28, top + 76, box.maxWidth - 28, box.maxHeight - 60);
            return Stack(fit: StackFit.expand, children: [
              _preview(),
              CustomPaint(painter: _FramePainter(_guide)),
              Positioned(
                left: 0,
                right: 0,
                top: _guide.bottom - 44,
                child: Center(child: _hint()),
              ),
            ]);
          }),
        ),
        // Top bar.
        Positioned(
          left: 16,
          right: 16,
          top: top + 12,
          child: Row(children: [
            _roundButton(Icons.settings_outlined, 'Settings', _openSettings),
            const Spacer(),
            _statusPill(),
            const Spacer(),
            ValueListenableBuilder<bool>(
              valueListenable: _camera.torchOn,
              builder: (context, on, _) => _roundButton(
                on ? Icons.flash_on : Icons.flash_off_outlined,
                on ? 'Torch off' : 'Torch on',
                () => _camera.setTorch(!on),
              ),
            ),
          ]),
        ),
        // Bottom panel: swipe up to type.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: panelHeight,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) < -150) _openChat(focus: true);
            },
            child: Container(
              decoration: const BoxDecoration(
                color: AppColors.cameraPanel,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(children: [
                InkWell(
                  onTap: () => _openChat(focus: true),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(40, 10, 40, 6),
                    child: Column(children: [
                      Container(
                        width: 40,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFF3A3F48),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.keyboard_arrow_up, size: 16, color: Color(0xFFA3A9B4)),
                        SizedBox(width: 4),
                        Text('Swipe up to type it in',
                            style: TextStyle(color: Color(0xFFA3A9B4), fontSize: 13, fontWeight: FontWeight.w500)),
                      ]),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 36),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _labelled('Gallery', _sideButton(Icons.photo_library_outlined, 'Choose from gallery', _fromGallery, square: true)),
                      _shutter(),
                      _labelled('Type', _sideButton(Icons.keyboard_outlined, 'Type it in', () => _openChat(focus: true))),
                    ],
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _preview() {
    return ValueListenableBuilder<CameraState>(
      valueListenable: _camera.state,
      builder: (context, state, _) {
        final c = _camera.controller;
        if (state == CameraState.failed) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.no_photography_outlined, color: AppColors.cameraMuted, size: 40),
                const SizedBox(height: 12),
                Text(_camera.error ?? 'Camera unavailable',
                    textAlign: TextAlign.center, style: const TextStyle(color: AppColors.cameraInk)),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => _camera.start(),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.cameraInk),
                  child: const Text('Try again'),
                ),
              ]),
            ),
          );
        }
        if (c == null) return const ColoredBox(color: Color(0xFF1A1D22));
        final size = c.value.previewSize;
        if (size == null) return CameraPreview(c);
        return ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: math.min(size.width, size.height),
              height: math.max(size.width, size.height),
              child: CameraPreview(c),
            ),
          ),
        );
      },
    );
  }

  Widget _hint() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xB80B0D10),
          borderRadius: BorderRadius.circular(999),
        ),
        child: const Text('Fit the receipt inside the frame',
            style: TextStyle(color: AppColors.cameraInk, fontSize: 13, fontWeight: FontWeight.w500)),
      );

  Widget _statusPill() {
    return StreamBuilder<GoogleSignInAccount?>(
      stream: GoogleAuth.instance.userChanges,
      initialData: GoogleAuth.instance.user,
      builder: (context, snap) {
        if (snap.data == null && _authSettled) {
          return _pill(
            onTap: _openSettings,
            border: AppColors.reviewDot,
            bg: const Color(0xD92A1608),
            children: const [
              Icon(Icons.cloud_off_outlined, size: 16, color: Color(0xFFFFD3B0)),
              SizedBox(width: 8),
              Text('Not syncing · Sign in',
                  style: TextStyle(color: Color(0xFFFFD3B0), fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          );
        }
        if (_reading == 0 && _toReview == 0) return const SizedBox.shrink();
        Widget dot(Color c) => Container(
              width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
        const style = TextStyle(color: AppColors.cameraInk, fontSize: 13, fontWeight: FontWeight.w500);
        return _pill(onTap: widget.onOpenSpending, children: [
          if (_reading > 0) ...[dot(AppColors.frame), const SizedBox(width: 8), Text('$_reading reading', style: style)],
          if (_reading > 0 && _toReview > 0)
            Container(width: 1, height: 14, margin: const EdgeInsets.symmetric(horizontal: 10), color: const Color(0x4DF4F5F7)),
          if (_toReview > 0) ...[dot(AppColors.reviewDot), const SizedBox(width: 8), Text('$_toReview to review', style: style)],
        ]);
      },
    );
  }

  Widget _pill({required VoidCallback onTap, required List<Widget> children, Color? border, Color? bg}) {
    return Material(
      color: bg ?? const Color(0x990B0D10),
      shape: StadiumBorder(side: border == null ? BorderSide.none : BorderSide(color: border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    );
  }

  Widget _roundButton(IconData icon, String label, VoidCallback onTap) => Material(
        color: const Color(0x990B0D10),
        shape: const CircleBorder(),
        child: IconButton(
          onPressed: onTap,
          tooltip: label,
          icon: Icon(icon, color: AppColors.cameraInk, size: 22),
        ),
      );

  Widget _sideButton(IconData icon, String label, VoidCallback onTap, {bool square = false}) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: AppColors.cameraButton,
        shape: square
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: AppColors.cameraInk, width: 2),
              )
            : const CircleBorder(),
        child: InkWell(
          customBorder: square ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)) : const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 56, height: 56, child: Icon(icon, color: AppColors.cameraInk, size: 24)),
        ),
      ),
    );
  }

  Widget _labelled(String label, Widget child) => Column(mainAxisSize: MainAxisSize.min, children: [
        child,
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(color: AppColors.cameraMuted, fontSize: 11)),
      ]);

  Widget _shutter() {
    return ValueListenableBuilder<CameraState>(
      valueListenable: _camera.state,
      builder: (context, state, _) {
        final ready = state == CameraState.ready && !_snapping;
        return Semantics(
          button: true,
          label: 'Snap receipt',
          child: GestureDetector(
            onTap: ready ? _snap : null,
            child: Container(
              width: 80,
              height: 80,
              margin: const EdgeInsets.only(bottom: 17),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.cameraInk, width: 4),
              ),
              alignment: Alignment.center,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: _snapping ? 50 : 62,
                height: _snapping ? 50 : 62,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ready || _snapping ? AppColors.cameraInk : AppColors.cameraMuted,
                ),
                child: _snapping
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.cameraBg),
                      )
                    : null,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Dims everything outside the frame guide and draws its outline.
class _FramePainter extends CustomPainter {
  _FramePainter(this.frame);
  final Rect frame;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(frame, const Radius.circular(14));
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(r);
    canvas.drawPath(outside, Paint()..color = const Color(0x8C0B0D10));
    canvas.drawRRect(
      r,
      Paint()
        ..color = AppColors.frame
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.frame != frame;
}
