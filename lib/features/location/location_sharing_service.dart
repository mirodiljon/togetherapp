import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/phone.dart';
import 'battery_reader.dart';
import 'location_problem.dart';
import 'sharing_loop.dart';
import 'sharing_pass.dart';

/// How long a sharing with an end lasts. The server counts the same hour.
const sharingLifetime = Duration(hours: 1);

/// What a server with keys for each sharing calls it.
const untilStoppedOnServer = 'location_until_stopped';

/// What the person can still allow so that sharing goes on by itself while the
/// app is closed. Without them it works too, until Android ends it.
enum BackgroundNeed {
  /// Location "all the time": Android may start the sharing again after the
  /// phone was restarted.
  alwaysLocation,

  /// No battery limits: Android doesn't put the app to sleep.
  battery,
}

/// What the location screen needs. Tests replace it.
abstract interface class LocationSharing {
  Future<bool> isRunning();

  /// Starts sharing for an hour, or until the person stops it. Throws a
  /// [LocationException] when something is in the way.
  Future<void> start({required String languageCode, bool untilStopped = false});

  /// Where this phone is, for its own screen. Nothing is sent anywhere.
  Future<LatLng> whereAmI();

  /// Another full hour from now.
  Future<void> extend();
  Future<void> stop();

  /// Problems of the running service, or null for a sign of life.
  Stream<LocationProblem?> get events;
  Future<void> openSettingsFor(LocationProblem problem);

  Future<Set<BackgroundNeed>> missingForBackground();

  /// Android asks the person. Their answer shows in [missingForBackground].
  Future<void> allow(BackgroundNeed need);

  /// Brings a sharing without an end back after the app was closed. Asks
  /// nothing and does nothing when there is none.
  Future<void> resumeIfNeeded();
  void dispose();
}

class LocationSharingService implements LocationSharing {
  LocationSharingService(this._client) {
    if (!kIsWeb) FlutterForegroundTask.addTaskDataCallback(_onTaskData);
  }

  static const _serviceId = 4817;
  static const _stopButtonId = 'stop_location_sharing';
  static const _passKey = 'pass';
  static Timer? _webTimer;

  /// Whether Android has been told that it may start the service by itself.
  static bool _restarts = false;

  final SupabaseClient _client;
  final _events = StreamController<LocationProblem?>.broadcast();

