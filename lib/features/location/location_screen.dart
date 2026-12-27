import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/widgets/person_avatar.dart';
import 'location_controller.dart';
import 'location_map.dart';
import 'location_problem.dart';
import 'location_sharing_service.dart';
import 'map_tiles.dart';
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
    this.tiles = const MapTiles(),
    this.canShareUntilStopped = false,
    this.onArrivalPlaces,
  });

  final SupabaseClient client;
  final String coupleId;
  final String userId;
  final String userName;
  final String partnerName;
  final String? userAvatarUrl;
  final String? partnerAvatarUrl;

  /// Whether the server can keep a sharing going with no time limit.
  final bool canShareUntilStopped;

  /// Opens the list of places where an arrival is announced. Null hides the
  /// button, for a phone where the feature is off or a browser.
  final VoidCallback? onArrivalPlaces;

  /// Replaced in tests.
  final LocationFeed? feed;
  final LocationSharing? sharing;
  final Widget tiles;

  @override
  State<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends State<LocationScreen> {
  late final LocationController _controller;
  late final AppLifecycleListener _lifecycle;

  final _map = GlobalKey<LocationMapState>();
  final _card = GlobalKey();

  /// The app keeps this page when another tab is opened.
  bool _isShown = true;

  /// Sharing with no time limit, if the server allows it. Remembered between
  /// visits. Defaults to on, which is what the person asked for.
  bool _untilStopped = true;
  static const _untilStoppedKey = 'location_share_until_stopped';

  @override
  void initState() {
    super.initState();
    _controller = LocationController(
      feed: widget.feed ?? SupabaseLocationFeed(widget.client, widget.coupleId),
      sharing: widget.sharing ?? LocationSharingService(widget.client),
      userId: widget.userId,
    )..start();
    _loadMode();
    _lifecycle = AppLifecycleListener(
      onShow: () {
        if (_isShown) _controller.resume();
      },
      onHide: _controller.pause,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Behind another tab nobody needs the connection, so it is closed.
    final isShown = TickerMode.valuesOf(context).enabled;
    if (isShown == _isShown) return;
    _isShown = isShown;
    isShown ? _controller.resume() : _controller.pause();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadMode() async {
    if (!widget.canShareUntilStopped) return;
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(_untilStoppedKey);
    if (saved != null && mounted) setState(() => _untilStopped = saved);
  }

  Future<void> _setMode(bool untilStopped) async {
    setState(() => _untilStopped = untilStopped);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_untilStoppedKey, untilStopped);
  }

  // The panel itself says until when. A message on top of it would cover the
  // button that ends the sharing.
  Future<void> _share() async {
    final untilStopped = widget.canShareUntilStopped && _untilStopped;
    final shared = await _controller.share(
      languageCode: Localizations.localeOf(context).languageCode,
      untilStopped: untilStopped,
    );
    // A no-end sharing only keeps running in the background with these, so
    // offer them once the sharing itself has started.
    if (shared && untilStopped && !kIsWeb && mounted) await _offerBackground();
  }

  Future<void> _offerBackground() async {
    final missing = await _controller.missingForBackground();
    if (missing.isEmpty || !mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => _BackgroundNeedsSheet(
        controller: _controller,
        missing: missing,
        partnerName: widget.partnerName,
      ),
    );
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

  Future<void> _findMe() async {
    if (_controller.myPoint == null) {
      if (!await _controller.findMe()) return;
      // The map learns of the new pin with the next frame.
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted) _map.currentState?.follow(widget.userId);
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

  PersonOnMap? _onMap(SharedLocation? location, {required bool isMe}) {
    final point = location?.point;
    if (location == null || point == null) return null;
    final name = isMe ? tr(context, uz: 'Siz', en: 'You') : widget.partnerName;
    return PersonOnMap(
      id: location.userId,
      point: point,
      isMe: isMe,
      isLive: _controller.isLive(location),
      name: isMe ? widget.userName : widget.partnerName,
      label: '$name. ${_stateText(context, location, _controller.now)}',
      updatedAt: location.updatedAt,
      avatarUrl: isMe ? widget.userAvatarUrl : widget.partnerAvatarUrl,
    );
  }

  PersonOnMap? _meOnMap() {
    final shared = _onMap(_controller.mine, isMe: true);
    final point = _controller.myPoint;
    if (shared != null || point == null) return shared;
    return PersonOnMap(
      id: widget.userId,
      point: point,
      isMe: true,
      isLive: false,
      isPrivate: true,
      name: widget.userName,
      label: tr(
        context,
        uz: 'Siz. Faqat sizga ko‘rinadi',
        en: 'You. Only you can see this',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final below = MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      // The map goes on to the very edge of the screen.
      bottom: false,
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_controller.isFirstLoad) {
            return const Center(child: CircularProgressIndicator());
          }
          return LayoutBuilder(
            builder: (context, box) => Stack(
              children: [
                Positioned.fill(
                  child: LocationMap(
                    key: _map,
                    tiles: widget.tiles,
                    people: [
                      ?_meOnMap(),
                      ?_onMap(_controller.partner, isMe: false),
                    ],
                    coveredTop: () =>
                        (_card.currentContext?.size?.height ?? 0) + 12,
                    onFindMe: _findMe,
                    isFindingMe: _controller.isFindingMe,
                    panel: Padding(
                      padding: EdgeInsets.fromLTRB(12, 0, 12, below + 2),
                      // With very large letters the map still gets half the
                      // screen.
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 560,
                          maxHeight: (box.maxHeight - below) / 2,
                        ),
                        child: _OverMap(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _SharingPanel(
                                  controller: _controller,
                                  partnerName: widget.partnerName,
                                  onShare: _share,
                                  onStop: _stop,
                                  canShareUntilStopped:
                                      widget.canShareUntilStopped,
                                  untilStopped: _untilStopped,
                                  onMode: _setMode,
                                ),
                                if (widget.onArrivalPlaces != null)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      onPressed: widget.onArrivalPlaces,
                                      icon: const Icon(
                                        Icons.pin_drop_outlined,
                                        size: 18,
                                      ),
                                      label: Text(
                                        tr(
                                          context,
                                          uz: 'Yetib kelish joylari',
                                          en: 'Arrival places',
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: _PartnerCard(
                        key: _card,
                        controller: _controller,
                        screen: widget,
                        onFollow: (id) => _map.currentState?.follow(id),
                        onOpen: _openOutside,
                      ),
                    ),
                  ),
                ),
              ],
            ),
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

/// The partner's battery, so a phone going quiet reads as a flat battery and
/// not as something wrong.
class _BatteryPill extends StatelessWidget {
  const _BatteryPill({required this.level, required this.charging});

  final int level;
  final bool charging;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final low = level <= 15 && !charging;
    final color = low
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    final icon = charging
        ? Icons.battery_charging_full_rounded
        : switch (level) {
            >= 85 => Icons.battery_full_rounded,
            >= 55 => Icons.battery_5_bar_rounded,
            >= 30 => Icons.battery_3_bar_rounded,
            >= 15 => Icons.battery_2_bar_rounded,
            _ => Icons.battery_alert_rounded,
          };
    return Semantics(
      label: tr(
        context,
        uz: 'Batareya $level foiz${charging ? ', quvvatlanmoqda' : ''}',
        en: 'Battery $level percent${charging ? ', charging' : ''}',
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 2),
          Text(
            '$level%',
            style: theme.textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: low ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

/// A card that floats over the map.
class _OverMap extends StatelessWidget {
  const _OverMap({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface.withValues(alpha: 0.95),
      elevation: 3,
      shadowColor: Colors.black38,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// The partner in one line, so that the map keeps the screen: who, how fresh,
/// how far. A tap follows them.
class _PartnerCard extends StatelessWidget {
  const _PartnerCard({
    super.key,
    required this.controller,
    required this.screen,
    required this.onFollow,
    required this.onOpen,
  });

  final LocationController controller;
  final LocationScreen screen;
  final ValueChanged<String> onFollow;

  /// Opens the phone's own map app, which knows the way there.
  final void Function(LatLng point, String name) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final partner = controller.partner;
    final point = partner?.point;
    final me = controller.myPoint;
    final error = controller.error;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _OverMap(
          child: InkWell(
            onTap: partner == null || point == null
                ? null
                : () => onFollow(partner.userId),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 4, 9),
              child: Row(
                children: [
                  PersonAvatar(
                    url: screen.partnerAvatarUrl,
                    name: screen.partnerName,
                    radius: 21,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          screen.partnerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        _State(
                          text: _stateText(context, partner, controller.now),
                          live: controller.isLive(partner),
                        ),
                      ],
                    ),
                  ),
                  if (partner?.batteryLevel != null)
                    _BatteryPill(
                      level: partner!.batteryLevel!,
                      charging: partner.isCharging,
                    ),
                  if (me != null && point != null)
                    _Distance(
                      metersBetween(me, point),
                      isNow:
                          controller.isLive(partner) &&
                          (controller.mine == null ||
                              controller.isLive(controller.mine)),
                    ),
                  if (point != null)
                    IconButton(
                      onPressed: () => onOpen(point, screen.partnerName),
                      tooltip: tr(
                        context,
                        uz: 'Borish yo‘lini ko‘rish',
                        en: 'Show the way there',
                      ),
                      icon: const Icon(Icons.directions_outlined),
                    )
                  else
                    const SizedBox(width: 8),
                ],
              ),
            ),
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
      ],
    );
  }
}

class _Distance extends StatelessWidget {
  const _Distance(this.meters, {required this.isNow});

  final double meters;

  /// False while one of the two places is an old one.
  final bool isNow;

  @override
  Widget build(BuildContext context) {
    // Closer than this a phone can't tell where exactly it is.
    final isTogether = meters < 50;
    if (isTogether && !isNow) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final label = isTogether
        ? tr(context, uz: 'Yonma-yon', en: 'Side by side')
        : distanceLabel(meters);
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Text(
        label,
        semanticsLabel: isTogether
            ? null
            : tr(context, uz: 'Orangizda $label', en: '$label apart'),
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: isNow ? colors.primary : colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _State extends StatelessWidget {
  const _State({required this.text, required this.live});

  final String text;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        if (live) ...[
          const Icon(Icons.circle, size: 9, color: TogetherColors.success),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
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
    required this.canShareUntilStopped,
    required this.untilStopped,
    required this.onMode,
  });

  final LocationController controller;
  final String partnerName;
  final VoidCallback onShare;
  final VoidCallback onStop;
  final bool canShareUntilStopped;
  final bool untilStopped;
  final ValueChanged<bool> onMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = controller.isBusy;
    final sharing = controller.isSharing;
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
        if (sharing) ...[
          _MyState(controller: controller),
          const SizedBox(height: 12),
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
          ),
        ] else ...[
          if (canShareUntilStopped) ...[
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: true,
                  icon: const Icon(Icons.all_inclusive_rounded, size: 18),
                  label: Text(tr(context, uz: 'Cheksiz', en: 'No limit')),
                ),
                ButtonSegment(
                  value: false,
                  icon: const Icon(Icons.schedule_rounded, size: 18),
                  label: Text(tr(context, uz: '1 soat', en: '1 hour')),
                ),
              ],
              selected: {untilStopped},
              showSelectedIcon: false,
              onSelectionChanged: busy
                  ? null
                  : (choice) => onMode(choice.first),
            ),
            const SizedBox(height: 10),
          ],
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
            _beforeText(context),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  String _beforeText(BuildContext context) {
    if (controller.myPoint != null) {
      return tr(
        context,
        uz: 'Xaritadagi joyingizni hozir faqat o‘zingiz ko‘ryapsiz.',
        en: 'Only you can see your place on the map right now.',
      );
    }
    final forever = canShareUntilStopped && untilStopped;
    if (forever) {
      return kIsWeb
          ? tr(
              context,
              uz: '$partnerName sizni siz to‘xtatguncha ko‘radi. Bu sahifa ochiq tursin.',
              en: '$partnerName sees you until you stop. Keep this page open.',
            )
          : tr(
              context,
              uz: '$partnerName sizni siz to‘xtatguncha ko‘radi. Ilova yopiq bo‘lsa ham ishlaydi.',
              en: '$partnerName sees you until you stop, even with the app closed.',
            );
    }
    return kIsWeb
        ? tr(
            context,
            uz: '$partnerName sizni 1 soat ko‘radi. Bu sahifa ochiq tursin.',
            en: '$partnerName will see you for 1 hour. Keep this page open.',
          )
        : tr(
            context,
            uz: '$partnerName sizni 1 soat ko‘radi. Istalgan payt to‘xtata olasiz.',
            en: '$partnerName will see you for 1 hour. You can stop at any time.',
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

/// That I am visible, how fresh my place is, and how much time is left.
class _MyState extends StatelessWidget {
  const _MyState({required this.controller});

  final LocationController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = controller.mine;
    final until = mine?.expiresAt;
    final left = until?.difference(controller.now);
    final minutes = left == null ? 0 : (left.inSeconds / 60).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // With large letters the time left goes on a line of its own.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                until == null
                    ? tr(
                        context,
                        uz: 'Joylashuvingiz ulashilmoqda',
                        en: 'You are sharing your location',
                      )
                    : tr(
                        context,
                        uz: 'Siz soat ${DateFormat.Hm().format(until)} gacha ko‘rinasiz',
                        en: 'You are visible until ${DateFormat.Hm().format(until)}',
                      ),
                style: theme.textTheme.titleSmall,
              ),
            ),
            if (minutes > 0)
              Text(
                tr(
                  context,
                  uz: '$minutes daqiqa qoldi',
                  en: '$minutes min left',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        _State(
          text: _stateText(context, mine, controller.now),
          live: controller.isLive(mine),
        ),
        if (minutes > 0) ...[
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: (minutes / 60).clamp(0, 1),
              minHeight: 5,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ],
      ],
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

/// Asks, one at a time, for the permissions a no-end sharing needs to keep
/// running after the app is closed. Nothing here shares anything on its own;
/// the sharing is already on, and each button only removes a limit the system
/// would otherwise put on it.
class _BackgroundNeedsSheet extends StatefulWidget {
  const _BackgroundNeedsSheet({
    required this.controller,
    required this.missing,
    required this.partnerName,
  });

  final LocationController controller;
  final Set<BackgroundNeed> missing;
  final String partnerName;

  @override
  State<_BackgroundNeedsSheet> createState() => _BackgroundNeedsSheetState();
}

class _BackgroundNeedsSheetState extends State<_BackgroundNeedsSheet> {
  late Set<BackgroundNeed> _missing = widget.missing;
  bool _busy = false;

  Future<void> _allow(BackgroundNeed need) async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.controller.allow(need);
    final left = await widget.controller.missingForBackground();
    if (!mounted) return;
    setState(() {
      _missing = left;
      _busy = false;
    });
    if (left.isEmpty) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(
                context,
                uz: 'Ilova yopiq bo‘lsa ham ishlashi uchun',
                en: 'To keep it running with the app closed',
              ),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                context,
                uz:
                    'Bular bo‘lmasa, tizim ilovani to‘xtatib qo‘yishi mumkin, '
                    'va ${widget.partnerName} sizni ko‘rmay qoladi.',
                en:
                    'Without these, the system may stop the app, and '
                    '${widget.partnerName} would stop seeing you.',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            if (_missing.contains(BackgroundNeed.alwaysLocation))
              _NeedTile(
                icon: Icons.location_on_rounded,
                title: tr(
                  context,
                  uz: 'Joylashuvga doim ruxsat',
                  en: 'Always allow location',
                ),
                body: tr(
                  context,
                  uz: 'Ilova yopiq paytda ham joyingizni yuboradi.',
                  en: 'Sends your place even while the app is closed.',
                ),
                busy: _busy,
                onAllow: () => _allow(BackgroundNeed.alwaysLocation),
              ),
            if (_missing.contains(BackgroundNeed.battery))
              _NeedTile(
                icon: Icons.battery_charging_full_rounded,
                title: tr(
                  context,
                  uz: 'Batareyani cheklamaslik',
                  en: 'No battery limits',
                ),
                body: tr(
                  context,
                  uz: 'Tizim ilovani uyquga yubormay turadi.',
                  en: 'Stops the system from putting the app to sleep.',
                ),
                busy: _busy,
                onAllow: () => _allow(BackgroundNeed.battery),
              ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
              child: Text(tr(context, uz: 'Keyinroq', en: 'Later')),
            ),
          ],
        ),
      ),
    );
  }
}

class _NeedTile extends StatelessWidget {
  const _NeedTile({
    required this.icon,
    required this.title,
    required this.body,
    required this.busy,
    required this.onAllow,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool busy;
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: busy ? null : onAllow,
            child: Text(tr(context, uz: 'Ruxsat', en: 'Allow')),
          ),
        ],
      ),
    );
  }
}
