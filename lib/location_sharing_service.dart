import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/supabase_config.dart';

class LocationSharingService {
  static const _serviceId = 4817;
  static const _stopButtonId = 'stop_location_sharing';
  static Timer? _webLocationTimer;
  static bool _webPublishing = false;
  static String _languageCode = 'uz';

  static void initialize({String languageCode = 'uz'}) {
    _languageCode = languageCode;
    if (kIsWeb) return;
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'together_location_sharing',
        channelName: _languageCode == 'en'
            ? 'Location sharing'
            : 'Joylashuv ulashish',
        channelDescription: _languageCode == 'en'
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

  static Future<void> start(
    SupabaseClient client, {
    String? languageCode,
  }) async {
    _languageCode = languageCode ?? _languageCode;
    if (kIsWeb) {
      throw UnsupportedError(
        'Joylashuv ulashishni Android ilovasidan boshlang.',
      );
    }

    final notificationPermission =
        await FlutterForegroundTask.checkNotificationPermission();
    if (notificationPermission != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }

    final updatedPermission =
        await FlutterForegroundTask.checkNotificationPermission();
    if (updatedPermission != NotificationPermission.granted) {
      throw StateError(
        'Joylashuv ulashish uchun doimiy bildirishnomaga ruxsat kerak.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    await client.rpc('start_my_location_sharing');
    try {
      await _saveLocation(client, position);
    } catch (error) {
      await client.rpc('stop_my_location_sharing');
      rethrow;
    }

    final result = await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: const [ForegroundServiceTypes.location],
      notificationTitle: _languageCode == 'en'
          ? 'Location is being shared'
          : 'Joylashuvingiz ulashilmoqda',
      notificationText: _languageCode == 'en'
          ? 'Sharing your location with your partner.'
          : 'Juftingiz bilan joylashuv ulashilmoqda.',
      notificationButtons: [
        NotificationButton(
          id: _stopButtonId,
          text: _languageCode == 'en' ? 'Stop' : 'To‘xtatish',
        ),
      ],
      callback: startLocationSharingTask,
    );

    if (result case ServiceRequestFailure(:final error)) {
      try {
        await client.rpc('stop_my_location_sharing');
      } catch (cleanupError) {
        throw StateError(
          'Fon xizmati ishga tushmadi ($error). '
          'Ulashishni bekor qilish ham amalga oshmadi ($cleanupError).',
        );
      }
      throw StateError('Fon xizmati ishga tushmadi: $error');
    }
  }

  static Future<void> stop(SupabaseClient client) async {
    Object? databaseError;
    try {
      await client.rpc('stop_my_location_sharing');
    } catch (error) {
      databaseError = error;
    }

    if (!kIsWeb && await FlutterForegroundTask.isRunningService) {
      final result = await FlutterForegroundTask.stopService();
      if (result case ServiceRequestFailure(:final error)) {
        throw StateError('Fon xizmati to‘xtamadi: $error');
      }
    }
    if (kIsWeb) {
      _webLocationTimer?.cancel();
      _webLocationTimer = null;
    }
    if (databaseError != null) {
      throw StateError(
        'Telefoningizdagi GPS xizmati to‘xtadi, ammo serverdagi joylashuvni '
        'o‘chirish amalga oshmadi: $databaseError',
      );
    }
  }

  static Future<void> startWeb(
    SupabaseClient client, {
    required ValueChanged<String> onError,
  }) async {
    if (!kIsWeb) {
      throw UnsupportedError('Web joylashuv rejimi faqat brauzerda ishlaydi.');
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    await client.rpc('start_my_location_sharing');
    try {
      await _saveLocation(client, position);
    } catch (error) {
      await client.rpc('stop_my_location_sharing');
      rethrow;
    }

    _webLocationTimer?.cancel();
    _webLocationTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => unawaited(_publishWebLocation(client, onError)),
    );
  }

  static Future<void> _publishWebLocation(
    SupabaseClient client,
    ValueChanged<String> onError,
  ) async {
    if (_webPublishing) return;
    _webPublishing = true;
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      await _saveLocation(client, position);
    } catch (error) {
      onError(
        'Brauzer joylashuvni yangilay olmadi. Sahifani ochiq tuting va '
        'GPS ruxsati hamda internetni tekshiring. ($error)',
      );
    } finally {
      _webPublishing = false;
    }
  }

  static Future<void> _saveLocation(
    SupabaseClient client,
    Position position,
  ) async {
    await client.rpc(
      'update_my_location',
      params: {
        'p_latitude': position.latitude,
        'p_longitude': position.longitude,
      },
    );
  }
}

@pragma('vm:entry-point')
void startLocationSharingTask() {
  FlutterForegroundTask.setTaskHandler(_LocationSharingTaskHandler());
}

class _LocationSharingTaskHandler extends TaskHandler {
  SupabaseClient? _client;
  bool _publishing = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
    _client = Supabase.instance.client;
    if (_client!.auth.currentSession == null) {
      FlutterForegroundTask.sendDataToMain({
        'error': 'Akkaunt sessiyasi topilmadi. Joylashuv ulashish to‘xtatildi.',
      });
      await FlutterForegroundTask.stopService();
      return;
    }
    await _publishLocation();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    unawaited(_publishLocation());
  }

  Future<void> _publishLocation() async {
    final client = _client;
    if (client == null || _publishing) return;

    _publishing = true;
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      await client.rpc(
        'update_my_location',
        params: {
          'p_latitude': position.latitude,
          'p_longitude': position.longitude,
        },
      );
      FlutterForegroundTask.sendDataToMain({
        'updatedAt': DateTime.now().toIso8601String(),
      });
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        FlutterForegroundTask.sendDataToMain({
          'error':
              'Juftlik yoki joylashuv ulashish ruxsati tugadi. GPS xizmati '
              'to‘xtatildi.',
        });
        await FlutterForegroundTask.stopService();
      } else {
        _sendLocationError();
      }
    } on AuthException {
      FlutterForegroundTask.sendDataToMain({
        'error': 'Kirish sessiyasi tugadi. GPS xizmati to‘xtatildi.',
      });
      await FlutterForegroundTask.stopService();
    } catch (_) {
      _sendLocationError();
    } finally {
      _publishing = false;
    }
  }

  void _sendLocationError() {
    FlutterForegroundTask.sendDataToMain({
      'error': 'Joylashuv serverga yuborilmadi. Internetni tekshiring.',
    });
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  @override
  void onNotificationButtonPressed(String id) {
    if (id == LocationSharingService._stopButtonId) {
      unawaited(_stopFromNotification());
    }
  }

  Future<void> _stopFromNotification() async {
    try {
      await _client?.rpc('stop_my_location_sharing');
    } catch (_) {
      FlutterForegroundTask.sendDataToMain({
        'error':
            'GPS xizmati to‘xtatildi, lekin serverdagi joylashuvni o‘chirish '
            'uchun internet kerak.',
      });
    } finally {
      await FlutterForegroundTask.stopService();
    }
  }
}
