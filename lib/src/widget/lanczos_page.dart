import 'dart:ui' as ui;

import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';

/// Uses the reader's existing layout and paint rectangle. Native resolution bypasses all filters.
class LanczosPage extends StatefulWidget {
  const LanczosPage({
    super.key,
    required this.image,
    required this.width,
    required this.height,
    required this.scale,
    required this.antiRing,
    this.upFilter = 0,
    this.downFilter = 1,
    this.upBlur = 1,
    this.downBlur = 1.15,
    this.onResolution,
  });

  final ui.Image image;
  final double? width;
  final double? height;
  final double scale;
  final double antiRing;
  final int upFilter, downFilter;
  final double upBlur, downBlur;
  final ValueChanged<String>? onResolution;

  @override
  State<LanczosPage> createState() => _LanczosPageState();
}

class _LanczosPageState extends State<LanczosPage> {
  static final Future<ui.FragmentProgram?> _program = _loadProgram();

  static Future<ui.FragmentProgram?> _loadProgram() async {
    try {
      return await ui.FragmentProgram.fromAsset('shaders/ewa_lanczos.frag');
    } catch (error) {
      debugPrint('EWA Lanczos unavailable, keeping standard rendering: $error');
      return null;
    }
  }

  ui.FragmentShader? _shader;
  double _deviceScale = 1;
  double? _fitRatio;
  double _paintScale = 1;
  (int, int, int, int)? _lastResolution;
  ui.Image? _reduced;
  ui.Image? _original;
  // Cap the fragment footprint for large reductions. Cache a mip-filtered
  // intermediate and keep the last resampling step in the selected filter.
  ui.Image _source(ui.Image image, double footprint) {
    double divisor = 1;
    while (footprint / divisor > 1.67) divisor *= 1.15;
    final w = (image.width / divisor).ceil(), h = (image.height / divisor).ceil();
    if (_original != image || _reduced?.width != w || _reduced?.height != h) {
      _reduced?.dispose();
      _reduced = null;
      _original = image;
    }
    if (divisor == 1) return image;
    if (_reduced == null) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImageRect(image, Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..filterQuality = FilterQuality.medium);
      final picture = recorder.endRecording();
      try {
        _reduced = picture.toImageSync(w, h);
      } finally {
        picture.dispose();
      }
    }
    return _reduced!;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(_trackZoom);
    _program.then((program) {
      if (!mounted || program == null) return;
      try {
        final shader = program.fragmentShader();
        setState(() => _shader = shader);
      } catch (error) {
        debugPrint('Unable to create the page shader: $error');
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _deviceScale = MediaQuery.devicePixelRatioOf(context);
  }

  // PhotoView can zoom a retained display list without repainting the image.
  // Update downsampling support as zoom changes. Upscaling has fixed support.
  // addPostFrameCallback itself never schedules a new frame.
  void _trackZoom(Duration _) {
    if (!mounted) {
      return;
    }
    final box = context.findRenderObject();
    final ratio = _fitRatio;
    if (box is RenderBox && box.attached && ratio != null) {
      final scale = _screenScale(box, ratio);
      if (_shader != null && (_filterScale(scale) - _paintScale).abs() > 0.00001) {
        box.markNeedsPaint();
      }
      if (widget.onResolution != null) {
        final w = widget.image.width, h = widget.image.height;
        final resolution = (w, h, (w * scale).round(), (h * scale).round());
        if (resolution != _lastResolution) {
          _lastResolution = resolution;
          widget.onResolution!('$w×$h → ${resolution.$3}×${resolution.$4}');
        }
      }
    }
    WidgetsBinding.instance.addPostFrameCallback(_trackZoom);
  }

  double _screenScale(RenderBox box, double ratio) {
    final zoom = box.getTransformTo(null).getMaxScaleOnAxis();
    final scale = ratio * zoom * _deviceScale;
    if (!scale.isFinite || scale <= 0 || (scale - 1).abs() <= 0.00001) {
      return 1;
    }
    return scale;
  }

  // All upscales use the same kernel support, but the status bar needs the exact scale.
  double _filterScale(double scale) => scale > 1 ? 2 : scale;

  bool _paint(Canvas canvas, Rect rect, ui.Image image, Paint paint) {
    final shader = _shader;
    final box = context.findRenderObject();
    if (box is! RenderBox || rect.isEmpty) {
      return false;
    }
    final ratio = rect.width / image.width;
    _fitRatio = ratio;
    if (shader == null) {
      return false;
    }
    _paintScale = _filterScale(_screenScale(box, ratio));
    final up = _paintScale > 1;
    final mode = up ? widget.upFilter : widget.downFilter;
    if (_paintScale == 1 || mode == 6) {
      _reduced?.dispose();
      _reduced = null;
      return false;
    }
    try {
      // Preset kernel widths follow mpv filter_kernels.c. Blur is a multiplier.
      const widths = [0.9812505837223707, 1.0164667662867047, 1.11, 1.0, 1.0, 1.0];
      final blur = widths[mode] * (up ? widget.upBlur : widget.downBlur);
      final source = _source(image, up ? 1 : blur / _paintScale);
      final spread = up ? blur : (blur * source.width / image.width / _paintScale).clamp(0.83, 1.69);
      image = source;
      shader
        ..setFloat(0, rect.left)
        ..setFloat(1, rect.top)
        ..setFloat(2, image.width / rect.width)
        ..setFloat(3, image.height / rect.height)
        ..setFloat(4, image.width.toDouble())
        ..setFloat(5, image.height.toDouble())
        ..setFloat(6, widget.antiRing)
        ..setFloat(7, mode.toDouble())
        ..setFloat(8, 1 / spread)
        ..setImageSampler(0, image, filterQuality: FilterQuality.none);
      paint.shader = shader;
      canvas.drawRect(rect, paint);
      return true;
    } catch (error) {
      paint.shader = null;
      shader.dispose();
      _shader = null;
      debugPrint('EWA Lanczos draw failed, keeping standard rendering: $error');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => ExtendedRawImage(
        image: widget.image,
        width: widget.width,
        height: widget.height,
        scale: widget.scale,
        fit: BoxFit.contain,
        beforePaintImage: (canvas, rect, image, paint) => _paint(canvas, rect, image, paint),
      );

  @override
  void dispose() {
    _reduced?.dispose();
    _shader?.dispose();
    super.dispose();
  }
}