  static void initialize({String languageCode = 'uz', bool restarts = false}) {
    if (kIsWeb) return;
    final english = languageCode == 'en';
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'together_location_sharing',
        channelName: english ? 'Location sharing' : 'Joylashuv ulashish',
        channelDescription: english
            ? 'Shown while your location is shared with your partner.'
            : 'Joylashuvingiz juftingiz bilan ulashilayotganda ko‘rsatiladi.',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: _taskOptions(restarts: restarts),
    );
  }

  /// After a restart of the phone or an update of the app Android brings back
  /// only a sharing without an end, and always with its notification.
  static ForegroundTaskOptions _taskOptions({required bool restarts}) =>
      ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(
          const Duration(seconds: 20).inMilliseconds,
        ),
        autoRunOnBoot: restarts,
        autoRunOnMyPackageReplaced: restarts,
        allowAutoRestart: restarts,
      );

  @override
  Stream<LocationProblem?> get events => _events.stream;

  void _onTaskData(Object data) {
    if (data is! Map || _events.isClosed) return;
    _events.add(LocationProblem.byName(data['problem']));
  }

  @override
  Future<bool> isRunning() async =>
      kIsWeb ? _webTimer != null : FlutterForegroundTask.isRunningService;

  @override
  Future<void> start({
    required String languageCode,
    bool untilStopped = false,
  }) async {
    await _checkPermissions();
    final fix = await _firstFix();
    final pass = await _openPass(
      languageCode: languageCode,
      untilStopped: untilStopped,
    );
    try {
      await pass.send(_client, fix);
      if (kIsWeb) {
        _startWebTimer(pass);
      } else {
        await _runService(pass);
      }
    } catch (_) {
      // Nobody may stay visible without the notification.
      await _client.rpc<void>('stop_my_location_sharing');
      if (!kIsWeb) await SharingPass.forget();
      rethrow;
    }
  }

  /// Turns the sharing on at the server.
  Future<SharingPass> _openPass({
    required String languageCode,
    required bool untilStopped,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const LocationException(LocationProblem.signedOut);
    }
    final until = DateTime.now().add(sharingLifetime);
    try {
      final key = await _client.rpc<String>(
        'start_location_sharing',
        params: {'p_until_stopped': untilStopped},
      );
      return SharingPass.key(
        key,
        userId: userId,
        languageCode: languageCode,
        until: untilStopped ? null : until,
      );
    } on PostgrestException catch (error) {
      // An older server knows only the hour.
      if (error.code != 'PGRST202' || untilStopped) rethrow;
    }
    final token = await _freshToken();
    await _client.rpc<void>('start_my_location_sharing');
    return SharingPass.signIn(
      token,
      userId: userId,
      languageCode: languageCode,
      until: until,
    );
  }

  static Future<void> _runService(SharingPass pass) async {
    await pass.save();
    // Without that permission Android 14 refuses a start in the background.
    _restarts =
        pass.until == null &&
        await Geolocator.checkPermission() == LocationPermission.always;
    // The language may have changed since the app was opened.
    initialize(languageCode: pass.languageCode, restarts: _restarts);
    final english = pass.languageCode == 'en';
    final result = await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: const [ForegroundServiceTypes.location],
      notificationTitle: english
          ? 'Your location is being shared'
          : 'Joylashuvingiz ulashilmoqda',
      notificationText: pass.until == null
          ? english
                ? 'Your partner can see where you are until you stop.'
                : 'To‘xtatguningizcha juftingiz qayerdaligingizni ko‘radi.'
          : english
          ? 'Your partner can see where you are.'
          : 'Juftingiz qayerdaligingizni ko‘ryapti.',
      notificationButtons: [
        NotificationButton(
          id: _stopButtonId,
          text: english ? 'Stop' : 'To‘xtatish',
        ),
      ],
      callback: startLocationSharingTask,
    );
    if (result case ServiceRequestFailure(:final error)) {
      if (kDebugMode) debugPrint('Foreground service: $error');
      throw const LocationException(LocationProblem.serviceFailed);
    }
  }

  /// Called when the app opens.
  ///
  /// Android ends a service when it needs the memory, and after a restart of
  /// the phone it may not start this one by itself. The person has not stopped
  /// sharing, so it goes on, with its notification. A stop that the server has
  /// not heard of yet is told now.
  static Future<void> resume(SupabaseClient client) async {
    if (kIsWeb) return;
    final pass = await SharingPass.load();
    if (pass == null || !pass.isKey) return;
    final isMine =
        !pass.isStopping &&
        !pass.isOver(DateTime.now()) &&
        pass.userId == client.auth.currentUser?.id;
    final isRunning = await FlutterForegroundTask.isRunningService;
    if (isMine && isRunning) return;
    if (isMine && await _isAllowed()) {
      await _runService(pass);
      return;
    }
    if (isRunning) await FlutterForegroundTask.stopService();
    await pass.end(client);
    await SharingPass.forget();
  }

  /// Taking the permission away is a "stop" as well.
  static Future<bool> _isAllowed() async {
    final location = await Geolocator.checkPermission();
    return (location == LocationPermission.always ||
            location == LocationPermission.whileInUse) &&
        await FlutterForegroundTask.checkNotificationPermission() ==
            NotificationPermission.granted;
  }

  @override
  Future<LatLng> whereAmI() async {
    await _checkLocation();
    final fix = await _firstFix();
    return LatLng(fix.latitude, fix.longitude);
  }

  @override
  Future<void> extend() async {
    final languageCode = kIsWeb
        ? 'uz'
        : (await SharingPass.load())?.languageCode ?? 'uz';
    final pass = await _openPass(
      languageCode: languageCode,
      untilStopped: false,
    );
    if (kIsWeb) {
      await pass.send(_client, await _findFix(LocationAccuracy.high));
      _startWebTimer(pass);
    } else {
      if (pass.isKey) await pass.save();
      // The service sends its position right away and counts a new hour.
      FlutterForegroundTask.sendDataToTask({_passKey: pass.toJson()});
    }
  }

  /// An access token that lasts as long as the hour does.
  Future<String> _freshToken() async {
    final session = _client.auth.currentSession;
    if (session == null) {
      throw const LocationException(LocationProblem.signedOut);
    }
    final expiresAt = DateTime.fromMillisecondsSinceEpoch(
      (session.expiresAt ?? 0) * 1000,
    );
    if (expiresAt.difference(DateTime.now()) > const Duration(minutes: 59)) {
      return session.accessToken;
    }
    final fresh = (await _client.auth.refreshSession()).session;
    if (fresh == null) throw const LocationException(LocationProblem.signedOut);
    return fresh.accessToken;
  }

  @override
  Future<void> stop() => stopSharing(_client);

  static Future<void> stopSharing(SupabaseClient client) async {
    final pass = kIsWeb ? null : await SharingPass.load();
    // Before anything else, so that nothing can start it again.
    if (pass != null && pass.isKey) await pass.stopping.save();
    Object? serverError;
    try {
      await client.rpc<void>('stop_my_location_sharing');
    } catch (error) {
      serverError = error;
    }
    if (kIsWeb) {
      _webTimer?.cancel();
      _webTimer = null;
    } else if (await FlutterForegroundTask.isRunningService) {
      final result = await FlutterForegroundTask.stopService();
      if (result case ServiceRequestFailure(:final error)) throw error;
    }
    if (serverError != null) {
      if (kDebugMode) debugPrint('Stop sharing: $serverError');
      throw const LocationException(LocationProblem.stopNotConfirmed);
    }
    if (!kIsWeb) await SharingPass.forget();
  }

  Future<void> _checkLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationException(LocationProblem.gpsOff);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(LocationProblem.deniedForever);
    }
    // "While using the app" is enough to start: Android keeps that permission
    // for the service it starts for as long as its notification is visible.
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw const LocationException(LocationProblem.denied);
    }
  }

  /// Sharing also needs its notification, so that it can't go unnoticed.
  Future<void> _checkPermissions() async {
    await _checkLocation();
    if (kIsWeb) return;
    var notifications =
        await FlutterForegroundTask.checkNotificationPermission();
    if (notifications != NotificationPermission.granted) {
      notifications =
          await FlutterForegroundTask.requestNotificationPermission();
    }
    if (notifications != NotificationPermission.granted) {
      throw const LocationException(LocationProblem.notificationsOff);
    }
  }

  void _startWebTimer(SharingPass pass) {
    final loop = SharingLoop(
      find: _findFix,
      send: (fix, isResting, battery) => pass.send(
        _client,
        fix,
        isResting: isResting,
        battery: battery.level,
        charging: battery.isCharging,
      ),
      canRest: pass.isKey,
      readBattery: readBattery,
    );
    var busy = false;
    _webTimer?.cancel();
    _webTimer = Timer.periodic(const Duration(seconds: 20), (_) async {
      if (busy) return;
      busy = true;
      try {
        if (pass.isOver(DateTime.now())) {
          await stop();
          if (!_events.isClosed) _events.add(LocationProblem.expired);
          return;
        }
        if (await loop.step() && !_events.isClosed) _events.add(null);
      } catch (error) {
        final problem = _problemOf(error);
        if (problem == LocationProblem.notAllowed) {
          _webTimer?.cancel();
          _webTimer = null;
        }
        if (!_events.isClosed) _events.add(problem);
      } finally {
        busy = false;
      }
    });
  }

  @override
  Future<void> openSettingsFor(LocationProblem problem) async {
    if (kIsWeb) return;
    if (problem == LocationProblem.gpsOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  @override
  Future<void> resumeIfNeeded() => kIsWeb ? Future.value() : resume(_client);

  @override
  Future<Set<BackgroundNeed>> missingForBackground() async {
    if (kIsWeb) return const {};
    final isAlways =
        await Geolocator.checkPermission() == LocationPermission.always;
    if (isAlways &&
        !_restarts &&
        await FlutterForegroundTask.isRunningService &&
        (await SharingPass.load())?.until == null) {
      _restarts = true;
      await FlutterForegroundTask.updateService(
        foregroundTaskOptions: _taskOptions(restarts: true),
      );
    }
    return {
      if (!isAlways) BackgroundNeed.alwaysLocation,
      if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations)
        BackgroundNeed.battery,
    };
  }

  @override
  Future<void> allow(BackgroundNeed need) => switch (need) {
    BackgroundNeed.alwaysLocation => Phone.askAlwaysLocation(),
    BackgroundNeed.battery =>
      FlutterForegroundTask.requestIgnoreBatteryOptimization(),
  };

  @override
  void dispose() {
    if (!kIsWeb) FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    unawaited(_events.close());
  }
}

