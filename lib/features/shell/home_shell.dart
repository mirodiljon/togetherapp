import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_errors.dart';
import '../../core/app_lock.dart';
import '../../core/app_messenger.dart';
import '../../core/features.dart';
import '../../core/glass/glass_quality.dart';
import '../../core/glass/glass_tab_bar.dart';
import '../../core/locale_controller.dart';
import '../../core/localization.dart';
import '../../core/phone.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../auth/auth_screen.dart';
import '../arrival/arrival_place.dart';
import '../arrival/arrival_places.dart';
import '../arrival/arrival_places_screen.dart';
import '../arrival/arrival_watch.dart';
import '../call/call_controller.dart';
import '../call/call_screen.dart';
import '../call/call_signaling.dart';
import '../call/voice_peer.dart';
import '../location/location_controller.dart';
import '../location/location_screen.dart';
import '../location/location_sharing_service.dart';
import '../location/shared_location.dart';
import '../daily_question/daily_question_screen.dart';
import '../dates/dates_screen.dart';
import '../diary/diary_screen.dart';
import '../chat/together_v3_chat.dart';
import '../home/together_v3_home.dart';
import '../home_widget/home_widget.dart';
import '../memories/memories_api.dart';
import '../memories/together_v3_memories.dart';
import '../stories/stories_api.dart';
import '../stories/together_v3_stories.dart';
import '../notifications/app_notifications_controller.dart';
import '../notifications/closed_app_news.dart';
import '../notifications/closed_news_card.dart';
import '../notifications/notifications_screen.dart';
import '../pairing/ended_pair.dart';
import '../pairing/pair_disconnect.dart';
import '../pairing/pairing_api.dart';
import '../pairing/pairing_screen.dart';
import '../presence/presence_controller.dart';
import '../profile/together_v3_edit_profile.dart';
import '../profile/together_v3_profile.dart';
import '../lock/app_lock_settings.dart';
import '../settings/together_v3_settings.dart';
import '../thinking/heart_moment.dart';
import '../thinking/heart_watcher.dart';
import '../thinking/thinking_button.dart';
import '../wishes/wishes_screen.dart';
import 'couple_extras.dart';
import 'session_controller.dart';

enum HomeTab { home, chat, location, diary, memories }

