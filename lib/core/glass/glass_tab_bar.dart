import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme/together_motion.dart';
import 'glass_lens.dart';
import 'glass_quality.dart';

/// One place in a [GlassTabBar].
@immutable
class GlassTab {
  const GlassTab({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.count = 0,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// How many new things wait there. Shown on the icon when above zero.
  final int count;
}

/// Goes around the pages under a [GlassTabBar]. The bar covers the end of a page
/// the way the system's own bar does, so the buttons there keep clear of it.
class UnderGlassTabBar extends StatelessWidget {
  const UnderGlassTabBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        viewPadding: media.viewPadding.copyWith(bottom: media.padding.bottom),
      ),
      child: child,
    );
  }
}

/// A bar of tabs that floats over the page like a piece of glass.
///
/// A bubble shows the chosen tab. A tap slides it there. A finger that stays
/// on the bar lifts the bubble and takes it along, and the tab it is left on
/// opens.
class GlassTabBar extends StatefulWidget {
  const GlassTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    this.quality = GlassQuality.plain,
    this.program,
  });

  final List<GlassTab> tabs;
  final int selected;
  final ValueChanged<int> onSelected;
  final GlassQuality quality;

  /// Needed for [GlassQuality.liquid].
  final ui.FragmentProgram? program;

  static const double height = 62;
  static const double _maxWidth = 460;
  static const double _side = 16;

  /// Room for the bubble, which grows out of the bar while it moves.
  static const double _above = 10;

  @override
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<GlassTabBar>
    with TickerProviderStateMixin {
  static const _inset = 4.0;
  static final _slide = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 260,
    ratio: 0.8,
  );
  static final _chase = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 900,
    ratio: 0.9,
  );

  /// Where the bubble is: 0 is the first tab, 1 the second.
  late final _position = _Spring(
    vsync: this,
    value: widget.selected.toDouble(),
    onRest: _settle,
  );

  /// How far the bubble is lifted off the bar.
  late final _lift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    reverseDuration: const Duration(milliseconds: 340),
  );
  late final _moving = Listenable.merge([_position, _lift]);

  bool _held = false;
  bool _still = false;
  int _over = 0;
  Offset _finger = Offset.zero;
  double _width = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = TogetherMotion.shouldReduceMotion(context);
  }

  @override
  void didUpdateWidget(GlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected != oldWidget.selected && !_held) {
      _moveTo(widget.selected.toDouble(), _slide);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    _lift.dispose();
    super.dispose();
  }

  double get _tabWidth => (_width - 2 * _inset) / widget.tabs.length;

  void _moveTo(double goal, SpringDescription spring) {
    if (_still) {
      _position.jumpTo(goal);
      return;
    }
    _raise();
    _position.goTo(goal, spring);
  }

  void _raise() {
    if (!_lift.isForwardOrCompleted) _lift.forward();
  }

  void _settle() {
    if (!_held) _lift.reverse();
  }

  void _press(Offset at) {
    _held = true;
    _finger = at;
    _over = widget.selected;
    if (!_still) _raise();
  }

  void _follow(Offset at) {
    final last = widget.tabs.length - 1;
    var goal = (at.dx - _inset) / _tabWidth - 0.5;
    final over = goal.round().clamp(0, last);
    // Past the ends the bubble gives way only a little.
    if (goal < 0) goal = -0.12 * (1 - math.exp(goal));
    if (goal > last) goal = last + 0.12 * (1 - math.exp(last - goal));
    if (over != _over) HapticFeedback.selectionClick();
    _over = over;
    _finger = at;
    _moveTo(goal, _chase);
  }

  void _letGo() {
    if (!_held) return;
    _held = false;
    _moveTo(_over.toDouble(), _slide);
    widget.onSelected(_over);
  }

  void _cancel() {
    if (!_held) return;
    _held = false;
    _moveTo(widget.selected.toDouble(), _slide);
  }

  void _tap(Offset at) {
    _held = false;
    final tab = ((at.dx - _inset) / _tabWidth).floor();
    _choose(tab.clamp(0, widget.tabs.length - 1));
  }

  void _choose(int tab) {
    if (tab != widget.selected) HapticFeedback.selectionClick();
    _moveTo(tab.toDouble(), _slide);
    widget.onSelected(tab);
  }

  Rect _bubble(Size bar) {
    final tab = (bar.width - 2 * _inset) / widget.tabs.length;
    final lift = Curves.easeOut.transform(_lift.value);
    // A quick bubble gets longer and thinner, like a drop.
    final speed = lift * _position.velocity.abs() / 16;
    final stretch = math.min(speed, 1.0);
    return Rect.fromCenter(
      center: Offset(_inset + (_position.value + 0.5) * tab, bar.height / 2),
      width: tab + lift * 10 + stretch * tab * 0.22,
      height: bar.height - 2 * _inset + lift * 20 - stretch * 8,
    );
  }

  Map<Type, GestureRecognizerFactory> get _gestures => {
    TapGestureRecognizer:
        GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          () => TapGestureRecognizer(debugOwner: this),
          (tap) => tap
            ..onTapDown = ((details) => _press(details.localPosition))
            ..onTapUp = ((details) => _tap(details.localPosition))
            ..onTapCancel = _tapCancelled,
        ),
    HorizontalDragGestureRecognizer:
        GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
          () => HorizontalDragGestureRecognizer(debugOwner: this),
          (drag) => drag
            ..onStart = ((details) => _take(details.localPosition))
            ..onUpdate = ((details) => _follow(details.localPosition))
            ..onEnd = ((_) => _letGo())
            ..onCancel = _cancel,
        ),
    LongPressGestureRecognizer:
        GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
            debugOwner: this,
            duration: const Duration(milliseconds: 220),
          ),
          (press) => press
            ..onLongPressStart = ((details) => _take(details.localPosition))
            ..onLongPressMoveUpdate = ((details) =>
                _follow(details.localPosition))
            ..onLongPressEnd = ((_) => _letGo())
            ..onLongPressCancel = _cancel,
        ),
  };

  /// The finger stays longer or slides: one of the other two goes on.
  void _tapCancelled() => _cancel();

  void _take(Offset at) {
    _press(at);
    _follow(at);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The keyboard takes `padding` away while it is open. The bar must keep
    // its height, or the page above it would jump.
    final below = math.max(media.viewPadding.bottom + 4, GlassTabBar._side);
    final outer = EdgeInsets.fromLTRB(
      GlassTabBar._side + media.viewPadding.left,
      GlassTabBar._above,
      GlassTabBar._side + media.viewPadding.right,
      below,
    );
    if (media.viewInsets.bottom > below) {
      return SizedBox(height: outer.vertical + GlassTabBar.height);
    }
    final quality = media.highContrast ? GlassQuality.plain : widget.quality;
    final style = _GlassStyle.of(Theme.of(context).brightness, quality);

    return Padding(
      padding: outer,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: GlassTabBar._maxWidth),
          child: SizedBox(
            height: GlassTabBar.height,
            child: RepaintBoundary(
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    _width = constraints.maxWidth;
                    return _bar(style, quality);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar(_GlassStyle style, GlassQuality quality) {
    final program = quality == GlassQuality.liquid ? widget.program : null;
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      gestures: _gestures,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _ShadowPainter(style)),
          if (program != null)
            GlassLens(program: program, look: style.panel)
          else
            _PlainPanel(style: style, blurred: quality == GlassQuality.frosted),
          CustomPaint(
            painter: _BubblePainter(
              style: style,
              bubble: _bubble,
              lift: _lift,
              repaint: _moving,
            ),
          ),
          // The bubble shows its own copy of the tabs, so an icon changes
          // exactly at the edge of the bubble that slides over it.
          ClipPath(
            clipper: _BubbleClipper(_bubble, inside: false, reclip: _moving),
            child: _Tabs(tabs: widget.tabs, color: style.ink, chosen: false),
          ),
          ClipPath(
            clipper: _BubbleClipper(_bubble, inside: true, reclip: _moving),
            child: _Tabs(tabs: widget.tabs, color: style.accent, chosen: true),
          ),
          if (program != null)
            GlassLens(program: program, look: _liftedLook, repaint: _moving),
          IgnorePointer(
            child: CustomPaint(
              painter: _RimPainter(
                style: style,
                bubble: _bubble,
                lift: _lift,
                repaint: _moving,
              ),
            ),
          ),
          _TabTargets(
            tabs: widget.tabs,
            selected: widget.selected,
            focusColor: style.accent,
            onSelected: _choose,
          ),
        ],
      ),
    );
  }

  /// The bubble is clear glass only while it is off the bar. At rest there is
  /// nothing to bend, and nothing extra to draw.
  GlassLook? _liftedLook(Size size) {
    final lift = _lift.value;
    if (lift == 0) return null;
    return GlassLook(
      shape: _bubble(size),
      rim: 13,
      bend: 10 * lift,
      zoom: 1 + 0.07 * lift,
      drift: 0.09 * lift,
      glowAt: _finger,
      glowRadius: 60,
      glow: _held ? 0.07 * lift : 0,
    );
  }
}

