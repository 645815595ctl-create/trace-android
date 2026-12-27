import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// One bounded backdrop pass for both the rail and its moving lens.
class OpticalGlass extends StatefulWidget {
  const OpticalGlass({
    super.key,
    required this.child,
    required this.dark,
    this.radius = 40,
    this.lensCenter = -1,
    this.lensWidth = 0,
    this.pressure = 0,
    this.enabled = true,
    this.fallback,
  });
  final Widget child;
  final Widget? fallback;
  final double radius, lensCenter, lensWidth, pressure;
  final bool dark, enabled;
  static ui.FragmentProgram? _program;
  static bool get ready => _program != null;
  static final ValueNotifier<bool> budget = ValueNotifier(true);
  static bool _reported = false;
  static bool allowed(BuildContext context) =>
      ready &&
      budget.value &&
      !MediaQuery.highContrastOf(context) &&
      !MediaQuery.disableAnimationsOf(context);
  static Future<void> prepare() async {
    if (ready) return;
    if (!ui.ImageFilter.isShaderFilterSupported) {
      debugPrint('TraceOptics: fallback - no shader filter support');
      return;
    }
    try {
      _program = await ui.FragmentProgram.fromAsset('shaders/trace_glass.frag');
    } catch (error) {
      debugPrint('Trace glass unavailable: ${error.runtimeType}');
    }
  }

  @override
  State<OpticalGlass> createState() => _OpticalGlassState();
}

class _OpticalGlassState extends State<OpticalGlass> {
  ui.FragmentShader? _shader;
  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: OpticalGlass.budget,
    builder: (context, available, _) {
      if (!widget.enabled || !available || !OpticalGlass.allowed(context)) {
        return widget.fallback ?? widget.child;
      }
      return _surface(context);
    },
  );
  Widget _surface(BuildContext context) {
    final shader = _shader ??= OpticalGlass._program!.fragmentShader();
    shader
      ..setFloat(2, MediaQuery.devicePixelRatioOf(context))
      ..setFloat(3, widget.radius)
      ..setFloat(4, widget.lensCenter)
      ..setFloat(5, widget.lensWidth)
      ..setFloat(6, widget.pressure)
      ..setFloat(7, widget.dark ? 1 : 0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: BackdropFilter(
        filterConfig: _SurfaceFilter(context, shader),
        child: widget.child,
      ),
    );
  }
}

/// Resolve during paint: a RepaintBoundary may make the local paint offset
/// zero even when this surface is near the bottom of the screen.
class _SurfaceFilter implements ImageFilterConfig {
  const _SurfaceFilter(this.owner, this.shader);
  final BuildContext owner;
  final ui.FragmentShader shader;
  @override
  ui.ImageFilter? get filter => null;
  @override
  String get debugShortDescription => 'traceLens';
  @override
  ui.ImageFilter resolve(ImageFilterContext context) {
    final box = owner.findRenderObject() as RenderBox;
    final point = box.localToGlobal(Offset.zero);
    final end = box.localToGlobal(box.size.bottomRight(Offset.zero));
    shader
      ..setFloat(8, point.dx)
      ..setFloat(9, point.dy)
      ..setFloat(10, end.dx - point.dx)
      ..setFloat(11, end.dy - point.dy);
    final filter = ui.ImageFilter.shader(
      shader,
      filterQuality: ui.FilterQuality.low,
    );
    if (!OpticalGlass._reported &&
        box.size.height >= 66 &&
        box.size.width >= 220) {
      OpticalGlass._reported = true;
      debugPrint('TraceOptics: optical rail filter resolved');
    }
    return filter;
  }
}
