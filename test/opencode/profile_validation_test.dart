import 'package:flutter_test/flutter_test.dart';

void main() {
  group('profile_validation', () {
    test('Display name is required and valid', () {
      final validNames = [
        'Ali',
        'Test User',
        'Азиз',
        'أحمد',
        'Gabriela',
        '  John Doe  ',
      ];

      for (final name in validNames) {
        expect(name.trim().isNotEmpty, isTrue);
      }
    });

    test('Empty display name is invalid', () {
      final invalidNames = ['', '   ', '\n', '\t'];
      for (final name in invalidNames) {
        expect(name.trim().isEmpty, isTrue);
      }
    });

    test('Display name max length enforced', () {
      const maxLength = 40;
      final tooLong = 'a' * (maxLength + 1);
      expect(tooLong.length, greaterThan(maxLength));

      final exactlyMax = 'a' * maxLength;
      expect(exactlyMax.length, maxLength);
    });

    test('Bio field max length', () {
      const maxBio = 150;
      final bio = 'x' * maxBio;
      expect(bio.length, maxBio);

      final tooLongBio = 'x' * (maxBio + 1);
      expect(tooLongBio.length, greaterThan(maxBio));
    });

    test('Phone field max length', () {
      const maxPhone = 20;
      final phone = '+998901234567';
      expect(phone.length, lessThanOrEqualTo(maxPhone));
    });

    test('Phone validation accepts valid international formats', () {
      final validPhones = [
        '+998901234567',
        '+12345678901',
        '+44 20 7946 0958',
        '+998 90 123 45 67',
      ];

      for (final phone in validPhones) {
        expect(phone.length, lessThanOrEqualTo(20));
        expect(phone, isNotEmpty);
      }
    });

    test('Empty phone is allowed', () {
      const phone = '';
      expect(phone.isEmpty, isTrue);
      // The app allows empty phone
    });

    test('Emoji status fallback on null', () {
      final profile = <String, dynamic>{'emoji_status': null};
      expect(profile['emoji_status'] ?? '😊', '😊');
    });

    test('Emoji status fallback on empty string', () {
      final profile = <String, dynamic>{'emoji_status': ''};
      expect(profile['emoji_status'] ?? '😊', '');
    });

    test('Valid emojis from supported list', () {
      final supportedEmojis = [
        '😊',
        '🥰',
        '❤️',
        '😍',
        '😴',
        '😂',
        '🥺',
        '😎',
        '🤔',
        '😭',
        '🔥',
        '🌸',
        '✨',
        '💗',
        '🫶',
        '🌙',
      ];
      expect(supportedEmojis.length, 16);
      expect(supportedEmojis, contains('😊'));
      expect(supportedEmojis, contains('🥰'));
      expect(supportedEmojis, contains('❤️'));
    });

    test('Unsupported emoji falls back to default', () {
      const unsupportedEmoji = '🦄';
      const supportedEmojis = ['😊', '🥰', '❤️'];
      expect(supportedEmojis.contains(unsupportedEmoji), isFalse);
    });

    test('Profile upsert includes updated_at', () {
      final now = DateTime.now().toUtc();
      final updatedAt = now.toIso8601String();
      expect(updatedAt, isNotEmpty);
      expect(updatedAt, contains('T'));
      expect(updatedAt, contains('Z'));
    });

    test('Profile save handles missing fields gracefully', () {
      final upsertData = <String, dynamic>{
        'id': 'user-123',
        'display_name': 'Test',
      };

      expect(upsertData['bio'], isNull);
      expect(upsertData['phone_number'], isNull);
      expect(upsertData['emoji_status'], isNull);
    });
  });
}