/// A spring whose goal can move while it runs, as it does under a finger.
class _Spring extends ChangeNotifier {
  _Spring({
    required TickerProvider vsync,
    required this._value,
    required this.onRest,
  }) : _goal = _value {
    _ticker = vsync.createTicker(_tick);
  }

  final VoidCallback onRest;
  late final Ticker _ticker;
  late SpringDescription _spring;
  Duration _last = Duration.zero;
  double _value;
  double _goal;
  double _velocity = 0;

  double get value => _value;

  /// Per second.
  double get velocity => _velocity;

  void jumpTo(double value) {
    _ticker.stop();
    _value = _goal = value;
    _velocity = 0;
    notifyListeners();
  }

  void goTo(double goal, SpringDescription spring) {
    _goal = goal;
    _spring = spring;
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final passed = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final step = SpringSimulation(_spring, _value, _goal, _velocity);
    final seconds = math.min(passed, 0.05);
    _value = step.x(seconds);
    _velocity = step.dx(seconds);
    final resting = (_value - _goal).abs() < 0.001 && _velocity.abs() < 0.02;
    if (resting) {
      _ticker.stop();
      _value = _goal;
      _velocity = 0;
    }
    notifyListeners();
    if (resting) onRest();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// The colours of the glass. They are picked so that the letters stay
/// readable whatever lies behind: black in the light theme, white in the dark.
class _GlassStyle {
  const _GlassStyle({
    required this.ink,
    required this.accent,
    required this.tint,
    required this.darkest,
    required this.brightest,
    required this.colourfulness,
    required this.solid,
    required this.pill,
    required this.rimBright,
    required this.rimSoft,
    required this.edge,
    required this.shadow,
  });

  factory _GlassStyle.of(Brightness brightness, GlassQuality quality) {
    final plain = quality == GlassQuality.plain;
    return brightness == Brightness.dark
        ? _GlassStyle(
            ink: const Color(0xFFF4F1FA),
            accent: const Color(0xFFCFC4FA),
            tint: const Color(0x4D1E1C28),
            darkest: 0.07,
            brightest: 0.4,
            colourfulness: 0.75,
            solid: Color.fromRGBO(38, 35, 50, plain ? 0.97 : 0.78),
            pill: const Color(0xC0443C66),
            rimBright: const Color(0x80FFFFFF),
            rimSoft: const Color(0x14FFFFFF),
            edge: const Color(0x66000000),
            shadow: const Color(0x73000000),
          )
        : _GlassStyle(
            ink: const Color(0xFF292536),
            accent: const Color(0xFF5B45B0),
            tint: const Color(0x59FFFFFF),
            darkest: 0.6,
            brightest: 1,
            colourfulness: 0.85,
            solid: Color.fromRGBO(255, 255, 255, plain ? 0.97 : 0.76),
            pill: const Color(0xB8E4DDF9),
            rimBright: const Color(0xF2FFFFFF),
            rimSoft: const Color(0x4DFFFFFF),
            edge: const Color(0x1F3A3157),
            shadow: const Color(0x333A3157),
          );
  }

  final Color ink;
  final Color accent;
  final Color tint;
  final double darkest;
  final double brightest;
  final double colourfulness;

  /// The panel where the glass can't be bent.
  final Color solid;
  final Color pill;
  final Color rimBright;
  final Color rimSoft;
  final Color edge;
  final Color shadow;

  GlassLook panel(Size size) => GlassLook(
    shape: Offset.zero & size,
    rim: 20,
    bend: 26,
    blur: 3,
    drift: 0.08,
    tint: tint,
    darkest: darkest,
    brightest: brightest,
    colourfulness: colourfulness,
  );

  @override
  bool operator ==(Object other) =>
      other is _GlassStyle && other.ink == ink && other.solid == solid;

  @override
  int get hashCode => Object.hash(ink, solid);
}

RRect _capsule(Rect rect) =>
    RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide / 2));

