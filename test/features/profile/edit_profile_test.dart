import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/photo_picker.dart';
import 'package:together/features/profile/together_v3_edit_profile.dart';

import '../../support/app.dart';

void main() {
  Future<List<Map<String, dynamic>>> open(
    WidgetTester tester, {
    Object? failure,
    NewPhoto? photo,
  }) async {
    final saved = <Map<String, dynamic>>[];
    useSmallPhone(tester);
    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => EditProfileV3Screen(
                  initialProfile: const {
                    'display_name': 'Aziz',
                    'bio': 'Tog‘ va musiqa',
                    'emoji_status': '😊',
                  },
                  currentAvatarUrl: null,
                  pickPhoto: (_, {required maxSize, required quality}) async =>
                      photo,
                  onSave: (changes, {photo}) async {
                    if (failure != null) throw failure;
                    saved.add({...changes, 'photo': ?photo?.name});
                  },
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return saved;
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<void> save(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text('Saqlash'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saqlash'));
    await tester.pumpAndSettle();
  }

  testWidgets('saves what was changed and goes back', (tester) async {
    final saved = await open(tester);

    await tester.enterText(field('Ism'), '  Azizbek ');
    await save(tester);

    expect(saved, [
      {
        'display_name': 'Azizbek',
        'bio': 'Tog‘ va musiqa',
        'phone_number': '',
        'emoji_status': '😊',
      },
    ]);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a new photo shows at once and is saved', (tester) async {
    final saved = await open(tester, photo: NewPhoto(tinyPhoto, 'yangi.png'));

    await tester.tap(find.text('Rasmni almashtirish'));
    await tester.pumpAndSettle();
    final shown = tester.widget<CircleAvatar>(find.byType(CircleAvatar).first);
    expect(shown.backgroundImage, isA<MemoryImage>());
    await save(tester);

    expect(saved.single['photo'], 'yangi.png');
  });

  testWidgets('does not save without a name', (tester) async {
    final saved = await open(tester);

    await tester.enterText(field('Ism'), '   ');
    await save(tester);

    expect(saved, isEmpty);
    expect(find.byType(EditProfileV3Screen), findsOneWidget);
  });

  testWidgets('stays open with the text when saving fails', (tester) async {
    await open(tester, failure: Exception('no network'));

    await tester.enterText(field('Ism'), 'Azizbek');
    await save(tester);

    expect(find.byType(EditProfileV3Screen), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('asks before unsaved changes are lost', (tester) async {
    await open(tester);
    await tester.enterText(field('Ism'), 'Azizbek');
    await tester.pumpAndSettle();

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('O‘zgarishlar saqlanmasinmi?'), findsOneWidget);

    await tester.tap(find.text('Qolish'));
    await tester.pumpAndSettle();
    expect(find.byType(EditProfileV3Screen), findsOneWidget);
  });
}
