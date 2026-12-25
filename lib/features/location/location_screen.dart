import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide MapType;
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/person_avatar.dart';
import 'avatar_marker.dart';
import 'location_controller.dart';
import 'location_problem.dart';
import 'location_sharing_service.dart';
import 'maps_availability.dart';
import 'shared_location.dart';

/// Where the two people are, as far as each of them shares it.
class LocationScreen extends StatefulWidget {
  const LocationScreen({
    super.key,
    required this.client,
    required this.coupleId,
    required this.userId,
    required this.userName,
    required this.partnerName,
    this.userAvatarUrl,
    this.partnerAvatarUrl,
    this.feed,
    this.sharing,
    this.hasMap = hasMapsKey,
  });

  final SupabaseClient client;
  final String coupleId;
  final String userId;
  final String userName;
  final String partnerName;
  final String? userAvatarUrl;
  final String? partnerAvatarUrl;

  /// Replaced in tests.
  final LocationFeed? feed;
  final LocationSharing? sharing;
  final Future<bool> Function() hasMap;

  @override
  State<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends State<LocationScreen> {
  late final LocationController _controller;
  late final AppLifecycleListener _lifecycle;

  /// Null until it is known.
  bool? _hasMap;

  @override
  void initState() {
    super.initState();
    _controller = LocationController(
      feed: widget.feed ?? SupabaseLocationFeed(widget.client, widget.coupleId),
      sharing: widget.sharing ?? LocationSharingService(widget.client),
      userId: widget.userId,
    )..start();
    _lifecycle = AppLifecycleListener(
      onShow: _controller.resume,
      onHide: _controller.pause,
    );
    unawaited(_findMap());
  }

  Future<void> _findMap() async {
    final hasMap = await widget.hasMap();
    if (mounted) setState(() => _hasMap = hasMap);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    final started = await _controller.share(
      languageCode: Localizations.localeOf(context).languageCode,
    );
    if (started && mounted) {
      _say(
        tr(
          context,
          uz: 'Joylashuvingiz bir soat davomida ko‘rinadi.',
          en: 'Your location is visible for one hour.',
        ),
      );
    }
  }

  Future<void> _stop() async {
    final stopped = await _controller.stop();
    if (stopped && mounted) {
      _say(
        tr(
          context,
          uz: 'Joylashuvingiz endi ko‘rinmaydi.',
          en: 'Your location is no longer visible.',
        ),
      );
    }
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openOutside(LatLng point, String name) async {
    final at = '${point.latitude},${point.longitude}';
    final uri = defaultTargetPlatform == TargetPlatform.android && !kIsWeb
        ? Uri.parse('geo:$at?q=$at(${Uri.encodeComponent(name)})')
        : Uri.https('www.google.com', '/maps/search/', {
            'api': '1',
            'query': at,
          });
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      if (kDebugMode) debugPrint('Open map: $error');
    }
    if (!opened && mounted) {
      _say(
        tr(
          context,
          uz: 'Telefonda xarita ilovasi topilmadi.',
          en: 'No map app was found on this phone.',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final hasMap = _hasMap;
          if (hasMap == null || _controller.isFirstLoad) {
            return const Center(child: CircularProgressIndicator());
          }
          final people = _People(
            controller: _controller,
            screen: widget,
            onOpen: hasMap ? null : _openOutside,
          );
          final panel = _SharingPanel(
            controller: _controller,
            partnerName: widget.partnerName,
            onShare: _share,
            onStop: _stop,
          );
          if (!hasMap) {
            return RefreshIndicator(
              onRefresh: _controller.reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  for (final child in [people, panel, const _NoMapNote()])
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: child,
                      ),
                    ),
                ],
              ),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: people,
              ),
              Expanded(
                child: _LocationMap(controller: _controller, screen: widget),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: panel,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// "hozir", "5 daqiqa oldin", or the time of day once it is older.
String _ago(BuildContext context, DateTime at, DateTime now) {
  final minutes = now.difference(at).inMinutes;
  if (minutes < 1) return tr(context, uz: 'hozir', en: 'just now');
  if (minutes < 60) {
    return tr(context, uz: '$minutes daqiqa oldin', en: '$minutes min ago');
  }
  return DateFormat.Hm().format(at);
}

String _stateText(
  BuildContext context,
  SharedLocation? location,
  DateTime now,
) {
  if (location == null) {
    return tr(context, uz: 'Ulashmayapti', en: 'Not sharing');
  }
  if (location.point == null) {
    return tr(context, uz: 'Joylashuv aniqlanmoqda', en: 'Finding position');
  }
  final ago = _ago(context, location.updatedAt, now);
  return location.isStale(now)
      ? tr(context, uz: 'Eskirgan, $ago', en: 'Out of date, $ago')
      : tr(context, uz: 'Jonli, $ago', en: 'Live, $ago');
}

class _People extends StatelessWidget {
  const _People({
    required this.controller,
    required this.screen,
    required this.onOpen,
  });

  final LocationController controller;
  final LocationScreen screen;

  /// Set when the position can only be seen in another map app.
  final void Function(LatLng point, String name)? onOpen;

  @override
  Widget build(BuildContext context) {
    final mine = controller.mine;
    final partner = controller.partner;
    final a = mine?.point;
    final b = partner?.point;
    final error = controller.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              _Person(
                name: screen.partnerName,
                avatarUrl: screen.partnerAvatarUrl,
                state: _stateText(context, partner, controller.now),
                live: controller.isLive(partner),
                onOpen: onOpen == null || b == null
                    ? null
                    : () => onOpen!(b, screen.partnerName),
              ),
              const Divider(height: 1),
              _Person(
                name: tr(context, uz: 'Siz', en: 'You'),
                avatarName: screen.userName,
                avatarUrl: screen.userAvatarUrl,
                state: _stateText(context, mine, controller.now),
                live: controller.isLive(mine),
              ),
            ],
          ),
        ),
        if (a != null && b != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              tr(
                context,
                uz: 'Orangizda ${distanceLabel(metersBetween(a, b))}',
                en: '${distanceLabel(metersBetween(a, b))} apart',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _Problem(
              text: friendlyError(context, error),
              action: tr(context, uz: 'Qayta urinish', en: 'Try again'),
              onAction: controller.reload,
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _Person extends StatelessWidget {
  const _Person({
    required this.name,
    this.avatarName,
    required this.avatarUrl,
    required this.state,
    required this.live,
    this.onOpen,
  });

  final String name;

  /// Gives the picture its first letter where [name] is a word like "You".
  final String? avatarName;
  final String? avatarUrl;
  final String state;
  final bool live;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          PersonAvatar(url: avatarUrl, name: avatarName ?? name, radius: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                Row(
                  children: [
                    if (live) ...[
                      const Icon(
                        Icons.circle,
                        size: 9,
                        color: TogetherColors.success,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        state,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (onOpen != null)
            TextButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.near_me_outlined, size: 18),
              label: Text(tr(context, uz: 'Xarita', en: 'Map')),
            ),
        ],
      ),
    );
  }
}

/// My own switch: what is shared, until when, and how to end it.
class _SharingPanel extends StatelessWidget {
  const _SharingPanel({
    required this.controller,
    required this.partnerName,
    required this.onShare,
    required this.onStop,
  });

  final LocationController controller;
  final String partnerName;
  final VoidCallback onShare;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = controller.isBusy;
    final sharing = controller.isSharing;
    final until = controller.mine?.expiresAt;
    final notice = controller.notice;
    final hour = tr(context, uz: 'Yana 1 soat', en: 'One more hour');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _notice(context, notice),
          ),
        if (sharing)
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: busy ? null : onStop,
                  icon: busy
                      ? const _Spinner()
                      : const Icon(Icons.stop_rounded),
                  label: Text(tr(context, uz: 'To‘xtatish', en: 'Stop')),
                ),
              ),
              if (controller.isRunning) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : controller.extend,
                    child: Text(hour, textAlign: TextAlign.center),
                  ),
                ),
              ],
            ],
          )
        else
          FilledButton.icon(
            onPressed: busy ? null : onShare,
            icon: busy
                ? const _Spinner()
                : const Icon(Icons.my_location_rounded),
            label: Text(
              tr(
                context,
                uz: 'Joylashuvimni ulashish',
                en: 'Share my location',
              ),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          sharing
              ? until == null
                    ? tr(
                        context,
                        uz: 'Joylashuvingiz ulashilmoqda.',
                        en: 'Your location is being shared.',
                      )
                    : tr(
                        context,
                        uz: 'Joylashuvingiz soat ${DateFormat.Hm().format(until)} gacha ko‘rinadi.',
                        en: 'Your location is visible until ${DateFormat.Hm().format(until)}.',
                      )
              : kIsWeb
              ? tr(
                  context,
                  uz: '$partnerName sizni 1 soat ko‘radi. Bu sahifa ochiq tursin.',
                  en: '$partnerName will see you for 1 hour. Keep this page open.',
                )
              : tr(
                  context,
                  uz: '$partnerName sizni 1 soat ko‘radi. Istalgan payt to‘xtata olasiz.',
                  en: '$partnerName will see you for 1 hour. You can stop at any time.',
                ),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _notice(BuildContext context, Object notice) {
    final problem = notice is LocationException ? notice.problem : null;
    final fixable = switch (problem) {
      LocationProblem.gpsOff ||
      LocationProblem.deniedForever ||
      LocationProblem.notificationsOff => !kIsWeb,
      _ => false,
    };
    return _Problem(
      text: locationErrorText(context, notice),
      action: fixable ? tr(context, uz: 'Sozlamalar', en: 'Settings') : null,
      onAction: () => controller.openSettingsFor(problem!),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 18,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}

class _Problem extends StatelessWidget {
  const _Problem({required this.text, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: colors.onErrorContainer),
              ),
            ),
            if (action != null)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: colors.onErrorContainer,
                ),
                child: Text(action!),
              ),
          ],
        ),
      ),
    );
  }
}