/// Everything behind the sign-in: five tabs, and the pages opened from them.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.client,
    required this.themeController,
    required this.localeController,
    required this.features,
    required this.appLock,
    required this.arrivalPlaces,
  });

  final SupabaseClient client;
  final ThemeController themeController;
  final LocaleController localeController;
  final FeaturesController features;
  final AppLock appLock;
  final ArrivalPlaces arrivalPlaces;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  late final SessionController _session = SessionController(
    SupabaseSessionApi(widget.client),
  );
  late final PresenceController _presence = PresenceController(
    SupabasePresenceApi(widget.client),
    onPairEnded: () => unawaited(_session.refresh()),
  );
  late final AppNotificationsController _notifications =
      AppNotificationsController(SupabaseAppNotificationsApi(widget.client));
  late final CoupleExtras _extras = CoupleExtras(
    widget.client,
    widget.features,
  );

  late final HeartWatcher _hearts = HeartWatcher(
    _notifications,
    canShow: () => mounted && _isResumed && _session.isPaired,
    show: () => showHeartMoment(context, partnerName: _partnerName(context)),
  );
  late final ClosedAppNews _closedNews = ClosedAppNews(
    SupabaseClosedNewsApi(widget.client),
  );
  late final HomeWidgetUpdater _homeWidget = HomeWidgetUpdater(
    SupabaseHomeWidgetApi(widget.client),
  );
  final GlassController _glass = GlassController();

  /// The audio call, when the pair and the part are both there. Built afresh
  /// for each pair so an old couple's channel never lingers.
  CallController? _call;
  String? _callCoupleId;

  /// Watches my partner against my arrival places while the app is open.
  final ArrivalWatch _arrivalWatch = ArrivalWatch();
  Timer? _arrivalTimer;
  bool _isResumed = true;

  /// The notification the person tapped, until the pair is loaded.
  AppNotificationKind? _tapped;

  HomeTab _tab = HomeTab.home;

  /// A tab is built when it is first opened, not all five at start-up.
  final Set<HomeTab> _opened = {HomeTab.home};

  DiaryTab _diaryTab = DiaryTab.shared;
  int _diaryRequest = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_onSession);
    widget.features.addListener(_onFeatures);
    _extras.onDates = _updateClosedNews;
    _notifications.onNews = _extras.onNews;
    _notifications.addListener(_hearts.check);
    _onFeatures();
    unawaited(_glass.initialize());
    unawaited(_session.refresh());
    unawaited(widget.features.refresh(supabaseFeatures(widget.client)));
    final userId = _session.userId;
    if (userId != null) _notifications.start(userId);
    _presence.resume();
    _startArrivalWatch();
    _syncCall();
    unawaited(_takeTapped());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // What Android shows for the app follows the app's language.
    Localizations.localeOf(context);
    _updatePhone();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _arrivalTimer?.cancel();
    _session.removeListener(_onSession);
    widget.features.removeListener(_onFeatures);
    _extras.dispose();
    _presence.dispose();
    _notifications.dispose();
    _call?.removeListener(_onCallChanged);
    _call?.dispose();
    _session.dispose();
    _glass.dispose();
    super.dispose();
  }

  void _onSession() {
    _presence.setPair(
      coupleId: _session.coupleId,
      partnerId: _session.partnerId,
      myId: _session.userId,
    );
    _extras.update(coupleId: _session.coupleId, userId: _session.userId);
    _hearts.check();
    _updatePhone();
    _startArrivalWatch();
    _syncCall();
    _openTapped();
  }

  /// Builds, keeps or drops the call controller as the pair and the switch
  /// change. A new pair gets a fresh one so no old channel is left open.
  void _syncCall() {
    final coupleId = _session.coupleId;
    final userId = _session.userId;
    final wanted =
        coupleId != null &&
        userId != null &&
        widget.features.isActive(AppFeature.audioCall);
    if (!wanted) {
      if (_call != null) {
        _call!.removeListener(_onCallChanged);
        _call!.dispose();
        _call = null;
        _callCoupleId = null;
      }
      return;
    }
    if (_call != null && _callCoupleId == coupleId) {
      _call!.setPeerName(_session.partnerName);
      return;
    }
    _call?.removeListener(_onCallChanged);
    _call?.dispose();
    final controller = CallController(
      SupabaseCallSignaling(widget.client, coupleId: coupleId, userId: userId),
      WebRtcVoicePeer.new,
    )..setPeerName(_session.partnerName);
    controller.addListener(_onCallChanged);
    _call = controller;
    _callCoupleId = coupleId;
    unawaited(controller.start());
  }

  void _onCallChanged() {
    if (mounted) setState(() {});
  }

  /// What Android shows while the app itself is not on the screen.
  void _updatePhone() {
    _updateClosedNews();
    _updateHomeWidget();
  }

  void _updateHomeWidget() {
    if (!mounted || _session.isLoading || _session.error != null) return;
    final features = widget.features;
    final coupleId = _session.coupleId;
    if (coupleId == null || !features.isActive(AppFeature.homeWidget)) {
      unawaited(_homeWidget.update(null));
      return;
    }
    final since = _session.pairedSince;
    if (since == null) return;
    unawaited(
      _homeWidget.update(
        HomeWidgetPlan(
          coupleId: coupleId,
          since: since,
          showPhoto: features.isActive(AppFeature.homeWidgetPhoto),
          languageCode: Localizations.localeOf(context).languageCode,
        ),
      ),
    );
  }

  /// Tells Android what to look for while the app is closed.
  void _updateClosedNews() {
    // Until these are known, what Android already has stays as it is.
    if (!mounted || _session.isLoading || _session.error != null) return;
    final features = widget.features;
    final userId = _session.userId;
    final dates = _extras.dates;
    if (userId == null ||
        _session.coupleId == null ||
        !features.isActive(AppFeature.closedNotifications)) {
      unawaited(_closedNews.update(null));
      return;
    }
    if (dates != null && !dates.isLoaded) return;
    unawaited(
      _closedNews.update(
        ClosedNewsPlan(
          userId: userId,
          kinds: {
            AppNotificationKind.message,
            AppNotificationKind.diary,
            for (final MapEntry(key: feature, value: kind) in _kindOf.entries)
              if (features.isActive(feature)) kind,
          },
          languageCode: Localizations.localeOf(context).languageCode,
          dates: dates?.items.toList() ?? const [],
        ),
      ),
    );
  }

  Future<void> _takeTapped() async {
    final name = await Phone.takeOpened();
    if (name == null || !mounted) return;
    _tapped = AppNotificationKind.parse(name);
    _openTapped();
  }

  void _openTapped() {
    final kind = _tapped;
    if (kind == null || _session.isLoading || _session.coupleId == null) return;
    _tapped = null;
    _openKind(kind);
  }

  static const _kindOf = {
    AppFeature.dailyQuestion: AppNotificationKind.question,
    AppFeature.importantDates: AppNotificationKind.date,
    AppFeature.thinkingOfYou: AppNotificationKind.thinking,
    AppFeature.wishList: AppNotificationKind.wish,
  };

  void _onFeatures() {
    _glass.enabled = widget.features.isActive(AppFeature.glassBar);
    _extras.update(coupleId: _session.coupleId, userId: _session.userId);
    _notifications.setHiddenKinds({
      for (final MapEntry(key: feature, value: kind) in _kindOf.entries)
        if (!widget.features.isActive(feature)) kind,
    });
    _updatePhone();
    _startArrivalWatch();
    _syncCall();
  }

  /// Starts (or restarts) the arrival watch when the feature is on and the app
  /// is in front; otherwise stops it. It polls my partner's latest position,
  /// so it needs no second realtime channel and stops when the app sleeps.
  void _startArrivalWatch() {
    _arrivalTimer?.cancel();
    _arrivalTimer = null;
    if (!_isResumed || !widget.features.isActive(AppFeature.arrivalNotice)) {
      _arrivalWatch.reset();
      return;
    }
    unawaited(_pollArrival());
    _arrivalTimer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => unawaited(_pollArrival()),
    );
  }

  Future<void> _pollArrival() async {
    if (!mounted || !widget.features.isActive(AppFeature.arrivalNotice)) return;
    final coupleId = _session.coupleId;
    final me = _session.userId;
    if (coupleId == null || me == null || widget.arrivalPlaces.isEmpty) return;
    List<SharedLocation> rows;
    try {
      rows = await SupabaseLocationFeed(widget.client, coupleId).load();
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final now = DateTime.now();
    SharedLocation? partner;
    for (final row in rows) {
      if (row.userId == me || row.point == null || row.isExpired(now)) continue;
      if (partner == null || row.updatedAt.isAfter(partner.updatedAt)) {
        partner = row;
      }
    }
    final point = partner?.point;
    if (point == null) {
      _arrivalWatch.reset();
      return;
    }
    for (final place in _arrivalWatch.observe(
      point,
      widget.arrivalPlaces.places,
    )) {
      _announceArrival(place);
    }
  }

  void _announceArrival(ArrivalPlace place) {
    if (!mounted) return;
    final name = _partnerName(context);
    appMessenger.currentState
      ?..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            tr(
              context,
              uz: '$name yetib keldi: ${place.name}',
              en: '$name has arrived: ${place.name}',
            ),
          ),
        ),
      );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _isResumed = true;
        _hearts.check();
        _presence.resume();
        _startArrivalWatch();
        _notifications.setVisibleKind(_visibleKind);
        unawaited(_notifications.reload());
        unawaited(_session.refresh());
        unawaited(_extras.reload());
        _updatePhone();
        unawaited(_takeTapped());
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _isResumed = false;
        _presence.pause();
        _arrivalTimer?.cancel();
        _arrivalTimer = null;
        _arrivalWatch.reset();
        // What arrives while the app is closed has not been seen.
        _notifications.setVisibleKind(null);
        // The home screen is what the person sees next.
        _updateHomeWidget();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  AppNotificationKind? get _visibleKind => switch (_tab) {
    HomeTab.chat => AppNotificationKind.message,
    HomeTab.diary when _diaryTab == DiaryTab.shared =>
      AppNotificationKind.diary,
    _ => null,
  };

  void _select(HomeTab tab) {
    if (_tab == tab) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _tab = tab;
      _opened.add(tab);
    });
    _notifications.setVisibleKind(_visibleKind);
  }

  void _openDiary(DiaryTab tab) {
    setState(() {
      _diaryTab = tab;
      _diaryRequest++;
    });
    _select(HomeTab.diary);
    _notifications.setVisibleKind(_visibleKind);
  }

  Future<void> _push(Widget Function(BuildContext) builder) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: Listenable.merge([
            _session,
            widget.themeController,
            widget.localeController,
          ]),
          builder: (context, _) => builder(context),
        ),
      ),
    );
  }

  Future<void> _openPairing() async {
    final ended = _session.endedPair;
    if (ended != null) {
      final left = await askToLeaveEndedPair(
        context,
        ended,
        onLeave: _session.leaveEndedPair,
      );
      if (!left || !mounted) return;
    }
    final paired = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PairingScreen(api: SupabasePairingApi(widget.client)),
      ),
    );
    if (paired == true) {
      _goHome();
      await _session.refresh();
    }
  }

  void _goHome() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _select(HomeTab.home);
  }

  Future<void> _disconnect() async {
    final ended = await managePairDisconnect(
      context,
      widget.client,
      partnerName: _session.partnerName,
    );
    if (!ended) return;
    await _stopLocation();
    _goHome();
    await _session.refresh();
  }

  Future<void> _stopLocation() async {
    try {
      await LocationSharingService.stopSharing(widget.client);
    } catch (error) {
      debugPrint('Stop location: $error');
    }
  }

  Future<void> _signOut() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, uz: 'Chiqasizmi?', en: 'Sign out?')),
        content: Text(
          tr(
            context,
            uz:
                'Joylashuv ulashish ham to‘xtaydi. Yozishmalaringiz saqlanib '
                'qoladi.',
            en: 'Location sharing stops too. Your messages stay saved.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, uz: 'Yo‘q', en: 'No')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr(context, uz: 'Chiqish', en: 'Sign out')),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    // These need the session, so they come before the sign-out itself.
    await _stopLocation();
    await _closedNews.update(null);
    await _homeWidget.update(null);
    _presence.pause();
    try {
      await widget.client.auth.signOut();
    } catch (error) {
      // Without a network the phone still forgets the session.
      debugPrint('Sign out: $error');
    }
  }

  void _openNotifications() {
    _push(
      (_) => NotificationsScreen(
        controller: _notifications,
        partnerName: _session.partnerName,
        onOpen: _openKind,
      ),
    );
  }

  void _openKind(AppNotificationKind kind) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    switch (kind) {
      case AppNotificationKind.message:
        _select(HomeTab.chat);
      case AppNotificationKind.diary:
        _openDiary(DiaryTab.shared);
      case AppNotificationKind.question:
        _openDailyQuestion();
      case AppNotificationKind.date:
        _openDates();
      case AppNotificationKind.wish:
        _openWishes();
      case AppNotificationKind.thinking:
      case AppNotificationKind.other:
        _select(HomeTab.home);
    }
  }

  void _openDailyQuestion() {
    final daily = _extras.daily;
    if (daily == null) return;
    _notifications.markRead(AppNotificationKind.question);
    _push(
      (context) => DailyQuestionScreen(
        controller: daily,
        partnerName: _partnerName(context),
      ),
    );
  }

  void _openDates() {
    final dates = _extras.dates;
    if (dates == null) return;
    _notifications.markRead(AppNotificationKind.date);
    _push((_) => DatesScreen(controller: dates));
  }

  void _openWishes() {
    final wishes = _extras.wishes;
    if (wishes == null) return;
    _notifications.markRead(AppNotificationKind.wish);
    _push((_) => WishesScreen(controller: wishes));
  }

  String _partnerName(BuildContext context) =>
      _session.partnerName ?? tr(context, uz: 'Juftingiz', en: 'Your partner');

  void _openProfile() {
    _push(
      (_) => ProfileV3Screen(
        profile: _session.profile,
        email: _session.email,
        avatarUrl: _session.avatarUrl,
        partnerProfile: _session.partnerProfile,
        partnerAvatarUrl: _session.partnerAvatarUrl,
        pairedSince: _session.pairedSince,
        togetherDays: _session.togetherDays,
        onRefresh: _session.refresh,
        onEditProfile: _openEditProfile,
        onSettings: _openSettings,
        onPair: _openPairing,
        pairEnded: _session.endedPair != null,
        onDisconnect: _disconnect,
        onSignOut: _signOut,
      ),
    );
  }

  void _openEditProfile() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditProfileV3Screen(
          initialProfile: _session.profile ?? const {},
          currentAvatarUrl: _session.avatarUrl,
          onSave: _session.saveProfile,
        ),
      ),
    );
  }

  void _openSettings() {
    _push(
      (_) => SettingsV3Screen(
        themeController: widget.themeController,
        localeController: widget.localeController,
        features: widget.features,
        isPaired: _session.isPaired,
        pairEnded: _session.endedPair != null,
        onLocation: () {
          _goHome();
          _select(HomeTab.location);
        },
        onPairing: _openPairing,
        onDisconnect: _disconnect,
        onPassword: _openPassword,
        onAppLock: () =>
            _push((_) => AppLockSettingsScreen(lock: widget.appLock)),
        onSignOut: _signOut,
      ),
    );
  }

  void _openPassword() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (page) => NewPasswordScreen(
          api: SupabaseAuthApi(widget.client),
          onDone: () => Navigator.of(page).pop(),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, HomeTab tab) {
    final partnerName = _partnerName(context);
    final coupleId = _session.coupleId;
    final userId = _session.userId ?? '';

    if (tab != HomeTab.home && tab != HomeTab.diary && coupleId == null) {
      return _NeedsPair(
        onPair: _openPairing,
        pairEnded: _session.endedPair != null,
      );
    }
    return switch (tab) {
      HomeTab.home => TogetherV3Home(
        userName: _session.userName ?? tr(context, uz: 'Siz', en: 'You'),
        userEmoji: _session.profile?['emoji_status']?.toString() ?? '',
        avatarUrl: _session.avatarUrl,
        partnerName: partnerName,
        partnerEmoji:
            _session.partnerProfile?['emoji_status']?.toString() ?? '',
        partnerAvatarUrl: _session.partnerAvatarUrl,
        isPaired: _session.isPaired,
        pairEnded: _session.endedPair != null,
        partnerOnline: _presence.partnerOnline,
        togetherDays: _session.togetherDays,
        pairedSince: _session.pairedSince,
        unreadNotifications: _notifications.unreadCount,
        unreadMessages: _notifications.unreadOf(AppNotificationKind.message),
        unreadDiary: _notifications.unreadOf(AppNotificationKind.diary),
        onRefresh: () async {
          await Future.wait([
            _session.refresh(),
            _notifications.reload(),
            _extras.reload(),
          ]);
        },
        onNotifications: _openNotifications,
        onPairing: _openPairing,
        onProfile: _openProfile,
        onSettings: _openSettings,
        onChat: () => _select(HomeTab.chat),
        onMemories: () => _select(HomeTab.memories),
        onDiary: () => _openDiary(DiaryTab.shared),
        onNotes: () => _openDiary(DiaryTab.private),
        onLocation: () => _select(HomeTab.location),
        stories: (coupleId != null &&
                widget.features.isActive(AppFeature.stories))
            ? StoriesStrip(
                key: ValueKey('stories-$coupleId'),
                api: SupabaseStoriesApi(
                  widget.client,
                  coupleId: coupleId,
                  userId: userId,
                ),
                currentUserId: userId,
                userName:
                    _session.userName ?? tr(context, uz: 'Siz', en: 'You'),
                partnerName: partnerName,
                onReply: () => _select(HomeTab.chat),
              )
            : null,
        cards: [
          if (_session.isPaired && ClosedNewsCard.isNeeded(widget.features))
            ClosedNewsCard(features: widget.features),
          if (_extras.canSendThinking)
            ThinkingButton(
              partnerName: partnerName,
              onSend: _extras.sendThinking,
            ),
          if (_extras.daily case final daily?)
            DailyQuestionCard(
              controller: daily,
              partnerName: partnerName,
              onOpen: _openDailyQuestion,
            ),
          if (_extras.dates case final dates?)
            DatesCard(controller: dates, onOpen: _openDates),
          if (_extras.wishes case final wishes?)
            WishesCard(controller: wishes, onOpen: _openWishes),
        ],
      ),
      // The keys start a tab over when the pair changes, so it can't keep
      // showing or listening to an old one.
      HomeTab.chat => TogetherV3Chat(
        key: ValueKey('chat-$coupleId'),
        isActive: _tab == HomeTab.chat,
        onBack: _goHome,
        coupleId: coupleId!,
        partnerId: _session.partnerId ?? '',
        partnerName: partnerName,
        partnerAvatarUrl: _session.partnerAvatarUrl ?? '',
        partnerOnline: _presence.partnerOnline,
        partnerOpenAt: _presence.partnerOpenAt,
        currentUserId: userId,
        voiceEnabled: widget.features.isActive(AppFeature.voiceMessages),
        onCall: _call != null ? () => unawaited(_call!.placeCall(partnerName)) : null,
      ),
      HomeTab.location => LocationScreen(
        key: ValueKey('location-$coupleId'),
        client: widget.client,
        coupleId: coupleId!,
        userId: userId,
        userName: _session.userName ?? tr(context, uz: 'Siz', en: 'You'),
        partnerName: partnerName,
        userAvatarUrl: _session.avatarUrl,
        partnerAvatarUrl: _session.partnerAvatarUrl,
        canShareUntilStopped: widget.features.serverHas(untilStoppedOnServer),
        onArrivalPlaces: widget.features.isActive(AppFeature.arrivalNotice)
            ? () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ArrivalPlacesScreen(places: widget.arrivalPlaces),
                ),
              )
            : null,
      ),
      HomeTab.diary => NotesScreen(
        key: ValueKey('diary-$coupleId'),
        client: widget.client,
        coupleId: coupleId,
        userId: userId,
        partnerName: partnerName,
        tab: _diaryTab,
        tabRequest: _diaryRequest,
        onTabChanged: (tab) {
          _diaryTab = tab;
          _notifications.setVisibleKind(_visibleKind);
        },
        onPair: _openPairing,
        pairEnded: _session.endedPair != null,
      ),
      HomeTab.memories => TogetherV3Memories(
        key: ValueKey('memories-$coupleId'),
        onBack: _goHome,
        api: SupabaseMemoriesApi(
          widget.client,
          coupleId: coupleId!,
          userId: userId,
        ),
        currentUserId: userId,
        partnerName: partnerName,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    _glass.watching = ModalRoute.isCurrentOf(context) ?? true;
    return ListenableBuilder(
      listenable: Listenable.merge([
        _session,
        _presence,
        _notifications,
        widget.features,
        _glass,
      ]),
      builder: (context, _) {
        if (_session.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (_session.error case final error?) {
          return Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: EmptyStateWidget(
                  icon: const Icon(Icons.cloud_off_rounded, size: 44),
                  title: tr(context, uz: 'Ulanib bo‘lmadi', en: 'No luck yet'),
                  subtitle: friendlyError(context, error),
                  actionLabel: tr(context, uz: 'Qayta urinish', en: 'Retry'),
                  onAction: _session.refresh,
                ),
              ),
            ),
          );
        }

        final call = _call;
        final onCall =
            call != null && call.phase != CallPhase.idle
            ? Positioned.fill(
                child: CallScreen(
                  controller: call,
                  partnerAvatarUrl: _session.partnerAvatarUrl ?? '',
                ),
              )
            : null;
        return Stack(
          children: [
            PopScope(
              canPop: _tab == HomeTab.home,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) _select(HomeTab.home);
              },
              child: Scaffold(
            // The pages go on under the bar, or it would have nothing to show.
            // Each of them leaves room for it at its end.
            extendBody: true,
            body: UnderGlassTabBar(
              child: SafeArea(
                bottom: false,
                child: IndexedStack(
                  index: _tab.index,
                  children: [
                    for (final tab in HomeTab.values)
                      if (_opened.contains(tab))
                        TickerMode(
                          enabled: tab == _tab,
                          child: _page(context, tab),
                        )
                      else
                        const SizedBox.shrink(),
                  ],
                ),
              ),
            ),
            bottomNavigationBar: _navigation(context),
          ),
            ),
            ?onCall,
          ],
        );
      },
    );
  }

  Widget _navigation(BuildContext context) {
    return GlassTabBar(
      quality: _glass.quality,
      program: _glass.program,
      selected: _tab.index,
      onSelected: (index) => _select(HomeTab.values[index]),
      tabs: [
        GlassTab(
          icon: Icons.home_outlined,
          selectedIcon: Icons.home_rounded,
          label: tr(context, uz: 'Asosiy', en: 'Home'),
        ),
        GlassTab(
          icon: Icons.chat_bubble_outline_rounded,
          selectedIcon: Icons.chat_bubble_rounded,
          label: tr(context, uz: 'Suhbat', en: 'Chat'),
          count: _notifications.unreadOf(AppNotificationKind.message),
        ),
        GlassTab(
          icon: Icons.location_on_outlined,
          selectedIcon: Icons.location_on_rounded,
          label: tr(context, uz: 'Xarita', en: 'Map'),
        ),
        GlassTab(
          icon: Icons.menu_book_outlined,
          selectedIcon: Icons.menu_book_rounded,
          label: tr(context, uz: 'Kundalik', en: 'Diary'),
          count: _notifications.unreadOf(AppNotificationKind.diary),
        ),
        GlassTab(
          icon: Icons.photo_library_outlined,
          selectedIcon: Icons.photo_library_rounded,
          label: tr(context, uz: 'Xotiralar', en: 'Memories'),
        ),
      ],
    );
  }
}

class _NeedsPair extends StatelessWidget {
  const _NeedsPair({required this.onPair, required this.pairEnded});

  final VoidCallback onPair;
  final bool pairEnded;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          const EdgeInsets.all(24) +
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: pairEnded
          ? UnpairedEmptyState(onPair: onPair, pairEnded: true)
          : EmptyStateWidget(
              icon: const Icon(Icons.favorite_border_rounded, size: 44),
              title: tr(context, uz: 'Avval ulaning', en: 'Connect first'),
              subtitle: tr(
                context,
                uz: 'Bu bo‘lim juftingiz bilan ulanganingizdan keyin ochiladi.',
                en: 'This part opens once you are connected with your partner.',
              ),
              actionLabel: tr(context, uz: 'Juftni ulash', en: 'Connect'),
              onAction: onPair,
            ),
    );
  }
}
