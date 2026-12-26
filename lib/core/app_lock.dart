import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app lock. A PIN, kept only as a salted hash, with the phone's own
/// fingerprint or face as a shortcut. It guards the whole app, so that a phone
/// left on a table doesn't open the chat.
///
/// This is a lock on the app, not on the data: it keeps a passer-by out, and
/// it never pretends to be more. The PIN never leaves the phone.
class AppLock extends ChangeNotifier {
  AppLock({LocalAuthentication? auth, this.isSupported = !kIsWeb})
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  /// False on the web, where there is nothing to lock behind.
  final bool isSupported;

  static const _pinKey = 'app_lock_pin';
  static const _saltKey = 'app_lock_salt';
  static const _biometricKey = 'app_lock_biometric';

  SharedPreferences? _prefs;
  String? _pinHash;
  String? _salt;
  bool _useBiometric = false;

  /// Locked until the right PIN or the phone's own check lets it through. It
  /// starts locked whenever a PIN is set, so a cold start asks for it.
  bool _locked = true;

  bool get isOn => _pinHash != null;
  bool get useBiometric => _useBiometric;
  bool get isLocked => isOn && _locked;

  Future<void> initialize() async {
    if (!isSupported) return;
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    _pinHash = prefs.getString(_pinKey);
    _salt = prefs.getString(_saltKey);
    _useBiometric = prefs.getBool(_biometricKey) ?? false;
    _locked = _pinHash != null;
    notifyListeners();
  }

  /// Whether this phone has a fingerprint or face set up to use.
  Future<bool> hasBiometric() async {
    if (!isSupported) return false;
    try {
      if (!await _auth.isDeviceSupported()) return false;
      return await _auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  String _hash(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt$pin')).toString();

  String _newSalt() {
    final random = Random.secure();
    return base64Url.encode(List<int>.generate(16, (_) => random.nextInt(256)));
  }

  /// Turns the lock on, or changes the PIN. A four-or-more-digit PIN only.
  Future<void> setPin(String pin, {bool useBiometric = false}) async {
    final salt = _newSalt();
    _salt = salt;
    _pinHash = _hash(pin, salt);
    _useBiometric = useBiometric;
    _locked = false;
    await _prefs?.setString(_saltKey, salt);
    await _prefs?.setString(_pinKey, _pinHash!);
    await _prefs?.setBool(_biometricKey, useBiometric);
    notifyListeners();
  }

  Future<void> setUseBiometric(bool value) async {
    _useBiometric = value;
    await _prefs?.setBool(_biometricKey, value);
    notifyListeners();
  }

  bool verify(String pin) {
    final salt = _salt;
    final hash = _pinHash;
    if (salt == null || hash == null) return false;
    return _hash(pin, salt) == hash;
  }

  /// Turns the lock off. Needs the current PIN, so a passer-by can't.
  Future<bool> turnOff(String pin) async {
    if (!verify(pin)) return false;
    _pinHash = null;
    _salt = null;
    _useBiometric = false;
    _locked = false;
    await _prefs?.remove(_pinKey);
    await _prefs?.remove(_saltKey);
    await _prefs?.remove(_biometricKey);
    notifyListeners();
    return true;
  }

  void unlock() {
    if (!_locked) return;
    _locked = false;
    notifyListeners();
  }

  /// Locks again, for when the app leaves the screen.
  void lock() {
    if (!isOn || _locked) return;
    _locked = true;
    notifyListeners();
  }

  /// Asks the phone for its own fingerprint or face. Returns true when it let
  /// the person through; any error or refusal just leaves the PIN as the way.
  Future<bool> unlockWithBiometric(String reason) async {
    if (!isSupported || !_useBiometric) return false;
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      if (ok) unlock();
      return ok;
    } catch (_) {
      return false;
    }
  }
}
