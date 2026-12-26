import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/widgets/person_avatar.dart';
import 'shared_location.dart';

/// Somebody to draw on the map.
@immutable
class PersonOnMap {
  const PersonOnMap({
    required this.id,
    required this.point,
    required this.isMe,
    required this.isLive,
    required this.name,
    required this.label,
    this.updatedAt,
    this.isPrivate = false,
    this.avatarUrl,
  });

  final String id;
  final LatLng point;
  final bool isMe;
  final bool isLive;
  final String name;

  /// What a screen reader says, for example "Laylo. Live, just now".
  final String label;

  /// Each new time sends one ring out from the place.
  final DateTime? updatedAt;

  /// Only on my own screen: a plain dot, so it can't be taken for sharing.
  final bool isPrivate;
  final String? avatarUrl;
}

/// What the map keeps in view.
enum _View { everybody, onePerson, whateverTheHandChose }

/// The map with both people on it. It keeps them in view, or follows the one
/// who was tapped, until the person moves the map by hand.
class LocationMap extends StatefulWidget {
  const LocationMap({
    super.key,
    required this.people,
    required this.tiles,
    this.coveredTop,
    this.panel,
    this.onFindMe,
    this.isFindingMe = false,
  });

  final List<PersonOnMap> people;
  final Widget tiles;

  /// Looks for this phone's own place.
  final VoidCallback? onFindMe;
  final bool isFindingMe;

  /// How much of the top is hidden behind something else.
  final double Function()? coveredTop;

  /// Lies over the end of the map. The buttons and the credit stay above it.
  final Widget? panel;

  @override
  State<LocationMap> createState() => LocationMapState();
}