class _PlainPanel extends StatelessWidget {
  const _PlainPanel({required this.style, required this.blurred});

  final _GlassStyle style;
  final bool blurred;

  @override
  Widget build(BuildContext context) {
    final color = ColoredBox(color: style.solid);
    return ClipRRect(
      borderRadius: BorderRadius.circular(GlassTabBar.height / 2),
      child: blurred
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: color,
            )
          : color,
    );
  }
}

/// A shadow around the bar and not under it: glass lets light through.
class _ShadowPainter extends CustomPainter {
  const _ShadowPainter(this.style);

  final _GlassStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final bar = _capsule(Offset.zero & size);
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect((Offset.zero & size).inflate(60))
          ..addRRect(bar),
      )
      ..drawRRect(
        bar.shift(const Offset(0, 6)),
        Paint()
          ..color = style.shadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ShadowPainter oldDelegate) => oldDelegate.style != style;
}

typedef _BubbleOf = Rect Function(Size bar);

/// The quiet fill of the bubble. It clears up as the bubble lifts.
class _BubblePainter extends CustomPainter {
  const _BubblePainter({
    required this.style,
    required this.bubble,
    required this.lift,
    super.repaint,
  });

  final _GlassStyle style;
  final _BubbleOf bubble;
  final Animation<double> lift;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = style.pill;
    canvas.drawRRect(
      _capsule(bubble(size)),
      Paint()..color = fill.withValues(alpha: fill.a * (1 - 0.65 * lift.value)),
    );
  }

  @override
  bool shouldRepaint(_BubblePainter oldDelegate) => oldDelegate.style != style;
}

