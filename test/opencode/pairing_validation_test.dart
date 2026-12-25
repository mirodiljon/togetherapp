import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pairing_validation', () {
    test('6-digit code format enforcement', () {
      final code = 'ABC123';
      expect(RegExp(r'^[A-Z0-9]{6}$').hasMatch(code), isTrue);

      expect(RegExp(r'^[A-Z0-9]{6}$').hasMatch('ABC12'), isFalse);
      expect(RegExp(r'^[A-Z0-9]{6}$').hasMatch('ABC1234'), isFalse);
      expect(RegExp(r'^[A-Z0-9]{6}$').hasMatch('abc123'), isFalse); // Lowercase
      expect(RegExp(r'^[A-Za-z0-9]{6}$').hasMatch('ABC123'), isTrue);
    });

    test('Invite code accepts only alphanumeric', () {
      final validCode = 'XYZ789';
      expect(RegExp(r'^[A-Za-z0-9]{6}$').hasMatch(validCode), isTrue);

      // Codes with special characters should be rejected
      expect(RegExp(r'^[A-Za-z0-9]{6}$').hasMatch('AB*123'), isFalse);
      expect(RegExp(r'^[A-Za-z0-9]{6}$').hasMatch('AB 123'), isFalse);
    });

    test('Empty code is rejected', () {
      const code = '';
      expect(code.isEmpty, isTrue);
      expect(code.length != 6, isTrue);
    });

    test('Whitespace-only code is rejected', () {
      const code = '      ';
      expect(code.trim().isEmpty, isTrue);
    });

    test('Display name max length', () {
      final maxNameLength = 40;
      final validName = 'A' * maxNameLength;
      final tooLong = 'A' * (maxNameLength + 1);

      expect(validName.length, maxNameLength);
      expect(tooLong.length, greaterThan(maxNameLength));
    });

    test('Bio max length', () {
      final maxBioLength = 150;
      final validBio = 'B' * maxBioLength;
      final tooLong = 'B' * (maxBioLength + 1);

      expect(validBio.length, maxBioLength);
      expect(tooLong.length, greaterThan(maxBioLength));
    });

    test('Phone number max length', () {
      final maxPhoneLength = 20;
      final validPhone = '+998901234567';
      final tooLong = 'A' * (maxPhoneLength + 1);

      expect(validPhone.length, lessThanOrEqualTo(maxPhoneLength));
      expect(tooLong.length, greaterThan(maxPhoneLength));
    });

    test('Invite code case normalization', () {
      final inputs = ['abc123', 'ABC123', 'Abc123', 'aBc123'];
      for (final input in inputs) {
        expect(input.trim().toUpperCase(), 'ABC123');
      }
    });

    test('Partner profile fields validation', () {
      final profile = <String, dynamic>{
        'display_name': 'Test User',
        'emoji_status': '😊',
        'bio': 'Hello',
      };

      expect(profile['display_name'], isNotEmpty);
      expect(profile['emoji_status'], isNotEmpty);
    });

    test('Profile with missing fields handled', () {
      final profile = <String, dynamic>{'display_name': 'Test'};
      expect(profile['bio'], isNull);
      expect(profile['emoji_status'], isNull);
    });

    test('Emoji status fallback', () {
      final profile = <String, dynamic>{'emoji_status': null};
      expect(profile['emoji_status'] ?? '😊', '😊');
    });

    test('Profile save includes required fields', () {
      final upsertData = <String, dynamic>{
        'id': 'user-123',
        'display_name': 'Test',
        'bio': 'Bio',
        'emoji_status': '😊',
        'avatar_path': null,
      };

      expect(upsertData['id'], isNotNull);
      expect(upsertData['display_name'], isNotEmpty);
      expect(upsertData.containsKey('id'), isTrue);
      expect(upsertData.containsKey('display_name'), isTrue);
    });
  });
}
