import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_config.dart';
import 'location_problem.dart';
import 'sharing_loop.dart';

/// The server stops showing a location one hour after sharing was started.
const sharingLifetime = Duration(hours: 1);

/// What the location screen needs. Tests replace it.
abstract interface class LocationSharing {
  Future<bool> isRunning();

  /// Starts sharing for an hour. Throws a [LocationException] when something
  /// is in the way.
  Future<void> start({required String languageCode});

  /// Where this phone is, for its own screen. Nothing is sent anywhere.
  Future<LatLng> whereAmI();

  /// Another full hour from now.
  Future<void> extend();
  Future<void> stop();

  /// Problems of the running service, or null for a sign of life.
  Stream<LocationProblem?> get events;
  Future<void> openSettingsFor(LocationProblem problem);
  void dispose();
}

class LocationSharingService implements LocationSharing {
  LocationSharingService(this._client) {
    if (!kIsWeb) FlutterForegroundTask.addTaskDataCallback(_onTaskData);
  }

  static const _serviceId = 4817;
  static const _stopButtonId = 'stop_location_sharing';
  static const _tokenKey = 'location_access_token';
  static Timer? _webTimer;

  final SupabaseClient _client;
  final _events = StreamController<LocationProblem?>.broadcast();

  static void initialize({String languageCode = 'uz'}) {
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
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(
          const Duration(seconds: 20).inMilliseconds,
        ),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowAutoRestart: false,
      ),
    );
  }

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
  Future<void> start({required String languageCode}) async {
    await _checkPermissions();
    // Both take seconds on a weak connection, so they run side by side.
    final freshToken = _freshToken()..ignore();
    final fix = await _firstFix();
    final token = await freshToken;
    await _client.rpc<void>('start_my_location_sharing');
    try {
      await _publish(_client, fix);
    } catch (_) {
      await _client.rpc<void>('stop_my_location_sharing');
      rethrow;
    }
    if (kIsWeb) {
      _startWebTimer();
      return;
    }
    await FlutterForegroundTask.saveData(key: _tokenKey, value: token);
    // The language may have changed since the app was opened.
    initialize(languageCode: languageCode);
    final english = languageCode == 'en';
    final result = await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: const [ForegroundServiceTypes.location],
      notificationTitle: english
          ? 'Your location is being shared'
          : 'Joylashuvingiz ulashilmoqda',
      notificationText: english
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
      // Nobody may stay visible without the notification.
      await _client.rpc<void>('stop_my_location_sharing');
      throw const LocationException(LocationProblem.serviceFailed);
    }
  }

  @override
  Future<LatLng> whereAmI() async {
    await _checkLocation();
    final fix = await _firstFix();
    return LatLng(fix.latitude, fix.longitude);
  }

  @override
  Future<void> extend() async {
    final token = await _freshToken();
    await _client.rpc<void>('start_my_location_sharing');
    if (kIsWeb) {
      await _publish(_client, await _findFix(LocationAccuracy.high));
      _startWebTimer();
    } else {
      // The service sends its position right away and counts a new hour.
      FlutterForegroundTask.sendDataToTask({_tokenKey: token});
    }
  }

  /// An access token that lasts as long as the sharing does.
  ///
  /// The background service gets only this token and never renews the session
  /// itself. Two parts of the app renewing the same session would invalidate
  /// each other's copy, and the person would find themselves signed out.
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
    // "While using the app" is enough: sharing always starts from the open
    // app, and Android keeps that permission for the service it starts for as
    // long as its notification is visible.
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

  void _startWebTimer() {
    final until = DateTime.now().add(sharingLifetime);
    final loop = SharingLoop(
      find: _findFix,
      send: (fix) => _publish(_client, fix),
    );
    var busy = false;
    _webTimer?.cancel();
    _webTimer = Timer.periodic(const Duration(seconds: 20), (_) async {
      if (busy) return;
      busy = true;
      try {
        if (DateTime.now().isAfter(until)) {
          await stop();
          if (!_events.isClosed) _events.add(LocationProblem.expired);
          return;
        }
        if (await loop.step() && !_events.isClosed) _events.add(null);
      } on LocationException catch (error) {
        if (!_events.isClosed) _events.add(error.problem);
      } on PostgrestException catch (error) {
        // The server's "no", for example when the pair has ended.
        final refused = error.code == '42501';
        if (refused) {
          _webTimer?.cancel();
          _webTimer = null;
        }
        if (!_events.isClosed) {
          _events.add(
            refused ? LocationProblem.notAllowed : LocationProblem.offline,
          );
        }
      } catch (_) {
        if (!_events.isClosed) _events.add(LocationProblem.offline);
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

Future<void> _publish(SupabaseClient client, Fix fix) {
  return client.rpc<void>(
    'update_my_location',
    params: {'p_latitude': fix.latitude, 'p_longitude': fix.longitude},
  );
}

@pragma('vm:entry-point')
void startLocationSharingTask() {
  FlutterForegroundTask.setTaskHandler(_LocationSharingTaskHandler());
}

class _LocationSharingTaskHandler extends TaskHandler {
  SupabaseClient? _client;
  String? _token;
  DateTime _until = DateTime.now().add(sharingLifetime);
  late final _loop = SharingLoop(
    find: _findFix,
    send: (fix) => _publish(_client!, fix),
  );
  bool _publishing = false;

  void _tell(LocationProblem? problem) =>
      FlutterForegroundTask.sendDataToMain({'problem': problem?.name});

  Future<void> _end(LocationProblem problem) async {
    _tell(problem);
    await FlutterForegroundTask.stopService();
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    const key = LocationSharingService._tokenKey;
    _token = await FlutterForegroundTask.getData<String>(key: key);
    await FlutterForegroundTask.removeData(key: key);
    if (_token == null) {
      await _end(LocationProblem.signedOut);
      return;
    }
    _client = SupabaseClient(
      supabaseUrl,
      supabaseKey,
      accessToken: () async => _token,
    );
    await _step();
  }

  @override
  void onRepeatEvent(DateTime timestamp) => unawaited(_step());

  @override
  void onReceiveData(Object data) {
    if (data is! Map) return;
    final token = data[LocationSharingService._tokenKey];
    if (token is! String) return;
    _token = token;
    _until = DateTime.now().add(sharingLifetime);
    _loop.restart();
    unawaited(_step());
  }

  Future<void> _step() async {
    final client = _client;
    if (client == null || _publishing) return;
    _publishing = true;
    try {
      if (DateTime.now().isAfter(_until)) {
        // The server has already hidden the location. Nothing may go on
        // reading the position after that.
        try {
          await client.rpc<void>('stop_my_location_sharing');
        } catch (_) {}
        await _end(LocationProblem.expired);
        return;
      }
      if (await _loop.step()) _tell(null);
    } on LocationException catch (error) {
      if (error.problem == LocationProblem.denied) {
        await _end(LocationProblem.denied);
      } else {
        _tell(error.problem);
      }
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        await _end(LocationProblem.notAllowed);
      } else if (error.code?.startsWith('PGRST3') ?? false) {
        // The token ran out, and with it the hour.
        await _end(LocationProblem.expired);
      } else {
        _tell(LocationProblem.offline);
      }
    } catch (_) {
      _tell(LocationProblem.offline);
    } finally {
      _publishing = false;
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _client?.dispose();
  }

  @override
  void onNotificationButtonPressed(String id) {
    if (id == LocationSharingService._stopButtonId) unawaited(_stop());
  }

  Future<void> _stop() async {
    try {
      await _client?.rpc<void>('stop_my_location_sharing');
      _tell(null);
    } catch (_) {
      _tell(LocationProblem.stopNotConfirmed);
    } finally {
      await FlutterForegroundTask.stopService();
    }
  }
}
