import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' show LatLng;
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

  @override
  void initState() {
    super.initState();
    _controller = LocationController(
      feed: widget.feed ?? SupabaseLocationFeed(widget.client, widget.coupleId),
      sharing: widget.sharing ?? LocationSharingService(widget.client),
      userId: widget.userId,
    )..start();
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
      avatarUrl: isMe ? widget.userAvatarUrl : widget.partnerAvatarUrl,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_controller.isFirstLoad) {
            return const Center(child: CircularProgressIndicator());
          }
          return LayoutBuilder(
            builder: (context, box) => Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: LocationMap(
                          key: _map,
                          tiles: widget.tiles,
                          people: [
                            ?_onMap(_controller.mine, isMe: true),
                            ?_onMap(_controller.partner, isMe: false),
                          ],
                          coveredTop: () =>
                              (_card.currentContext?.size?.height ?? 0) + 12,
                        ),
                      ),
                      Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: _People(
                              key: _card,
                              controller: _controller,
                              screen: widget,
                              onShow: (point) => _map.currentState?.show(point),
                              onOpen: _openOutside,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // With very large letters the map still gets half the screen.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 592,
                    maxHeight: box.maxHeight / 2,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: _SharingPanel(
                      controller: _controller,
                      partnerName: widget.partnerName,
                      onShare: _share,
                      onStop: _stop,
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

class _People extends StatelessWidget {
  const _People({
    super.key,
    required this.controller,
    required this.screen,
    required this.onShow,
    required this.onOpen,
  });

  final LocationController controller;
  final LocationScreen screen;
  final ValueChanged<LatLng> onShow;

  /// Opens the phone's own map app, which knows the way there.
  final void Function(LatLng point, String name) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = controller.mine;
    final partner = controller.partner;
    final a = mine?.point;
    final b = partner?.point;
    final error = controller.error;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: theme.colorScheme.surface.withValues(alpha: 0.95),
          elevation: 3,
          shadowColor: Colors.black38,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Person(
                name: screen.partnerName,
                avatarUrl: screen.partnerAvatarUrl,
                state: _stateText(context, partner, controller.now),
                live: controller.isLive(partner),
                onShow: b == null ? null : () => onShow(b),
                onOpen: b == null ? null : () => onOpen(b, screen.partnerName),
              ),
              const Divider(height: 1, indent: 14, endIndent: 14),
              _Person(
                name: tr(context, uz: 'Siz', en: 'You'),
                avatarName: screen.userName,
                avatarUrl: screen.userAvatarUrl,
                state: _stateText(context, mine, controller.now),
                live: controller.isLive(mine),
                onShow: a == null ? null : () => onShow(a),
              ),
              if (a != null && b != null) ...[
                const Divider(height: 1, indent: 14, endIndent: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    tr(
                      context,
                      uz: 'Orangizda ${distanceLabel(metersBetween(a, b))}',
                      en: '${distanceLabel(metersBetween(a, b))} apart',
                    ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ],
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

class _Person extends StatelessWidget {
  const _Person({
    required this.name,
    this.avatarName,
    required this.avatarUrl,
    required this.state,
    required this.live,
    required this.onShow,
    this.onOpen,
  });

  final String name;

  /// Gives the picture its first letter where [name] is a word like "You".
  final String? avatarName;
  final String? avatarUrl;
  final String state;
  final bool live;

  /// Moves the map to this person.
  final VoidCallback? onShow;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onShow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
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
              IconButton(
                onPressed: onOpen,
                tooltip: tr(
                  context,
                  uz: 'Borish yo‘lini ko‘rish',
                  en: 'Show the way there',
                ),
                icon: const Icon(Icons.directions_outlined),
              ),
          ],
        ),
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