/// The position for the first message. One from the last minute is there at
/// once, and the service sends a new one right after.
Future<Fix> _firstFix() async {
  if (!kIsWeb) {
    try {
      final known = await Geolocator.getLastKnownPosition();
      if (known != null &&
          known.accuracy <= 100 &&
          DateTime.now().difference(known.timestamp).abs() <
              const Duration(minutes: 1)) {
        return Fix(known.latitude, known.longitude, accuracy: known.accuracy);
      }
    } on Exception catch (error) {
      if (kDebugMode) debugPrint('Last known position: $error');
    }
  }
  return _findFix(LocationAccuracy.high);
}

Future<Fix> _findFix(LocationAccuracy accuracy) async {
  try {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(
        accuracy: accuracy,
        timeLimit: const Duration(seconds: 18),
      ),
    );
    return Fix(
      position.latitude,
      position.longitude,
      accuracy: position.accuracy,
    );
  } on LocationServiceDisabledException {
    throw const LocationException(LocationProblem.gpsOff);
  } on PermissionDeniedException {
    throw const LocationException(LocationProblem.denied);
  } on TimeoutException {
    throw const LocationException(LocationProblem.noPosition);
  }
}

/// What went wrong while a position was looked for or sent.
LocationProblem _problemOf(Object error) => switch (error) {
  LocationException(:final problem) => problem,
  // The server's "no", for example when the pair has ended.
  PostgrestException(code: '42501') => LocationProblem.notAllowed,
  // The sign-in of the hour ran out, and with it the hour.
  PostgrestException(:final code?) when code.startsWith('PGRST3') =>
    LocationProblem.expired,
  _ => LocationProblem.offline,
};

