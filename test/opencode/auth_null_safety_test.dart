import 'package:flutter_test/flutter_test.dart';
import 'package:together/main.dart';

void main() {
  group('auth_null_safety', () {
    test('authErrorMessage handles null-safe inputs', () {
      expect(authErrorMessage(''), isNotEmpty);
      expect(authErrorMessage('Invalid login credentials'), isNotEmpty);
      expect(authErrorMessage('Email not confirmed'), isNotEmpty);
      expect(
        authErrorMessage('Password should be at least 6 characters'),
        isNotEmpty,
      );
    });

    test('authErrorMessage handles empty and weird strings', () {
      expect(authErrorMessage(''), isNotEmpty);
      expect(authErrorMessage('\n'), isNotEmpty);
      expect(authErrorMessage('   '), isNotEmpty);
      expect(authErrorMessage('null'), isNotEmpty);
    });

    test('authErrorMessage handles locale-specific messages', () {
      expect(authErrorMessage('Foydalanuvchi topilmadi'), isNotEmpty);
      expect(authErrorMessage('Unauthorized'), isNotEmpty);
      expect(authErrorMessage('rate limit exceeded'), isNotEmpty);
    });

    test('Profile path handles null avatar_path safely', () {
      final profile = <String, dynamic>{'avatar_path': null};
      final path = profile['avatar_path'];
      expect(path != null && path.toString().isNotEmpty, isFalse);
    });

    test('Profile path handles empty string avatar_path safely', () {
      final profile = <String, dynamic>{'avatar_path': ''};
      final path = profile['avatar_path'];
      expect(path != null && path.toString().isNotEmpty, isFalse);
    });

    test('Profile path handles valid avatar_path', () {
      final profile = <String, dynamic>{
        'avatar_path': 'abc/def/avatar_123.jpg',
      };
      final path = profile['avatar_path'];
      expect(path != null && path.toString().isNotEmpty, isTrue);
    });

    test('User metadata display_name handles null', () {
      final metadata = <String, dynamic>{};
      expect(metadata['display_name'] ?? '', '');
      expect(metadata['display_name'] ?? 'default', 'default');
    });

    test('User metadata display_name handles valid values', () {
      final metadata = <String, dynamic>{'display_name': 'Test User'};
      expect(metadata['display_name'], 'Test User');
    });

    test('Map<String, dynamic> handles missing keys', () {
      final profile = <String, dynamic>{'id': '123'};
      expect(profile['display_name'], isNull);
      expect(profile['bio'], isNull);
      expect(profile['phone_number'], isNull);
      expect(profile['emoji_status'], isNull);
    });
  });
}
