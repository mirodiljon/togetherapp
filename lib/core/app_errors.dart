import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'localization.dart';

/// Turns any error into one short sentence a person can act on.
///
/// Raw exception texts (table names, SQL codes, stack traces) must never reach
/// the screen: they don't help the reader and they describe the backend.
String friendlyError(BuildContext context, Object error) {
  return friendlyErrorFor(Localizations.localeOf(context).languageCode, error);
}

String friendlyErrorFor(String languageCode, Object error) {
  String t(String uz, String en) => trForLanguage(languageCode, uz: uz, en: en);

  if (kDebugMode) debugPrint('friendlyError: $error');

  if (isNetworkError(error)) {
    return t(
      'Internet bilan aloqa yo‘q. Tarmoqni tekshirib, qayta urinib ko‘ring.',
      'No internet connection. Check your network and try again.',
    );
  }
  if (error is AuthException) {
    return authErrorMessage(error.message, languageCode: languageCode);
  }

  final message =
      (error is PostgrestException
              ? error.message
              : error is StorageException
              ? error.message
              : error.toString())
          .toLowerCase();

  if (message.contains('invitation code is invalid')) {
    return t(
      'Kod noto‘g‘ri yoki muddati tugagan. Juftingizdan yangi kod so‘rang.',
      'The code is wrong or has expired. Ask your partner for a new one.',
    );
  }
  if (message.contains('owner is already paired') ||
      message.contains('one of the users is already paired')) {
    return t(
      'Bu odam allaqachon boshqa juftlikda.',
      'This person is already in a pair.',
    );
  }
  if (message.contains('already paired')) {
    return t(
      'Siz hali avvalgi juftlikdasiz. Uni uzish tugamagan bo‘lsa, keyinroq '
          'urinib ko‘ring.',
      'You are still in a pair. If it is being ended, try again later.',
    );
  }
  if (message.contains('ended pair are still stored')) {
    return t(
      'Ba’zi fayllar o‘chmay qoldi. Qayta urinib ko‘ring.',
      'Some files could not be deleted. Please try again.',
    );
  }
  if (message.contains('already have a pending')) {
    return t(
      'Yuborgan so‘rovingiz hali javob kutmoqda.',
      'Your earlier request is still waiting for an answer.',
    );
  }
  if (message.contains('request is unavailable')) {
    return t(
      'Bu so‘rov endi mavjud emas.',
      'This request is no longer available.',
    );
  }
  if (message.contains('active couple') ||
      message.contains('active paired session')) {
    return t(
      'Buning uchun avval juftingiz bilan ulaning.',
      'Connect with your partner first.',
    );
  }
  if (message.contains('answers are already open')) {
    return t(
      'Ikkala javob ham ochilgan, endi uni o‘zgartirib bo‘lmaydi.',
      'Both answers are open, so they can’t be changed any more.',
    );
  }
  if (message.contains('wait half a minute')) {
    return t(
      'Hozirgina yubordingiz. Yarim daqiqadan keyin yana yuborsa bo‘ladi.',
      'You just sent one. You can send another in half a minute.',
    );
  }
  if (message.contains('daily limit is reached')) {
    return t(
      'Bugun juda ko‘p yubordingiz. Ertaga yana yuborsangiz bo‘ladi.',
      'You have sent a lot today. You can send more tomorrow.',
    );
  }
  if (message.contains('exceeded the maximum allowed size') ||
      message.contains('payload too large')) {
    return t('Fayl juda katta.', 'The file is too large.');
  }
  if (message.contains('mime type')) {
    return t(
      'Bu turdagi faylni yuborib bo‘lmaydi.',
      'This type of file can’t be sent.',
    );
  }
  return t(
    'Kutilmagan xatolik yuz berdi. Qayta urinib ko‘ring.',
    'Something went wrong. Please try again.',
  );
}

bool isNetworkError(Object error) {
  if (error is TimeoutException) return true;
  final text = error.toString().toLowerCase();
  return text.contains('socketexception') ||
      text.contains('clientexception') ||
      text.contains('failed host lookup') ||
      text.contains('network is unreachable') ||
      text.contains('connection refused') ||
      text.contains('connection closed') ||
      text.contains('connection reset') ||
      text.contains('handshakeexception') ||
      text.contains('authretryablefetch');
}

/// Supabase Auth answers in English; this is what the person reads instead.
String authErrorMessage(String message, {String languageCode = 'uz'}) {
  String t(String uz, String en) => trForLanguage(languageCode, uz: uz, en: en);
  final normalized = message.toLowerCase();

  if (normalized.contains('redirect') &&
      (normalized.contains('not allowed') ||
          normalized.contains('allow list'))) {
    return t(
      'Email orqali kirish havolasi hali sozlanmagan. Parol bilan kiring.',
      'Email links are not set up yet. Sign in with your password.',
    );
  }
  if (normalized.contains('invalid login credentials')) {
    return t('Email yoki parol noto‘g‘ri.', 'Wrong email or password.');
  }
  if (normalized.contains('email not confirmed')) {
    return t(
      'Avval emailingizga yuborilgan havola orqali manzilni tasdiqlang.',
      'Confirm your address first with the link we emailed you.',
    );
  }
  if (normalized.contains('already registered') ||
      normalized.contains('already exists')) {
    return t(
      'Bu email bilan akkaunt mavjud. Kirish bo‘limidan urinib ko‘ring.',
      'This email already has an account. Try signing in.',
    );
  }
  // Supabase's own mail service writes only to the project's team. It says
  // "Email address "…" cannot be used as it is not authorized".
  if (normalized.contains('not authorized') && normalized.contains('email')) {
    return t(
      'Bu manzilga hozircha xat yubora olmaymiz. Hisobingiz boshqa telefonda '
          'ochiq bo‘lsa, parolni u yerda Sozlamalardan o‘zgartiring.',
      'We can’t send mail to this address yet. If you are still signed in on '
          'another phone, change the password there in Settings.',
    );
  }
  if (normalized.contains('reauthentication')) {
    return t(
      'Avval hisobdan chiqib, qayta kiring. Keyin parolni o‘zgartiring.',
      'Sign out and in again first. Then change the password.',
    );
  }
  if (normalized.contains('invalid email') ||
      normalized.contains('validate email')) {
    return t(
      'Email manzili noto‘g‘ri. Iltimos, qayta tekshiring.',
      'The email address looks wrong. Please check it.',
    );
  }
  if (normalized.contains('rate limit') ||
      normalized.contains('too many') ||
      normalized.contains('for security purposes')) {
    return t(
      'Juda ko‘p urinish bo‘ldi. Bir ozdan keyin qayta urinib ko‘ring.',
      'Too many attempts. Please wait a little and try again.',
    );
  }
  if (normalized.contains('should be different')) {
    return t(
      'Yangi parol avvalgisidan farq qilsin.',
      'The new password must differ from the old one.',
    );
  }
  if (normalized.contains('password') &&
      (normalized.contains('weak') || normalized.contains('least'))) {
    return t(
      'Parol kuchsiz. Uzunroq va murakkabroq parol tanlang.',
      'The password is too weak. Choose a longer, harder one.',
    );
  }
  if (normalized.contains('expired') || normalized.contains('session')) {
    return t(
      'Havola yoki sessiya muddati tugagan. Qaytadan urinib ko‘ring.',
      'The link or session has expired. Please try again.',
    );
  }
  return t(
    'Kutilmagan xatolik yuz berdi. Qayta urinib ko‘ring.',
    'Something went wrong. Please try again.',
  );
}