class LocationMapState extends State<LocationMap>
    with SingleTickerProviderStateMixin {
  // The whole country, for as long as nobody shares anything.
  static const _uzbekistan = LatLng(41.2, 64.6);

  /// Measured only after the first frame, so that one goes by this.
  static const _usuallyCovered = 90.0;
  static const _usualPanel = 150.0;

  static const _minZoom = 3.0;
  static const _maxZoom = 18.0;

  /// Two people side by side would zoom in on a single doorstep.
  static const _closest = 16.0;

  final _map = MapController();
  final _open = GlobalKey();
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  VoidCallback? _glideStep;
  bool _ready = false;
  _View _view = _View.everybody;
  String? _followed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_allInView) showEverybody();
    });
  }

  @override
  void didUpdateWidget(LocationMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = {
      for (final person in oldWidget.people) person.id: person.point,
    };
    final isNew = widget.people.any((person) => before[person.id] == null);
    final moved = widget.people.any(
      (person) => before[person.id] != person.point,
    );
    final isGone = _view == _View.onePerson && _pointOf(_followed) == null;
    if (!isNew && !moved && !isGone) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final point = _pointOf(_followed);
      switch (_view) {
        case _View.onePerson when point != null:
          if (before[_followed] != point) {
            _goTo([point], maxZoom: _map.camera.zoom);
          }
        case _View.whateverTheHandChose when !isNew:
          break;
        case _:
          if (isNew || isGone || !_allInView) showEverybody();
      }
    });
  }

  @override
  void dispose() {
    _glide.dispose();
    _map.dispose();
    super.dispose();
  }

  /// What hides the two ends of a map of this size.
  ({double top, double bottom}) _covered(Size size) => (
    top: widget.coveredTop?.call() ?? 0,
    bottom: size.height - (_open.currentContext?.size?.height ?? size.height),
  );

  /// The part of the map where a face can be seen whole. One person stands in
  /// the middle, two of them have to stay clear of the buttons on the right.
  EdgeInsets _free(
    Size size,
    ({double top, double bottom}) covered,
    int people,
  ) {
    final open = math.max(0.0, size.height - covered.bottom);
    return EdgeInsets.fromLTRB(
      48,
      math.min(covered.top + 76, open * 0.55),
      people > 1 ? 100 : 48,
      covered.bottom + math.min(40, open * 0.15),
    );
  }

  bool get _allInView {
    if (!_ready) return true;
    final camera = _map.camera;
    final size = camera.nonRotatedSize;
    final visible = _free(
      size,
      _covered(size),
      widget.people.length,
    ).deflateRect(Offset.zero & size).inflate(24);
    return widget.people.every(
      (person) => visible.contains(camera.latLngToScreenOffset(person.point)),
    );
  }

  LatLng? _pointOf(String? id) =>
      widget.people.where((person) => person.id == id).firstOrNull?.point;

  CameraFit _fit(
    List<LatLng> points,
    Size size,
    ({double top, double bottom}) covered, {
    double maxZoom = _closest,
  }) => CameraFit.coordinates(
    coordinates: points,
    padding: _free(size, covered, points.length),
    maxZoom: maxZoom,
  );

  void _look(_View view, [String? followed]) {
    if (_view == view && _followed == followed) return;
    setState(() {
      _view = view;
      _followed = followed;
    });
  }

  void showEverybody() {
    _look(_View.everybody);
    _goTo([for (final person in widget.people) person.point]);
  }

  /// Keeps one person in the middle, also while they move.
  void follow(String id) {
    final point = _pointOf(id);
    if (point == null) return;
    _look(_View.onePerson, id);
    _goTo([point], maxZoom: math.max(_map.camera.zoom, _closest));
  }

  void _zoomBy(double step) {
    if (!_ready) return;
    final zoom = (_map.camera.zoom.roundToDouble() + step).clamp(
      _minZoom,
      _maxZoom,
    );
    final point = _view == _View.onePerson ? _pointOf(_followed) : null;
    if (point != null) {
      _goTo([point], maxZoom: zoom);
    } else {
      _look(_View.whateverTheHandChose);
      _glideTo(_map.camera.center, zoom);
    }
  }

  void _goTo(List<LatLng> points, {double maxZoom = _closest}) {
    if (!mounted || !_ready || points.isEmpty) return;
    final camera = _map.camera;
    final to = _fit(
      points,
      camera.nonRotatedSize,
      _covered(camera.nonRotatedSize),
      maxZoom: maxZoom,
    ).fit(camera);
    _glideTo(to.center, to.zoom);
  }

  void _glideTo(LatLng toCenter, double toZoom) {
    final from = _map.camera;
    if (_glideStep case final step?) _glide.removeListener(step);
    // A long way would only load streets that nobody looks at.
    final far =
        !from.visibleBounds.contains(toCenter) ||
        (from.zoom - toZoom).abs() > 3;
    if (far || MediaQuery.disableAnimationsOf(context)) {
      _map.move(toCenter, toZoom);
      return;
    }
    final center = LatLngTween(begin: from.center, end: toCenter);
    final zoom = Tween<double>(begin: from.zoom, end: toZoom);
    final curve = CurvedAnimation(parent: _glide, curve: Curves.easeInOutCubic);
    void step() => _map.move(center.evaluate(curve), zoom.evaluate(curve));
    _glideStep = step;
    _glide.addListener(step);
    unawaited(_glide.forward(from: 0));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final people = widget.people;
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _uzbekistan,
              initialZoom: 4.6,
              initialCameraFit: people.isEmpty
                  ? null
                  : _fit(
                      [for (final p in people) p.point],
                      box.biggest,
                      (
                        top: _usuallyCovered,
                        bottom: widget.panel == null
                            ? 0
                            : _usualPanel +
                                  MediaQuery.paddingOf(context).bottom,
                      ),
                    ),
              minZoom: _minZoom,
              maxZoom: _maxZoom,
              backgroundColor: dark
                  ? TogetherColors.darkSurfaceVariant
                  : TogetherColors.lightSurfaceVariant,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: () => _ready = true,
              onPositionChanged: (_, byHand) {
                if (!byHand) return;
                _glide.stop();
                _look(_View.whateverTheHandChose);
              },
            ),
            children: [
              widget.tiles,
              if (people.length == 2)
                _Between(people.first.point, people.last.point),
              for (final person in people)
                _MovingPin(key: ValueKey(person.id), person: person),
            ],
          ),
          Column(
            children: [
              Expanded(
                key: _open,
                child: LayoutBuilder(
                  builder: (context, open) => Stack(
                    children: [
                      const Positioned(
                        right: 12,
                        bottom: 6,
                        child: MapCredit(),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 38,
                        child: _Controls(
                          // On a very low map the pinch has to do.
                          canZoom: open.maxHeight > 330,
                          onZoom: _zoomBy,
                          onFindMe: widget.onFindMe,
                          isFindingMe: widget.isFindingMe,
                          onEverybody:
                              people.isEmpty ||
                                  _view == _View.everybody ||
                                  (people.length == 1 &&
                                      _view == _View.onePerson)
                              ? null
                              : showEverybody,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ?widget.panel,
            ],
          ),
        ],
      ),
    );
  }
}

/// Everything a thumb needs, in one column.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.canZoom,
    required this.onZoom,
    required this.onFindMe,
    required this.isFindingMe,
    required this.onEverybody,
  });

  final bool canZoom;
  final ValueChanged<double> onZoom;
  final VoidCallback? onFindMe;
  final bool isFindingMe;
  final VoidCallback? onEverybody;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        if (onEverybody case final onEverybody?)
          _Buttons([
            IconButton(
              onPressed: onEverybody,
              tooltip: tr(
                context,
                uz: 'Joylashuvga qaytish',
                en: 'Back to the locations',
              ),
              icon: const Icon(Icons.zoom_out_map_rounded),
            ),
          ]),
        if (canZoom)
          _Buttons([
            IconButton(
              onPressed: () => onZoom(1),
              tooltip: tr(context, uz: 'Yaqinlashtirish', en: 'Zoom in'),
              icon: const Icon(Icons.add_rounded),
            ),
            IconButton(
              onPressed: () => onZoom(-1),
              tooltip: tr(context, uz: 'Uzoqlashtirish', en: 'Zoom out'),
              icon: const Icon(Icons.remove_rounded),
            ),
          ]),
        if (onFindMe != null)
          _Buttons([
            IconButton(
              onPressed: isFindingMe ? null : onFindMe,
              tooltip: tr(context, uz: 'Mening joyim', en: 'My place'),
              icon: isFindingMe
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location_rounded),
            ),
          ]),
      ],
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.95),
    elevation: 3,
    shadowColor: Colors.black38,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(mainAxisSize: MainAxisSize.min, children: children),
  );
}

