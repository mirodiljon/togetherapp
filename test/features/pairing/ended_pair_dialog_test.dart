import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/widgets/empty_state_widget.dart';
import 'package:together/features/pairing/ended_pair.dart';

import '../../support/app.dart';

void main() {
  group('the question', () {
    late int asked;
    late Object? failure;
    late bool? result;

    Future<void> open(
      WidgetTester tester,
      EndedPair ended, {
      double textScale = 1,
      String language = 'uz',
    }) async {
      asked = 0;
      failure = null;
      result = null;
      useSmallPhone(tester, textScale: textScale);
      await tester.pumpWidget(
        testApp(
          language: language,
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await askToLeaveEndedPair(
                context,
                ended,
                onLeave: () async {
                  asked++;
                  if (failure != null) throw failure!;
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    const two = EndedPair(
      partnerLeft: false,
      files: [
        (bucket: 'memories', name: 'a'),
        (bucket: 'chat-attachments', name: 'b'),
      ],
    );

    testWidgets('"not now" deletes nothing', (tester) async {
      await open(tester, two);
      expect(find.textContaining('2 ta rasm va ovozli xabar'), findsOneWidget);
      expect(find.textContaining('juftingiz ham yopganda'), findsOneWidget);
      await tester.tap(find.text('Hozircha qolsin'));
      await tester.pumpAndSettle();
      expect(asked, 0);
      expect(result, isFalse);
    });

    testWidgets('a failure stays on screen and can be tried again', (
      tester,
    ) async {
      await open(tester, two);
      failure = StateError('Files of the ended pair are still stored.');
      await tester.tap(find.text('Yopish'));
      await tester.pumpAndSettle();
      expect(find.textContaining('o‘chmay qoldi'), findsOneWidget);
      expect(result, isNull);

      failure = null;
      await tester.tap(find.text('Yopish'));
      await tester.pumpAndSettle();
      expect(asked, 2);
      expect(result, isTrue);
    });

    testWidgets('says that all is deleted now when the partner has left', (
      tester,
    ) async {
      await open(
        tester,
        const EndedPair(partnerLeft: true, files: []),
        textScale: 1.5,
      );
      expect(find.textContaining('hoziroq o‘chadi'), findsOneWidget);
      expect(find.textContaining('ta rasm'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fits in English with large text', (tester) async {
      await open(tester, two, textScale: 1.5, language: 'en');
      expect(find.text('Close the old pair?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the card says that the pair has ended', (tester) async {
      var pressed = 0;
      useSmallPhone(tester, textScale: 1.3);
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: UnpairedEmptyState(
                onPair: () => pressed++,
                pairEnded: true,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Juftlik uzilgan'), findsOneWidget);
      await tester.ensureVisible(find.text('Eskisini yopish'));
      await tester.tap(find.text('Eskisini yopish'));
      expect(pressed, 1);
    });
  });
}