class _NoMapNote extends StatelessWidget {
  const _NoMapNote();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Text(
        tr(
          context,
          uz: 'Ilova ichidagi xarita hali yoqilmagan. Joylashuvni telefoningizdagi xarita ilovasida ochishingiz mumkin.',
          en: 'The map inside the app isn’t set up yet. You can open a location in your phone’s map app.',
        ),
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _LocationMap extends StatefulWidget {
  const _LocationMap({required this.controller, required this.screen});

  final LocationController controller;
  final LocationScreen screen;

  @override
  State<_LocationMap> createState() => _LocationMapState();
}

class _LocationMapState extends State<_LocationMap> {
  static const _tashkent = LatLng(41.3111, 69.2797);

  GoogleMapController? _map;
  MapType _type = MapType.normal;
  BitmapDescriptor? _myPin;
  BitmapDescriptor? _partnerPin;
  bool _pinsRequested = false;

  /// The people the camera has already been moved to.
  Set<String> _shown = const {};

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_followNewPeople);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pinsRequested) return;
    _pinsRequested = true;
    unawaited(_drawPins());
  }

  @override
  void didUpdateWidget(_LocationMap old) {
    super.didUpdateWidget(old);
    if (old.screen.userAvatarUrl != widget.screen.userAvatarUrl ||
        old.screen.partnerAvatarUrl != widget.screen.partnerAvatarUrl) {
      unawaited(_drawPins());
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_followNewPeople);
    super.dispose();
  }

  Future<void> _drawPins() async {
    Future<BitmapDescriptor> pin(String name, String? url, Color ring) =>
        avatarMarker(
          name: name,
          ring: ring,
          pixelRatio: MediaQuery.devicePixelRatioOf(context),
          photo: url == null || url.isEmpty
              ? null
              : sizedNetworkImage(context, url, 48),
        );
    final screen = widget.screen;
    final pins = await Future.wait([
      pin(screen.userName, screen.userAvatarUrl, TogetherColors.primary),
      pin(screen.partnerName, screen.partnerAvatarUrl, TogetherColors.accent),
    ]);
    if (!mounted) return;
    setState(() {
      _myPin = pins[0];
      _partnerPin = pins[1];
    });
  }

  List<SharedLocation> get _people => [
    for (final person in [widget.controller.mine, widget.controller.partner])
      if (person?.point != null) person!,
  ];

  void _followNewPeople() {
    final people = {for (final person in _people) person.userId};
    final isNew = people.difference(_shown).isNotEmpty;
    if (isNew && _map == null) return;
    _shown = people;
    if (isNew) unawaited(_showEverybody());
  }

  Future<void> _showEverybody() async {
    final points = [for (final person in _people) person.point!];
    final map = _map;
    if (map == null || points.isEmpty) return;
    var south = points.first.latitude, north = south;
    var west = points.first.longitude, east = west;
    for (final point in points) {
      south = point.latitude < south ? point.latitude : south;
      north = point.latitude > north ? point.latitude : north;
      west = point.longitude < west ? point.longitude : west;
      east = point.longitude > east ? point.longitude : east;
    }
    // Two people side by side would zoom in on a single doorstep.
    final near = north - south < 0.002 && east - west < 0.002;
    await map.animateCamera(
      near
          ? CameraUpdate.newLatLngZoom(points.first, 15)
          : CameraUpdate.newLatLngBounds(
              LatLngBounds(
                southwest: LatLng(south, west),
                northeast: LatLng(north, east),
              ),
              64,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    final now = widget.controller.now;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: people.firstOrNull?.point ?? _tashkent,
            zoom: people.isEmpty ? 11 : 14,
          ),
          mapType: _type,
          colorScheme: dark ? MapColorScheme.dark : MapColorScheme.light,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          markers: {
            for (final person in people)
              Marker(
                markerId: MarkerId(person.userId),
                position: person.point!,
                alpha: person.isStale(now) ? 0.55 : 1,
                anchor: const Offset(0.5, 0.5),
                icon:
                    (person.userId == widget.screen.userId
                        ? _myPin
                        : _partnerPin) ??
                    BitmapDescriptor.defaultMarker,
                infoWindow: InfoWindow(
                  title: person.userId == widget.screen.userId
                      ? tr(context, uz: 'Siz', en: 'You')
                      : widget.screen.partnerName,
                  snippet: _stateText(context, person, now),
                ),
              ),
          },
          onMapCreated: (map) {
            _map = map;
            _followNewPeople();
          },
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: PointerInterceptor(
            child: Column(
              children: [
                FloatingActionButton.small(
                  heroTag: 'map-type',
                  tooltip: _type == MapType.normal
                      ? tr(context, uz: 'Sun’iy yo‘ldosh', en: 'Satellite')
                      : tr(context, uz: 'Oddiy xarita', en: 'Plain map'),
                  onPressed: () => setState(
                    () => _type = _type == MapType.normal
                        ? MapType.hybrid
                        : MapType.normal,
                  ),
                  child: Icon(
                    _type == MapType.normal
                        ? Icons.satellite_alt_rounded
                        : Icons.map_rounded,
                  ),
                ),
                if (people.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  FloatingActionButton.small(
                    heroTag: 'map-everybody',
                    tooltip: tr(
                      context,
                      uz: 'Joylashuvga qaytish',
                      en: 'Back to the locations',
                    ),
                    onPressed: _showEverybody,
                    child: const Icon(Icons.center_focus_strong_rounded),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
