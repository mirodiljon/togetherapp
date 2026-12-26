import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// One capsule of glass at one moment. Lengths are in logical pixels.
@immutable
class GlassLook {
  const GlassLook({
    required this.shape,
    this.rim = 0,
    this.bend = 0,
    this.zoom = 1,
    this.drift = 0,
    this.blur = 0,
    this.tint = const Color(0x00000000),
    this.darkest = 0,
    this.brightest = 1,
    this.colourfulness = 1,
    this.glowAt = Offset.zero,
    this.glowRadius = 1,
    this.glow = 0,
  });

  /// Where the capsule is inside the [GlassLens].
  final Rect shape;

  /// How wide the bent rim is, and how far it moves the picture.
  final double rim;
  final double bend;

  /// How much larger the middle shows what is behind it.
  final double zoom;

  /// How far red and blue come apart at the rim, as a part of [bend].
  final double drift;
  final double blur;

  /// The colour of the glass. Its opacity says how much of it there is.
  final Color tint;

  /// The brightness that black and white get behind the glass.
  final double darkest;
  final double brightest;
  final double colourfulness;

  /// The light under a finger.
  final Offset glowAt;
  final double glowRadius;
  final double glow;
}

/// Bends what is already on the screen, in the shape of a capsule.
///
/// [look] is asked on every paint, and [repaint] says when it has changed.
/// Returning null draws nothing.
class GlassLens extends LeafRenderObjectWidget {
  const GlassLens({
    super.key,
    required this.program,
    required this.look,
    this.repaint,
  });

  final ui.FragmentProgram program;
  final GlassLook? Function(Size size) look;
  final Listenable? repaint;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderGlassLens(program: program, look: look, repaint: repaint);

  @override
  void updateRenderObject(BuildContext context, RenderGlassLens renderObject) {
    renderObject
      ..program = program
      ..look = look
      ..repaint = repaint;
  }
}

class RenderGlassLens extends RenderBox {
  RenderGlassLens({required this._program, required this._look, this._repaint});

  final _clip = LayerHandle<ClipRRectLayer>();
  final _lens = LayerHandle<_LensLayer>();

  ui.FragmentProgram _program;
  set program(ui.FragmentProgram value) {
    if (value == _program) return;
    _program = value;
    _lens.layer = null;
    markNeedsPaint();
  }

  GlassLook? Function(Size size) _look;
  set look(GlassLook? Function(Size size) value) {
    if (value == _look) return;
    _look = value;
    markNeedsPaint();
  }

  Listenable? _repaint;
  set repaint(Listenable? value) {
    if (value == _repaint) return;
    if (attached) _repaint?.removeListener(markNeedsPaint);
    _repaint = value;
    if (attached) value?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _repaint?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _repaint?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final look = _look(size);
    if (look == null || look.shape.isEmpty) {
      _clip.layer = null;
      _lens.layer = null;
      return;
    }
    final lens = _lens.layer ??= _LensLayer(_program.fragmentShader());
    lens
      ..look = look
      ..offset = offset;
    _clip.layer = context.pushClipRRect(
      needsCompositing,
      offset,
      look.shape,
      RRect.fromRectAndRadius(
        look.shape,
        Radius.circular(look.shape.shortestSide / 2),
      ),
      (context, _) => context.addLayer(lens),
      clipBehavior: Clip.antiAlias,
      oldLayer: _clip.layer,
    );
  }

  @override
  void dispose() {
    _clip.layer = null;
    _lens.layer = null;
    super.dispose();
  }
}

/// Like a [BackdropFilterLayer], but it tells the filter where on the screen
/// it is. A page that slides moves its layers without painting them again, so
/// this can only be known while the layers are put together.
class _LensLayer extends ContainerLayer {
  _LensLayer(this._shader);

  final ui.FragmentShader _shader;
  List<double>? _floats;
  double _blur = 0;
  ui.ImageFilter? _filter;

  /// Read whenever a frame is put together, so setting them is enough.
  late GlassLook look;
  Offset offset = Offset.zero;

  @override
  bool get alwaysNeedsAddToScene => true;

  Matrix4 _toScreen() {
    final chain = <ContainerLayer>[];
    for (ContainerLayer? layer = this; layer != null; layer = layer.parent) {
      chain.add(layer);
    }
    final result = Matrix4.identity();
    for (var i = chain.length - 1; i > 0; i--) {
      chain[i].applyTransform(chain[i - 1], result);
    }
    return result;
  }

  ui.ImageFilter _currentFilter() {
    final toScreen = _toScreen();
    final scale = toScreen.getMaxScaleOnAxis();
    final shape = MatrixUtils.transformRect(toScreen, look.shape.shift(offset));
    final glowAt = MatrixUtils.transformPoint(toScreen, look.glowAt + offset);
    final floats = <double>[
      shape.left,
      shape.top,
      shape.width,
      shape.height,
      look.rim * scale,
      look.bend * scale,
      look.zoom,
      look.drift,
      look.tint.r,
      look.tint.g,
      look.tint.b,
      look.tint.a,
      look.darkest,
      look.brightest,
      look.colourfulness,
      glowAt.dx,
      glowAt.dy,
      look.glowRadius * scale,
      look.glow,
    ];
    final last = _filter;
    if (last != null && _blur == look.blur && listEquals(floats, _floats)) {
      return last;
    }
    // The engine fills in the first two: the size of the picture behind.
    for (final (index, value) in floats.indexed) {
      _shader.setFloat(index + 2, value);
    }
    var filter = ui.ImageFilter.shader(_shader);
    if (look.blur > 0) {
      filter = ui.ImageFilter.compose(
        outer: filter,
        inner: ui.ImageFilter.blur(
          sigmaX: look.blur,
          sigmaY: look.blur,
          tileMode: TileMode.mirror,
        ),
      );
    }
    _floats = floats;
    _blur = look.blur;
    return _filter = filter;
  }

  @override
  void addToScene(ui.SceneBuilder builder) {
    engineLayer = builder.pushBackdropFilter(
      _currentFilter(),
      oldLayer: engineLayer as ui.BackdropFilterEngineLayer?,
    );
    addChildrenToScene(builder);
    builder.pop();
  }

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }
}
