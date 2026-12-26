import 'package:flutter/widgets.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';

/// What can end or hold up location sharing. The background task sends the
/// [name], so the words are chosen by the screen, in the person's language.
enum LocationProblem {
  gpsOff,
  denied,
  deniedForever,
  notificationsOff,
  noPosition,
  offline,
  signedOut,
  notAllowed,
  expired,
  serviceFailed,
  stopNotConfirmed;

  static LocationProblem? byName(Object? name) =>
      values.where((value) => value.name == name).firstOrNull;
}

class LocationException implements Exception {
  const LocationException(this.problem);

  final LocationProblem problem;

  @override
  String toString() => 'LocationException(${problem.name})';
}

String locationErrorText(BuildContext context, Object error) =>
    error is LocationException
    ? locationProblemText(context, error.problem)
    : friendlyError(context, error);

String locationProblemText(BuildContext context, LocationProblem problem) {
  String t(String uz, String en) => tr(context, uz: uz, en: en);
  return switch (problem) {
    LocationProblem.gpsOff => t(
      'Telefonda GPS o‘chiq. Uni yoqing va qayta urining.',
      'Location is off on this phone. Turn it on and try again.',
    ),
    LocationProblem.denied => t(
      'Joylashuvga ruxsat bermaguningizcha ulashish boshlanmaydi.',
      'Sharing can’t start until you allow location.',
    ),
    LocationProblem.deniedForever => t(
      'Joylashuvga ruxsat avval rad etilgan. Uni ilova sozlamalarida yoqing.',
      'Location was denied before. Allow it in the app’s settings.',
    ),
    LocationProblem.notificationsOff => t(
      'Bildirishnomaga ruxsat bering. U joylashuvingiz ulashilayotganini doim ko‘rsatib turadi.',
      'Allow notifications. One stays visible the whole time your location is shared.',
    ),
    LocationProblem.noPosition => t(
      'Telefon joylashuvni aniqlay olmadi. Ochiqroq joyda qayta urining.',
      'The phone couldn’t find its position. Try again in a more open place.',
    ),
    LocationProblem.offline => t(
      'Joylashuv yuborilmadi. Internetni tekshiring.',
      'Your location wasn’t sent. Check the internet connection.',
    ),
    LocationProblem.signedOut => t(
      'Akkauntga qayta kiring. Joylashuv ulashish to‘xtadi.',
      'Sign in again. Location sharing has stopped.',
    ),
    LocationProblem.notAllowed => t(
      'Ulashish to‘xtadi: juftlik uzilgan yoki uni boshqa qurilmada to‘xtatgansiz.',
      'Sharing stopped: you are no longer paired, or you stopped it on another device.',
    ),
    LocationProblem.expired => t(
      'Bir soat tugadi, joylashuvingiz endi ulashilmayapti.',
      'The hour is over. Your location is no longer shared.',
    ),
    LocationProblem.serviceFailed => t(
      'Ulashish xizmati ishga tushmadi. Qayta urinib ko‘ring.',
      'The sharing service didn’t start. Please try again.',
    ),
    LocationProblem.stopNotConfirmed => t(
      'Telefon joylashuv yuborishni to‘xtatdi. Oxirgi nuqta internet ulanib, ilovani ochganingizda o‘chadi, eng kechi bir kunda.',
      'The phone stopped sending. The last point disappears when you open the app online, or after a day at the latest.',
    ),
  };
}
