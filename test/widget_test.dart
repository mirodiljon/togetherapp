import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/location_screen.dart';
import 'package:together/main.dart';
import 'package:together/notes_screen.dart';
import 'package:together/welcome_screen.dart';

void main() {
  testWidgets('welcome screen presents the sign-in and registration actions', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WelcomeScreen(onCreateAccount: () {}, onLogIn: () {}),
      ),
    );

    expect(find.text('Together'), findsOneWidget);
    expect(find.text('Hisob yaratish'), findsOneWidget);
    expect(find.text('Kirish'), findsOneWidget);
  });

  test('auth errors explain common sign-up and sign-in failures', () {
    expect(
      authErrorMessage('Invalid login credentials'),
      'Email yoki parol noto‘g‘ri.',
    );
    expect(
      authErrorMessage('Email not confirmed'),
      'Avval emailingizga yuborilgan havola orqali manzilni tasdiqlang.',
    );
    expect(
      authErrorMessage('redirect URL is not allowed'),
      contains('together://login-callback'),
    );
    expect(
      authErrorMessage('Unexpected error'),
      'Kutilmagan xatolik yuz berdi. Qayta urinib ko‘ring.',
    );
  });

  test('notes retain their text, id, and creation time', () {
    final createdAt = DateTime.utc(2026, 11, 4, 17, 0);
    final note = NoteItem(
      id: 'note-1',
      text: 'Birgalikdagi reja',
      createdAt: createdAt,
    );

    expect(NoteItem.fromJson(note.toJson()).id, 'note-1');
    expect(NoteItem.fromJson(note.toJson()).text, 'Birgalikdagi reja');
    expect(NoteItem.fromJson(note.toJson()).createdAt, createdAt);
  });

  test('shared location freshness never labels old data as live', () {
    final now = DateTime.utc(2026, 11, 4, 17, 0);

    expect(
      isSharedLocationStale(
        now.subtract(const Duration(seconds: 30)),
        now: now,
      ),
      isFalse,
    );
    expect(
      isSharedLocationStale(now.subtract(const Duration(minutes: 3)), now: now),
      isTrue,
    );
  });

  test('shared location rows without coordinates are not mapped', () {
    final waiting = SharedLocation.tryParse({
      'user_id': 'user-1',
      'latitude': null,
      'longitude': null,
      'updated_at': '2026-11-04T17:00:00Z',
    });
    final invalid = SharedLocation.tryParse({
      'user_id': 'user-1',
      'latitude': 91,
      'longitude': 69,
      'updated_at': '2026-11-04T17:00:00Z',
    });

    expect(waiting?.point, isNull);
    expect(invalid, isNull);
  });
}
