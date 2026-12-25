import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide MapType;

import 'core/localization.dart';
import 'core/responsive_layout.dart';
import 'core/supabase_config.dart';
import 'core/location/avatar_marker_cache.dart';
import 'location_sharing_service.dart';

const _staleAfter = Duration(minutes: 2);

bool isSharedLocationStale(DateTime updatedAt, {DateTime? now}) =>
    (now ?? DateTime.now()).difference(updatedAt.toLocal()) > _staleAfter;

class LocationScreen extends StatefulWidget {
  const LocationScreen({
    required this.client,
    required this.coupleId,
    required this.userId,
    required this.userName,
    required this.partnerName,
    this.userAvatarPath,
    this.partnerUserId,
    this.partnerAvatarPath,
    super.key,
  });

  final SupabaseClient client;
  final String? coupleId;
  final String? userId;
  final String userName;
  final String partnerName;
  final String? userAvatarPath;
  final String? partnerUserId;
  final String? partnerAvatarPath;

  @override
  State<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends State<LocationScreen> {
  GoogleMapController? _mapController;
  Stream<List<Map<String, dynamic>>>? _locationStream;
  Timer? _freshnessTimer;
  final Set<String> _fittedUserIds = {};
  bool _mapReady = false;
  bool _serviceRunning = false;
  bool _webSharing = false;
  bool _working = false;
  MapType _mapType = MapType.normal;
  Map<String, BitmapDescriptor> _avatarMarkers = {};
  List<SharedLocation> _currentLocations = [];
  String _lastFitIds = '';
  final Set<String> _prevStaleUserIds = {};

  @override
  void initState() {
    super.initState();
    _setLocationStream();
    if (!kIsWeb) {
      unawaited(_refreshServiceState());
      FlutterForegroundTask.addTaskDataCallback(_onTaskData);
    }
    _freshnessTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted) return;
      final locations = _currentLocations;
      final nowStale = locations.where((l) => l.isStale).map((l) => l.userId).toSet();
      if (nowStale != _prevStaleUserIds) {
        _prevStaleUserIds
          ..clear()
          ..addAll(nowStale);
        setState(() {});
      }
    });
    _loadAvatarMarkers();
  }

  Future<void> _loadAvatarMarkers() async {
    final markers = <String, BitmapDescriptor>{};
    if (widget.userId != null && widget.userAvatarPath != null) {
      final marker = await AvatarMarkerCache.getMarker(
        client: widget.client,
        userId: widget.userId!,
        avatarPath: widget.userAvatarPath!,
        isOwn: true,
      );
      markers[widget.userId!] = marker;
    }
    if (widget.partnerUserId != null && widget.partnerAvatarPath != null) {
      final marker = await AvatarMarkerCache.getMarker(
        client: widget.client,
        userId: widget.partnerUserId!,
        avatarPath: widget.partnerAvatarPath!,
        isOwn: false,
      );
      markers[widget.partnerUserId!] = marker;
    }
    if (mounted) {
      setState(() {
        _avatarMarkers = markers;
      });
    }
  }

  @override
  void didUpdateWidget(covariant LocationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coupleId != widget.coupleId) {
      _setLocationStream();
      _fittedUserIds.clear();
    }
  }

  @override
  void dispose() {
    _freshnessTimer?.cancel();
    if (!kIsWeb) {
      FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    }
    _mapController?.dispose();
    AvatarMarkerCache.clearCache();
    super.dispose();
  }

  void _setLocationStream() {
    final coupleId = widget.coupleId;
    _locationStream = coupleId == null
        ? null
        : widget.client
              .from('shared_locations')
              .stream(primaryKey: ['user_id'])
              .eq('couple_id', coupleId);
  }

  Future<void> _refreshServiceState() async {
    final running = await FlutterForegroundTask.isRunningService;
    if (mounted) setState(() => _serviceRunning = running);
  }

  void _onTaskData(Object data) {
    if (!mounted || data is! Map) return;
    final message = data['error'];
    if (message is String && message.isNotEmpty) _showMessage(message);
    if (data.containsKey('updatedAt')) setState(() {});
  }

  Future<void> _enableSharing() async {
    final languageCode = Localizations.localeOf(context).languageCode;
    setState(() => _working = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (kIsWeb) {
          _showMessage('Brauzer ishlatayotgan qurilmada GPS\'ni yoqing.');
          return;
        }
        final openSettings = await _confirmSettings(
          title: 'GPS o\'chiq',
          message:
              'Joylashuv ulashish uchun qurilma sozlamalarida GPS xizmatini '
              'yoqing.',
          buttonLabel: 'GPS sozlamalari',
        );
        if (openSettings) await Geolocator.openLocationSettings();
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (kIsWeb) {
          _showMessage(
            'Brauzer manzil satridagi qulf belgisidan joylashuv ruxsatini '
            'yoqing va sahifani qayta yuklang.',
          );
          return;
        }
        final openSettings = await _confirmSettings(
          title: 'Joylashuv ruxsati kerak',
          message: permission == LocationPermission.deniedForever
              ? 'Joylashuv ruxsati avval rad etilgan. Davom etish uchun '
                    'ilova sozlamalarida ruxsat bering.'
              : 'Joylashuv ruxsatisiz ulashishni boshlash mumkin emas.',
          buttonLabel: 'Ilova sozlamalari',
        );
        if (openSettings) await Geolocator.openAppSettings();
        return;
      }

      if (kIsWeb) {
        await LocationSharingService.startWeb(
          widget.client,
          onError: (message) {
            if (mounted) _showMessage(message);
          },
        );
        if (mounted) {
          setState(() => _webSharing = true);
          _showMessage(
            'Joylashuv sahifa ochiq turganda juftingizga ulashiladi.',
          );
        }
        return;
      }

      if (permission != LocationPermission.always) {
        final openSettings = await _confirmSettings(
          title: 'Doimiy ruxsat kerak',
          message:
              'Fon rejimida joylashuv ulashish uchun Android sozlamalarida '
              'Joylashuv ruxsatini "Har doim ruxsat berish" qilib tanlang. '
              'Bu ruxsatni ilova sizning o\'rningizga yoqa olmaydi.',
          buttonLabel: 'Ilova sozlamalari',
        );
        if (openSettings) await Geolocator.openAppSettings();
        return;
      }

      await LocationSharingService.start(
        widget.client,
        languageCode: languageCode,
      );
      if (mounted) {
        setState(() => _serviceRunning = true);
        _showMessage(
          'Joylashuv ulashish yoqildi. Bildirishnoma doim ko\'rinib turadi.',
        );
      }
    } catch (error) {
      if (mounted) _showMessage('Joylashuv ulashilmadi: $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<bool> _confirmSettings({
    required String title,
    required String message,
    required String buttonLabel,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr(context, uz: 'Bekor qilish', en: 'Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(buttonLabel),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _stopSharing() async {
    setState(() => _working = true);
    try {
      await LocationSharingService.stop(widget.client);
      if (mounted) {
        setState(() {
          _serviceRunning = false;
          _webSharing = false;
        });
        _showMessage('Joylashuv ulashish to\'xtatildi.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Joylashuvni to\'xtatishda xatolik: $error');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _onMapReady(List<SharedLocation> locations) {
    _mapReady = true;
    _fitLocations(locations);
  }

  void _fitLocations(List<SharedLocation> locations) {
    if (!_mapReady) return;
    final visibleLocations = locations
        .where((location) => location.point != null)
        .toList();
    final visibleUserIds = visibleLocations
        .map((location) => location.userId)
        .toSet();
    _fittedUserIds.removeWhere((userId) => !visibleUserIds.contains(userId));
    if (!visibleLocations.any(
      (location) => !_fittedUserIds.contains(location.userId),
    )) {
      return;
    }
    _fittedUserIds.addAll(visibleUserIds);
    _moveMap(visibleLocations.map((location) => location.point!).toList());
  }

  void _fitCurrentLocations(List<SharedLocation> locations) {
    final points = locations
        .map((location) => location.point)
        .whereType<LatLng>()
        .toList();
    if (points.isNotEmpty) _moveMap(points);
  }

  void _moveMap(List<LatLng> points) {
    final controller = _mapController;
    if (!_mapReady || controller == null || points.isEmpty) return;
    if (points.length == 1) {
      unawaited(
        controller.animateCamera(CameraUpdate.newLatLngZoom(points.first, 15)),
      );
      return;
    }
    final south = points.map((point) => point.latitude).reduce(mathMin);
    final north = points.map((point) => point.latitude).reduce(mathMax);
    final west = points.map((point) => point.longitude).reduce(mathMin);
    final east = points.map((point) => point.longitude).reduce(mathMax);
    final bounds = LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );
    unawaited(
      controller.animateCamera(
        bounds.southwest == bounds.northeast
            ? CameraUpdate.newLatLngZoom(points.first, 15)
            : CameraUpdate.newLatLngBounds(bounds, 72),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.coupleId == null) return _notPaired(context);

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _locationStream,
      builder: (context, snapshot) {
        final locations = (snapshot.data ?? const <Map<String, dynamic>>[])
            .map(SharedLocation.tryParse)
            .whereType<SharedLocation>()
            .toList();
        _currentLocations = locations;
        SharedLocation? ownLocation;
        SharedLocation? partnerLocation;
        for (final location in locations) {
          if (location.userId == widget.userId) {
            ownLocation = location;
          } else {
            partnerLocation = location;
          }
        }
        final canStop = _serviceRunning || _webSharing || ownLocation != null;
        final mapPoints = locations
            .map((location) => location.point)
            .whereType<LatLng>()
            .toList();

        if (locations.isNotEmpty) {
          final currentIds = locations.map((l) => l.userId).toSet().toString();
          if (currentIds != _lastFitIds) {
            _lastFitIds = currentIds;
            WidgetsBinding.instance.addPostFrameCallback((_) => _fitLocations(locations));
          }
        }

        final padding = context.responsivePadding;
        final isDesktop = context.isDesktop;
        final statusSpacing = isDesktop ? 16.0 : 8.0;
        final topVertical = isDesktop ? 16.0 : 10.0;
        final bottomVertical = isDesktop ? 14.0 : 10.0;
        final sectionGap = isDesktop ? 12.0 : 8.0;
        final fabBottom = isDesktop ? 28.0 : 20.0;
        final fabRight = isDesktop ? 20.0 : 12.0;
        final mapRadius = isDesktop ? 24.0 : 20.0;

        return Column(
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  padding,
                  topVertical,
                  padding,
                  bottomVertical,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.map_rounded, color: theme.colorScheme.primary),
                        SizedBox(width: isDesktop ? 12 : 10),
                        Expanded(
                          child: Text(
                            tr(context, uz: 'Xarita', en: 'Map'),
                            style: (isDesktop
                                    ? theme.textTheme.headlineSmall
                                    : theme.textTheme.titleLarge)
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          tooltip: tr(
                            context,
                            uz: 'Joylashuvlarni ko\'rsatish',
                            en: 'Show locations',
                          ),
                          onPressed: () => _fitCurrentLocations(locations),
                          icon: const Icon(Icons.center_focus_strong_rounded),
                        ),
                      ],
                    ),
                    SizedBox(height: sectionGap),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _personStatus(
                            context,
                            name: widget.userName,
                            location: ownLocation,
                            isOwn: true,
                          ),
                        ),
                        SizedBox(width: statusSpacing),
                        Expanded(
                          child: _personStatus(
                            context,
                            name: widget.partnerName,
                            location: partnerLocation,
                            isOwn: false,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: sectionGap),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _working
                            ? null
                            : canStop
                                ? _stopSharing
                                : _enableSharing,
                        icon: _working
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Icon(
                                canStop
                                    ? Icons.location_off_rounded
                                    : Icons.my_location_rounded,
                              ),
                        label: Text(
                          _working
                              ? tr(context, uz: 'Kuting...', en: 'Please wait...')
                              : canStop
                                  ? tr(
                                      context,
                                      uz: 'Ulashishni to\'xtatish',
                                      en: 'Stop sharing',
                                    )
                                  : tr(
                                      context,
                                      uz: 'Joylashuvimni ulashish',
                                      en: 'Share my location',
                                    ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    SizedBox(height: isDesktop ? 8 : 4),
                    Text(
                      kIsWeb
                          ? tr(
                              context,
                              uz: 'Brauzerda joylashuv faqat sahifa ochiq turganda ulashiladi.',
                              en: 'On web, location is shared only while this page is open.',
                            )
                          : tr(
                              context,
                              uz: 'Faqat o\'zingiz yoqsangiz ulashiladi. Istalgan payt to\'xtatishingiz mumkin.',
                              en: 'Location is shared only when you turn it on. You can stop anytime.',
                            ),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (kIsWeb && googleMapsApiKey.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Google Maps web API kaliti sozlanmagan. README\'dagi '
                          'web kalit sozlamasini kiriting.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (snapshot.hasError)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: padding),
                child: Text(
                  'Joylashuvlarni yuklab bo\'lmadi. Supabase migrationlari '
                  'qo\'llanganini va internetni tekshiring. (${snapshot.error})',
                  style: TextStyle(color: theme.colorScheme.error),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            Expanded(
              child: ClipRRect(
                borderRadius:
                    BorderRadius.vertical(top: Radius.circular(mapRadius)),
                child: Stack(
                  children: [
                    GoogleMap(
                      initialCameraPosition: CameraPosition(
                        target: mapPoints.isNotEmpty
                            ? mapPoints.first
                            : const LatLng(41.3111, 69.2797),
                        zoom: mapPoints.isNotEmpty ? 14 : 11,
                      ),
                      mapType: _mapType,
                      myLocationEnabled: false,
                      myLocationButtonEnabled: false,
                      zoomControlsEnabled: false,
                      compassEnabled: true,
                      markers: {
                        for (final location in locations)
                          if (location.point != null)
                            Marker(
                              markerId: MarkerId(location.userId),
                              position: location.point!,
                              alpha: location.isStale ? 0.65 : 1,
                              icon: _avatarMarkers[location.userId] ??
                                  BitmapDescriptor.defaultMarkerWithHue(
                                    location.isStale
                                        ? BitmapDescriptor.hueYellow
                                        : location.userId == widget.userId
                                            ? BitmapDescriptor.hueAzure
                                            : BitmapDescriptor.hueRose,
                                  ),
                              infoWindow: InfoWindow(
                                title: location.userId == widget.userId
                                    ? widget.userName
                                    : widget.partnerName,
                                snippet: location.isStale
                                    ? tr(
                                        context,
                                        uz: 'Eskirgan joylashuv',
                                        en: 'Stale location',
                                      )
                                    : tr(
                                        context,
                                        uz: 'Jonli joylashuv · ${_formatUpdatedAt(location.updatedAt)}',
                                        en: 'Live location · ${_formatUpdatedAt(location.updatedAt)}',
                                      ),
                              ),
                            ),
                      },
                      onMapCreated: (controller) {
                        _mapController = controller;
                        _onMapReady(locations);
                      },
                    ),
                    if (mapPoints.isEmpty && !snapshot.hasError)
                      Center(
                        child: PointerInterceptor(
                          child: Card(
                            margin: EdgeInsets.all(padding),
                            child: Padding(
                              padding: EdgeInsets.all(isDesktop ? 20 : 16),
                              child: Text(
                                tr(
                                  context,
                                  uz: 'Xaritada joylashuv ko\'rinishi uchun har biringiz uni alohida ulashishingiz kerak.',
                                  en: 'Each of you must separately enable sharing for locations to appear.',
                                ),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: fabRight,
                      bottom: fabBottom,
                      child: PointerInterceptor(
                        child: SafeArea(
                          minimum: EdgeInsets.only(bottom: isDesktop ? 0 : 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FloatingActionButton.small(
                                heroTag: 'map_type',
                                tooltip: tr(
                                  context,
                                  uz: 'Xarita turini almashtirish',
                                  en: 'Change map type',
                                ),
                                onPressed: _toggleMapType,
                                child: Icon(_mapTypeIcon),
                              ),
                              SizedBox(height: isDesktop ? 12 : 10),
                              FloatingActionButton.small(
                                heroTag: 'map_center',
                                tooltip: tr(
                                  context,
                                  uz: 'Joylashuvlarni markazga olish',
                                  en: 'Center locations',
                                ),
                                onPressed: () => _fitCurrentLocations(locations),
                                child: const Icon(Icons.my_location_rounded),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  IconData get _mapTypeIcon => switch (_mapType) {
        MapType.normal => Icons.satellite_alt_rounded,
        MapType.satellite => Icons.terrain_rounded,
        MapType.terrain => Icons.layers_rounded,
        MapType.hybrid => Icons.map_rounded,
        _ => Icons.map_rounded,
      };

  void _toggleMapType() {
    setState(() {
      _mapType = switch (_mapType) {
        MapType.normal => MapType.satellite,
        MapType.satellite => MapType.terrain,
        MapType.terrain => MapType.hybrid,
        _ => MapType.normal,
      };
    });
  }

  String _formatUpdatedAt(DateTime updatedAt) {
    final minutes = DateTime.now().difference(updatedAt).inMinutes;
    return minutes <= 0
        ? tr(context, uz: 'hozir', en: 'now')
        : tr(context, uz: '$minutes daqiqa oldin', en: '$minutes minutes ago');
  }

  Widget _personStatus(
    BuildContext context, {
    required String name,
    required SharedLocation? location,
    required bool isOwn,
  }) {
    final theme = Theme.of(context);
    final isDesktop = context.isDesktop;
    final isTablet = context.isTablet;
    final stale = location?.point != null && location!.isStale;
    final isLive = location?.point != null && !stale;
    final label = location == null
        ? tr(context, uz: 'Ulashilmagan', en: 'Not sharing')
        : location.point == null
            ? tr(context, uz: 'Joylashuv olinmoqda', en: 'Getting location')
            : stale
                ? tr(context, uz: 'Eskirgan', en: 'Stale')
                : tr(context, uz: 'Jonli', en: 'Live');
    final color = isLive
        ? const Color(0xFF328B67)
        : theme.colorScheme.onSurface.withValues(alpha: 0.6);
    final horizontalPad = isDesktop ? 14.0 : (isTablet ? 12.0 : 10.0);
    final verticalPad = isDesktop ? 12.0 : 8.0;
    final iconSize = isDesktop ? 24.0 : 21.0;
    final gap = isDesktop ? 10.0 : 7.0;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPad,
        vertical: verticalPad,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(isDesktop ? 16 : 14),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isOwn ? Icons.person_pin_circle_rounded : Icons.favorite_rounded,
            color: color,
            size: iconSize,
          ),
          SizedBox(width: gap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (isDesktop
                          ? theme.textTheme.titleSmall
                          : theme.textTheme.labelLarge)
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: color),
                ),
              ],
            ),
          ),
          if (isLive)
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Color(0xFF328B67),
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }

  Widget _notPaired(BuildContext context) {
    final theme = Theme.of(context);
    final padding = context.responsivePadding;
    final isDesktop = context.isDesktop;
    final iconSize = isDesktop ? 72.0 : 54.0;
    final gap = isDesktop ? 16.0 : 12.0;
    final maxWidth = maxContentWidth(context);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth == double.infinity ? 560 : maxWidth * 0.6,
        ),
        child: Padding(
          padding: EdgeInsets.all(padding * 1.5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.location_on_outlined,
                size: iconSize,
                color: theme.colorScheme.primary,
              ),
              SizedBox(height: gap),
              Text(
                tr(
                  context,
                  uz: 'Xaritadan foydalanish uchun avval juftingiz bilan bog\'laning.',
                  en: 'Connect with your partner to use the map.',
                ),
                textAlign: TextAlign.center,
                style: (isDesktop
                        ? theme.textTheme.headlineSmall
                        : theme.textTheme.titleMedium)
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SharedLocation {
  const SharedLocation({
    required this.userId,
    required this.point,
    required this.updatedAt,
  });

  final String userId;
  final LatLng? point;
  final DateTime updatedAt;

  bool get isStale => isSharedLocationStale(updatedAt);

  static SharedLocation? tryParse(Map<String, dynamic> json) {
    final latitude = json['latitude'];
    final longitude = json['longitude'];
    if ((latitude == null) != (longitude == null)) return null;
    if (latitude != null && latitude is! num) return null;
    if (longitude != null && longitude is! num) return null;
    if (latitude != null && (latitude < -90 || latitude > 90)) return null;
    if (longitude != null && (longitude < -180 || longitude > 180)) return null;

    return SharedLocation(
      userId: json['user_id'] as String,
      point: latitude == null
          ? null
          : LatLng((latitude as num).toDouble(), (longitude as num).toDouble()),
      updatedAt: DateTime.parse(json['updated_at'] as String).toLocal(),
    );
  }
}

double mathMin(double a, double b) => a < b ? a : b;
double mathMax(double a, double b) => a > b ? a : b;
