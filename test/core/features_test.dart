import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:together/core/features.dart';

void main() {
  late FeaturesController features;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    features = FeaturesController();
  });

  test('nothing is shown until the server says it can do it', () async {
    expect(features.isActive(AppFeature.dailyQuestion), isFalse);
    await features.refresh(() async => {'daily_question'});
    expect(features.isActive(AppFeature.dailyQuestion), isTrue);
    expect(features.isActive(AppFeature.wishList), isFalse);
  });

  test('a server without the newer tables shows none of them', () async {
    await features.refresh(() async => {'daily_question'});
    await features.refresh(() async => null);
    expect(features.isActive(AppFeature.dailyQuestion), isFalse);
  });

  test('the last answer stays in use without a network', () async {
    await features.refresh(() async => {'daily_question'});
    await features.refresh(() async => throw StateError('no network'));
    expect(features.isActive(AppFeature.dailyQuestion), isTrue);

    final next = FeaturesController();
    await next.initialize();
    expect(next.isActive(AppFeature.dailyQuestion), isTrue);
  });

  test('a switch is kept, and works the same after switching back', () async {
    await features.refresh(() async => {'daily_question'});
    await features.setOn(AppFeature.dailyQuestion, false);
    expect(features.isActive(AppFeature.dailyQuestion), isFalse);

    final next = FeaturesController();
    await next.initialize();
    expect(next.isActive(AppFeature.dailyQuestion), isFalse);
    await next.setOn(AppFeature.dailyQuestion, true);
    expect(next.isActive(AppFeature.dailyQuestion), isTrue);
  });

  test('notifications while closed wait for the person to ask for them', () {
    expect(features.isOn(AppFeature.closedNotifications), isFalse);
    expect(features.isChosen(AppFeature.closedNotifications), isFalse);
  });
}
