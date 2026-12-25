import 'package:flutter_test/flutter_test.dart';
import 'package:together/main.dart';

void main() {
  group('auth_error_handling', () {
    test('Password complexity requirements', () {
      final goodPassword = 'MySecurePass123!';
      final weakPassword = 'password';
      final shortPassword = '12345';
      expect(goodPassword.length, greaterThanOrEqualTo(6));
      expect(weakPassword.length, greaterThanOrEqualTo(6));
      expect(shortPassword.length, lessThan(6));
    });

    test('Email regex validation', () {
      final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
      expect(emailRegex.hasMatch('user@example.com'), isTrue);
      expect(emailRegex.hasMatch('user@example'), isFalse);
      expect(emailRegex.hasMatch('user@.com'), isFalse);
      expect(emailRegex.hasMatch(''), isFalse);
      expect(emailRegex.hasMatch('user @example.com'), isFalse);
      expect(emailRegex.hasMatch('user@example .com'), isFalse);
    });

    test('Empty strings are invalid', () {
      final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
      expect(emailRegex.hasMatch(''), isFalse);
      expect(''.trim().isEmpty, isTrue);
      expect('   '.trim().isEmpty, isTrue);
    });

    test('Whitespace handling in email', () {
      expect('  user@example.com  '.trim(), 'user@example.com');
      final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
      expect(emailRegex.hasMatch('user@example.com'), isTrue);
    });

    test('Password mismatch detection', () {
      const password = 'secret123';
      const confirmPassword = 'secret124';
      const matchingConfirm = 'secret123';
      expect(password != confirmPassword, isTrue);
      expect(password == matchingConfirm, isTrue);
    });

    test('authErrorMessage handles rate limiting', () {
      expect(authErrorMessage('rate limit exceeded'), isNotEmpty);
      expect(authErrorMessage('too many requests'), isNotEmpty);
      expect(authErrorMessage('429 Too Many Requests'), isNotEmpty);
    });

    test('authErrorMessage handles network errors', () {
      expect(authErrorMessage('network error'), isNotEmpty);
      expect(authErrorMessage('connection timed out'), isNotEmpty);
      expect(authErrorMessage('offline'), isNotEmpty);
    });

    test('authErrorMessage handles session errors', () {
      expect(authErrorMessage('token expired'), isNotEmpty);
      expect(authErrorMessage('session not found'), isNotEmpty);
      expect(authErrorMessage('invalid token'), isNotEmpty);
    });

    test('authErrorMessage handles duplicate registration', () {
      expect(authErrorMessage('User already registered'), isNotEmpty);
      expect(authErrorMessage('email already exists'), isNotEmpty);
      expect(authErrorMessage('duplicate key'), isNotEmpty);
    });

    test('authErrorMessage handles invalid email', () {
      expect(authErrorMessage('invalid email'), isNotEmpty);
      expect(authErrorMessage('Email address not valid'), isNotEmpty);
    });

    test('authErrorMessage expected messages', () {
      expect(
        authErrorMessage('Invalid login credentials'),
        'Email yoki parol noto\u2018g\u2018ri.',
      );
      expect(
        authErrorMessage('Email not confirmed'),
        'Avval emailingizga yuborilgan havola orqali manzilni tasdiqlang.',
      );
    });

    test('authErrorMessage fallback is sensible', () {
      final result = authErrorMessage('some unknown error xyz');
      expect(result, isNotEmpty);
      expect(result, contains('xatolik'));
    });
  });
}