const _glideTime = Duration(milliseconds: 1500);

Duration _glideTimeIn(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : _glideTime;

/// A dashed line from one person to the other. It moves in step with the pins.
class _Between extends StatelessWidget {
  const _Between(this.a, this.b);

  final LatLng a;
  final LatLng b;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<LatLng>(
      tween: _PointTween(a),
      duration: _glideTimeIn(context),
      curve: Curves.easeInOut,
      builder: (context, a, _) => TweenAnimationBuilder<LatLng>(
        tween: _PointTween(b),
        duration: _glideTimeIn(context),
        curve: Curves.easeInOut,
        builder: (context, b, _) => PolylineLayer(
          polylines: [
            Polyline(
              points: [a, b],
              strokeWidth: 3.5,
              color: TogetherColors.primary.withValues(alpha: 0.8),
              pattern: const StrokePattern.dotted(spacingFactor: 2.4),
            ),
          ],
        ),
      ),
    );
  }
}

/// Glides to a new position. Only this one layer is drawn again for it.
class _MovingPin extends StatelessWidget {
  const _MovingPin({super.key, required this.person});

  final PersonOnMap person;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<LatLng>(
      tween: _PointTween(person.point),
      duration: _glideTimeIn(context),
      curve: Curves.easeInOut,
      builder: (context, point, pin) => MarkerLayer(
        markers: [
          if (person.isLive)
            Marker(
              point: point,
              width: 96,
              height: 96,
              child: _Ripple(
                beat: person.updatedAt,
                color: person.isMe
                    ? TogetherColors.primary
                    : TogetherColors.accent,
              ),
            ),
          Marker(
            point: point,
            width: person.isMe ? 40 : 52,
            height: person.isMe ? 40 : 62,
            // My circle lies on the place, the partner's pin stands on it, so
            // both can be seen at the same address.
            alignment: person.isMe ? Alignment.center : Alignment.topCenter,
            child: pin!,
          ),
        ],
      ),
      child: Semantics(
        container: true,
        label: person.label,
        excludeSemantics: true,
        child: Opacity(
          opacity: person.isLive || person.isPrivate ? 1 : 0.55,
          child: person.isPrivate
              ? const _MyDot()
              : person.isMe
              ? _Me(person)
              : _Partner(person),
        ),
      ),
    );
  }
}