/// The light on the edges: bright where it falls on the glass from above, a
/// little less where it leaves at the other side.
class _RimPainter extends CustomPainter {
  const _RimPainter({
    required this.style,
    required this.bubble,
    required this.lift,
    super.repaint,
  });

  final _GlassStyle style;
  final _BubbleOf bubble;
  final Animation<double> lift;

  @override
  void paint(Canvas canvas, Size size) {
    _draw(canvas, Offset.zero & size, 1);
    if (lift.value > 0) _draw(canvas, bubble(size), lift.value);
  }

  void _draw(Canvas canvas, Rect rect, double strength) {
    Color faded(Color color) => color.withValues(alpha: color.a * strength);
    canvas
      ..drawRRect(
        _capsule(rect.inflate(0.4)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = faded(style.edge),
      )
      ..drawRRect(
        _capsule(rect.deflate(0.7)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..shader = LinearGradient(
            begin: const Alignment(-0.4, -1),
            end: const Alignment(0.4, 1),
            colors: [
              faded(style.rimBright),
              faded(style.rimSoft),
              faded(style.rimSoft),
              faded(Color.lerp(style.rimSoft, style.rimBright, 0.6)!),
            ],
            stops: const [0, 0.4, 0.65, 1],
          ).createShader(rect),
      );
  }

  @override
  bool shouldRepaint(_RimPainter oldDelegate) => oldDelegate.style != style;
}

class _BubbleClipper extends CustomClipper<Path> {
  const _BubbleClipper(this.bubble, {required this.inside, super.reclip});

  final _BubbleOf bubble;
  final bool inside;

  @override
  Path getClip(Size size) {
    final path = Path()..addRRect(_capsule(bubble(size)));
    if (inside) return path;
    return path
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(20));
  }

  @override
  bool shouldReclip(_BubbleClipper oldClipper) => oldClipper.inside != inside;
}

/// The icons and names, for the eyes only.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.tabs, required this.color, required this.chosen});

  final List<GlassTab> tabs;
  final Color color;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _GlassTabBarState._inset,
        ),
        child: Row(
          children: [
            for (final tab in tabs)
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Badge.count(
                      count: tab.count,
                      isLabelVisible: tab.count > 0,
                      child: Icon(
                        chosen ? tab.selectedIcon : tab.icon,
                        size: 25,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tab.label,
                          maxLines: 1,
                          style: TextStyle(
                            color: color,
                            fontSize: 11,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The same tabs for screen readers and keyboards.
class _TabTargets extends StatelessWidget {
  const _TabTargets({
    required this.tabs,
    required this.selected,
    required this.focusColor,
    required this.onSelected,
  });

  final List<GlassTab> tabs;
  final int selected;
  final Color focusColor;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    return Semantics(
      role: SemanticsRole.tabBar,
      container: true,
      explicitChildNodes: true,
      child: Padding(
        padding: const EdgeInsets.all(_GlassTabBarState._inset),
        child: Row(
          children: [
            for (final (index, tab) in tabs.indexed)
              Expanded(
                child: _TabTarget(
                  key: ValueKey('tab-$index'),
                  label: [
                    tab.label,
                    if (tab.count > 0) '${tab.count}',
                    words.tabLabel(tabIndex: index + 1, tabCount: tabs.length),
                  ].join('\n'),
                  selected: index == selected,
                  focusColor: focusColor,
                  onSelected: () => onSelected(index),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabTarget extends StatefulWidget {
  const _TabTarget({
    super.key,
    required this.label,
    required this.selected,
    required this.focusColor,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final Color focusColor;
  final VoidCallback onSelected;

  @override
  State<_TabTarget> createState() => _TabTargetState();
}

class _TabTargetState extends State<_TabTarget> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      role: SemanticsRole.tab,
      container: true,
      button: true,
      selected: widget.selected,
      label: widget.label,
      onTap: widget.onSelected,
      child: FocusableActionDetector(
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onSelected();
              return null;
            },
          ),
        },
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: StadiumBorder(
              side: _focused
                  ? BorderSide(color: widget.focusColor, width: 2)
                  : BorderSide.none,
            ),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}