@pragma('vm:entry-point')
void startLocationSharingTask() {
  FlutterForegroundTask.setTaskHandler(_LocationSharingTaskHandler());
}

/// The part that runs while the app is closed. Android can also start it by
/// itself, so it knows only what the pass says.
class _LocationSharingTaskHandler extends TaskHandler {
  SharingPass? _pass;
  SupabaseClient? _client;
  SharingLoop? _loop;
  bool _publishing = false;

  void _tell(LocationProblem? problem) =>
      FlutterForegroundTask.sendDataToMain({'problem': problem?.name});

  Future<void> _end(LocationProblem problem) async {
    _tell(problem);
    await SharingPass.forget();
    await FlutterForegroundTask.stopService();
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    final pass = await SharingPass.load();
    if (pass == null) {
      await _end(LocationProblem.signedOut);
      return;
    }
    if (pass.isStopping) {
      await _stop(pass);
      return;
    }
    // A sign-in is not left lying about. A key can only move or end this
    // sharing, and it is needed after a restart.
    if (!pass.isKey) await SharingPass.forget();
    await _use(pass);
  }

  Future<void> _use(SharingPass pass) async {
    final old = _client;
    final client = pass.connect();
    _pass = pass;
    _client = client;
    _loop = SharingLoop(
      find: _findFix,
      send: (fix, isResting, battery) => pass.send(
        client,
        fix,
        isResting: isResting,
        battery: battery.level,
        charging: battery.isCharging,
      ),
      canRest: pass.isKey,
      readBattery: readBattery,
    );
    unawaited(old?.dispose());
    await _step();
  }

  @override
  void onRepeatEvent(DateTime timestamp) => unawaited(_step());

  @override
  void onReceiveData(Object data) {
    if (data is! Map) return;
    final pass = SharingPass.tryParse(data[LocationSharingService._passKey]);
    if (pass != null) unawaited(_use(pass));
  }

  Future<void> _step() async {
    final pass = _pass;
    final client = _client;
    final loop = _loop;
    if (pass == null || client == null || loop == null || _publishing) return;
    _publishing = true;
    try {
      if (pass.isOver(DateTime.now())) {
        // The server has already hidden the location. Nothing may go on
        // reading the position after that.
        try {
          await pass.end(client);
        } catch (_) {}
        await _end(LocationProblem.expired);
        return;
      }
      if (await loop.step()) _tell(null);
    } catch (error) {
      // Another hour has just begun: this answer was about the old one.
      if (pass != _pass) return;
      final problem = _problemOf(error);
      switch (problem) {
        case LocationProblem.denied:
          // Whoever takes the permission away wants to be off the map.
          try {
            await pass.end(client);
          } catch (_) {}
          await _end(problem);
        case LocationProblem.notAllowed || LocationProblem.expired:
          await _end(problem);
        default:
          _tell(problem);
      }
    } finally {
      _publishing = false;
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _client?.dispose();
  }

  /// Since Android 14 this notification can be wiped away too. As long as the
  /// location is shared it comes back.
  @override
  void onNotificationDismissed() {
    if (_pass != null) unawaited(FlutterForegroundTask.updateService());
  }

  @override
  void onNotificationButtonPressed(String id) {
    final pass = _pass;
    if (id == LocationSharingService._stopButtonId && pass != null) {
      unawaited(_stop(pass));
    }
  }

  Future<void> _stop(SharingPass pass) async {
    _pass = null;
    try {
      // Written down first: without a network the app tells it later.
      if (pass.isKey) await pass.stopping.save();
      await pass.end(_client ?? pass.connect());
      await SharingPass.forget();
      _tell(null);
    } catch (_) {
      _tell(LocationProblem.stopNotConfirmed);
    } finally {
      await FlutterForegroundTask.stopService();
    }
  }
}