class _PointTween extends Tween<LatLng> {
  _PointTween(LatLng end) : super(end: end);

  @override
  LatLng lerp(double t) {
    final from = begin!, to = end!;
    // Across half a town there is no walk to be shown.
    if (metersBetween(from, to) > 3000) return to;
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }
}

/// One ring for each position that arrives: the picture is alive, and between
/// two positions nothing has to be drawn.
class _Ripple extends StatefulWidget {
  const _Ripple({required this.beat, required this.color});

  final DateTime? beat;
  final Color color;

  @override
  State<_Ripple> createState() => _RippleState();
}

class _RippleState extends State<_Ripple> with SingleTickerProviderStateMixin {
  late final _ring = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
    value: 1,
  );

  @override
  void didUpdateWidget(_Ripple oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.beat == widget.beat) return;
    if (!MediaQuery.disableAnimationsOf(context)) {
      unawaited(_ring.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: CustomPaint(painter: _RipplePainter(_ring, widget.color)),
    ),
  );
}

class _RipplePainter extends CustomPainter {
  _RipplePainter(this.ring, this.color) : super(repaint: ring);

  final Animation<double> ring;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOut.transform(ring.value);
    if (t == 1) return;
    canvas.drawCircle(
      size.center(Offset.zero),
      size.shortestSide / 2 * (0.3 + 0.7 * t),
      Paint()..color = color.withValues(alpha: 0.35 * (1 - t)),
    );
  }

  @override
  bool shouldRepaint(_RipplePainter old) => old.color != color;
}

/// My place on my own screen only.
class _MyDot extends StatelessWidget {
  const _MyDot();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: const Color(0xFF3B82F6),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
    ),
  );
}

class _Me extends StatelessWidget {
  const _Me(this.person);

  final PersonOnMap person;

  @override
  Widget build(BuildContext context) => _Ring(
    color: TogetherColors.primary,
    child: PersonAvatar(url: person.avatarUrl, name: person.name, radius: 15),
  );
}

class _Partner extends StatelessWidget {
  const _Partner(this.person);

  final PersonOnMap person;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.topCenter,
    children: [
      const Positioned(
        bottom: 0,
        child: CustomPaint(
          size: Size(16, 14),
          painter: _Tip(TogetherColors.accent),
        ),
      ),
      SizedBox.square(
        dimension: 52,
        child: _Ring(
          color: TogetherColors.accent,
          child: PersonAvatar(
            url: person.avatarUrl,
            name: person.name,
            radius: 21,
          ),
        ),
      ),
    ],
  );
}

class _Ring extends StatelessWidget {
  const _Ring({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      border: Border.all(color: color, width: 3),
      boxShadow: const [
        BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
      ],
    ),
    child: Center(child: child),
  );
}

class _Tip extends CustomPainter {
  const _Tip(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close(),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_Tip old) => old.color != color;
}

/// OpenStreetMap's licence asks for its name on every map, with a link.
class MapCredit extends StatelessWidget {
  const MapCredit({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: () => unawaited(_open()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(
            '© OpenStreetMap contributors',
            style: theme.textTheme.labelSmall,
          ),
        ),
      ),
    );
  }

  Future<void> _open() async {
    try {
      await launchUrl(
        Uri.https('www.openstreetmap.org', '/copyright'),
        mode: LaunchMode.externalApplication,
      );
    } catch (error) {
      if (kDebugMode) debugPrint('Open licence: $error');
    }
  }
}
