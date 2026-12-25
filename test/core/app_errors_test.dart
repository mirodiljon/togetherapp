import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:together/core/app_errors.dart';
import 'package:together/core/locale_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('internal details never reach the screen', () {
    final errors = <Object>[
      const PostgrestException(
        message: 'new row violates row-level security policy for "messages"',
        code: '42501',
      ),
      const StorageException('Bucket couple-media: jwt malformed'),
      StateError('Null check operator used on a null value'),
      Exception('https://project.supabase.co/rest/v1/profiles'),
    ];
    for (final error in errors) {
      for (final language in ['uz', 'en']) {
        final text = friendlyErrorFor(language, error).toLowerCase();
        for (final secret in [
          'row-level',
          'policy',
          'bucket',
          'jwt',
          'null',
          'supabase',
          '42501',
        ]) {
          expect(text, isNot(contains(secret)));
        }
        expect(text, isNotEmpty);
      }
    }
  });

  test('no connection is recognised in all its shapes', () {
    for (final error in <Object>[
      TimeoutException('slow'),
      Exception('SocketException: Failed host lookup'),
      Exception('ClientException: Connection closed'),
    ]) {
      expect(isNetworkError(error), isTrue, reason: '$error');
      expect(friendlyErrorFor('en', error), contains('internet'));
    }
    expect(isNetworkError(StateError('other')), isFalse);
  });

  test('says what to do about a used-up code', () {
    const error = PostgrestException(
      message: 'Invitation code is invalid or expired',
    );
    expect(friendlyErrorFor('uz', error), contains('yangi kod'));
    expect(friendlyErrorFor('en', error), contains('new one'));
  });

  test('the chosen language is remembered, and can follow the phone', () async {
    SharedPreferences.setMockInitialValues({});
    final first = LocaleController();
    await first.initialize();
    expect(first.locale, isNull);
    await first.setLocale(LocaleController.supported.last);

    final next = LocaleController();
    await next.initialize();
    expect(next.locale?.languageCode, 'en');
    await next.setLocale(null);
    final last = LocaleController();
    await last.initialize();
    expect(last.locale, isNull);
  });
}
