import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:together/core/app_lock.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  AppLock make() => AppLock(isSupported: true);

  test('starts off and unlocked', () async {
    final lock = make();
    await lock.initialize();
    expect(lock.isOn, isFalse);
    expect(lock.isLocked, isFalse);
  });

  test('a set PIN turns the lock on and verifies', () async {
    final lock = make();
    await lock.initialize();
    await lock.setPin('1234');
    expect(lock.isOn, isTrue);
    expect(lock.verify('1234'), isTrue);
    expect(lock.verify('0000'), isFalse);
  });

  test('the PIN is not kept in the clear', () async {
    final lock = make();
    await lock.initialize();
    await lock.setPin('1234');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_lock_pin'), isNot(contains('1234')));
  });

  test('it stays set across a restart and starts locked', () async {
    final first = make();
    await first.initialize();
    await first.setPin('4321');

    final again = make();
    await again.initialize();
    expect(again.isOn, isTrue);
    expect(again.isLocked, isTrue);
    expect(again.verify('4321'), isTrue);
  });

  test('locking and unlocking toggles only while on', () async {
    final lock = make();
    await lock.initialize();
    lock.lock();
    expect(lock.isLocked, isFalse); // nothing to lock yet
    await lock.setPin('1111');
    lock.lock();
    expect(lock.isLocked, isTrue);
    lock.unlock();
    expect(lock.isLocked, isFalse);
  });

  test('turning off needs the right PIN', () async {
    final lock = make();
    await lock.initialize();
    await lock.setPin('2468');
    expect(await lock.turnOff('0000'), isFalse);
    expect(lock.isOn, isTrue);
    expect(await lock.turnOff('2468'), isTrue);
    expect(lock.isOn, isFalse);
  });

  test('does nothing on the web', () async {
    final lock = AppLock(isSupported: false);
    await lock.initialize();
    expect(lock.isOn, isFalse);
    expect(await lock.hasBiometric(), isFalse);
    expect(await lock.unlockWithBiometric('x'), isFalse);
  });
}
