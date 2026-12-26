import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/shell/session_controller.dart';

import '../../support/fake_server.dart';

void main() {
  group('leaving', () {
    const me = FakeServer.me;
    const couple = FakeServer.couple;
    late FakeServer server;
    late SessionController session;
    late bool tied;

    /// The server's own part, as the migration does it.
    void Function()? beforeAnswer;

    setUp(() async {
      server = await FakeServer.start();
      tied = true;
      beforeAnswer = null;
      server.rows['profiles'] = [
        {'id': me, 'display_name': 'Aziz'},
      ];
      server.files.addAll({
        for (var i = 0; i < 130; i++) 'memories/$couple/${me}_$i.jpg': '',
        'chat-attachments/$couple/${me}_500.m4a': '',
        'memories/$couple/partner_1.jpg': '',
      });
      Iterable<List<String>> mine() => server.files.keys
          .where((path) => path.contains('/${me}_'))
          .map((path) => path.split('/'));
      server.answer = (call) {
        if (call.path.endsWith('/get_my_ended_pair')) {
          return !tied
              ? (status: 200, body: null)
              : (
                  status: 200,
                  body: {
                    'partner_left': false,
                    'my_files': [
                      for (final parts in mine())
                        {
                          'bucket': parts.first,
                          'name': parts.skip(1).join('/'),
                        },
                    ],
                  },
                );
        }
        if (call.path.endsWith('/leave_ended_pair')) {
          beforeAnswer?.call();
          if (mine().isNotEmpty) {
            return (
              status: 400,
              body: {
                'code': '55000',
                'message': 'Files of the ended pair are still stored.',
              },
            );
          }
          tied = false;
          return (status: 200, body: true);
        }
        return null;
      };
      session = SessionController(SupabaseSessionApi(await server.signedIn()));
      addTearDown(session.dispose);
      await session.refresh();
    });

    test(
      'deletes only the own files, in small parts, and then leaves',
      () async {
        expect(session.isPaired, isFalse);
        expect(session.endedPair!.files, hasLength(131));

        await session.leaveEndedPair();

        expect(server.files.keys, ['memories/$couple/partner_1.jpg']);
        expect(server.calls.where((call) => call.method == 'DELETE').length, 3);
        expect(tied, isFalse);
        expect(session.endedPair, isNull);
      },
    );

    test('after a lost connection it carries on where it stopped', () async {
      var deletes = 0;
      server.loseAnswer = (call) => call.method == 'DELETE' && ++deletes == 1;
      await expectLater(session.leaveEndedPair(), throwsA(anything));
      expect(tied, isTrue);
      expect(session.endedPair, isNotNull);

      server.loseAnswer = null;
      await session.leaveEndedPair();
      expect(server.files.keys, ['memories/$couple/partner_1.jpg']);
      expect(session.endedPair, isNull);
    });

    test('is not finished while the server still has a file', () async {
      beforeAnswer = () => server.files['memories/$couple/${me}_900.jpg'] = '';
      await expectLater(session.leaveEndedPair(), throwsA(anything));
      expect(tied, isTrue);
      expect(session.endedPair, isNotNull);
    });

    test('a server without this step shows the usual way to pair', () async {
      server.answer = (call) => call.path.endsWith('/get_my_ended_pair')
          ? (status: 404, body: {'code': 'PGRST202', 'message': 'not found'})
          : null;
      expect(await session.refresh(), isTrue);
      expect(session.endedPair, isNull);
    });

    test('no answer about it does not keep the app from opening', () async {
      server.answer = (call) => call.path.endsWith('/get_my_ended_pair')
          ? (status: 500, body: {'message': 'try later'})
          : null;
      expect(await session.refresh(), isTrue);
      expect(session.userName, 'Aziz');
      // What was known before still counts.
      expect(session.endedPair, isNotNull);
    });
  });
}
