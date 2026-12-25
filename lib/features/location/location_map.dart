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
    this.avatarUrl,
  });

  final String id;
  final LatLng point;
  final bool isMe;
  final bool isLive;
  final String name;

  /// What a screen reader says, for example "Laylo. Live, just now".
  final String label;
  final String? avatarUrl;
}

/// The map with both people on it. It keeps them in view until the person
/// moves the map by hand, and again after the button is pressed.
class LocationMap extends StatefulWidget {
  const LocationMap({
    super.key,
    required this.people,
    required this.tiles,
    this.coveredTop,
  });

  final List<PersonOnMap> people;
  final Widget tiles;

  /// How much of the top is hidden behind something else.
  final double Function()? coveredTop;

  @override
  State<LocationMap> createState() => LocationMapState();
}

class LocationMapState extends State<LocationMap>
    with SingleTickerProviderStateMixin {
  // The whole country, for as long as nobody shares anything.
  static const _uzbekistan = LatLng(41.2, 64.6);

  /// Measured only after the first frame, so that one goes by this.
  static const _usuallyCovered = 165.0;

  final _map = MapController();
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  VoidCallback? _glideStep;
  bool _ready = false;
  bool _movedByHand = false;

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
    if (!isNew && !moved) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (_movedByHand && !isNew)) return;
      if (isNew || !_allInView) showEverybody();
    });
  }

  @override
  void dispose() {
    _glide.dispose();
    _map.dispose();
    super.dispose();
  }

  double get _covered => widget.coveredTop?.call() ?? 0;

  /// The part of the map where a face can be seen whole.
  EdgeInsets _free(Size size, double covered) => EdgeInsets.fromLTRB(
    48,
    math.min(covered + 76, size.height * 0.55),
    48,
    math.min(40, size.height * 0.15),
  );

  bool get _allInView {
    if (!_ready) return true;
    final camera = _map.camera;
    final size = camera.nonRotatedSize;
    final visible = _free(
      size,
      _covered,
    ).deflateRect(Offset.zero & size).inflate(24);
    return widget.people.every(
      (person) => visible.contains(camera.latLngToScreenOffset(person.point)),
    );
  }

  CameraFit _fit(List<LatLng> points, Size size, double covered) =>
      CameraFit.coordinates(
        coordinates: points,
        padding: _free(size, covered),
        // Two people side by side would zoom in on a single doorstep.
        maxZoom: 16,
      );

  void showEverybody() {
    if (_movedByHand) setState(() => _movedByHand = false);
    _goTo([for (final person in widget.people) person.point]);
  }

  /// One person in the middle, as after a tap on the name.
  void show(LatLng point) {
    if (!_movedByHand) setState(() => _movedByHand = true);
    _goTo([point]);
  }

  void _goTo(List<LatLng> points) {
    if (!mounted || !_ready || points.isEmpty) return;
    final from = _map.camera;
    final to = _fit(points, from.nonRotatedSize, _covered).fit(from);
    if (_glideStep case final step?) _glide.removeListener(step);
    // A long way would only load streets that nobody looks at.
    final far =
        !from.visibleBounds.contains(to.center) ||
        (from.zoom - to.zoom).abs() > 3;
    if (far || MediaQuery.disableAnimationsOf(context)) {
      _map.move(to.center, to.zoom);
      return;
    }
    final center = LatLngTween(begin: from.center, end: to.center);
    final zoom = Tween<double>(begin: from.zoom, end: to.zoom);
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
                      _usuallyCovered,
                    ),
              minZoom: 3,
              maxZoom: 18,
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
                if (!_movedByHand) setState(() => _movedByHand = true);
              },
            ),
            children: [
              widget.tiles,
              for (final person in people)
                _MovingPin(key: ValueKey(person.id), person: person),
              const Align(alignment: Alignment.bottomRight, child: MapCredit()),
            ],
          ),
          if (people.isNotEmpty && _movedByHand)
            Positioned(
              right: 12,
              bottom: 34,
              child: FloatingActionButton.small(
                heroTag: 'map-everybody',
                tooltip: tr(
                  context,
                  uz: 'Joylashuvga qaytish',
                  en: 'Back to the locations',
                ),
                onPressed: showEverybody,
                child: const Icon(Icons.center_focus_strong_rounded),
              ),
            ),
        ],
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
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 900),
      curve: Curves.easeInOut,
      builder: (context, point, pin) => MarkerLayer(
        markers: [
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
          opacity: person.isLive ? 1 : 0.55,
          child: person.isMe ? _Me(person) : _Partner(person),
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
      borderRadius: const BorderRadius.only(topLeft: Radius.circular(8)),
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
