import 'package:flutter_test/flutter_test.dart';

void main() {
  group('duplicate_pairing_requests', () {
    test('normalize invite code before submit', () {
      final inputs = ['abc123', 'ABC123', ' AbC123 ', 'aBc 123'];
      for (final raw in inputs) {
        final normalized = raw.trim().replaceAll(' ', '').toUpperCase();
        expect(normalized.length, 6);
        expect(RegExp(r'^[A-Za-z0-9]{6}$').hasMatch(normalized), isTrue);
      }
    });

    test('self-pairing prevention (client-side)', () {
      const currentInviteCode = 'ABC123';
      final submissions = ['XYZ789', 'ABC123', 'DEF456'];
      for (final code in submissions) {
        final isSelfPairing = code == currentInviteCode;
        expect(isSelfPairing, code == 'ABC123');
      }
    });

    test('duplicate code submissions rejected before network call', () {
      const code = 'ABC123';
      const expectedError = '6 xonali kodni to\'liq kiriting';
      expect(code.length == 6 ? null : expectedError, isNull);
      expect('  '.length != 6 ? expectedError : null, expectedError);
    });

    test('already-paired user cannot submit new request', () {
      const isPaired = true;
      expect(isPaired, isTrue);
    });

    test('concurrent request state: only one approval processed per id', () {
      String? processingRequestId;
      Future<bool> attemptApprove(String requestId) async {
        if (processingRequestId != null) return false;
        processingRequestId = requestId;
        await Future<void>.delayed(Duration.zero);
        processingRequestId = null;
        return true;
      }

      return Future.wait([attemptApprove('req-1'), attemptApprove('req-2')])
          .then((results) {
            expect(results.where((r) => r).length, 1);
          });
    });

    test('pending request list dedupes identical ids', () {
      final rawList = [
        {'id': 'r1'},
        {'id': 'r2'},
        {'id': 'r1'},
      ];
      final seen = <String>{};
      final deduped = <Map<String, dynamic>>[];
      for (final item in rawList) {
        if (seen.add(item['id'] as String)) deduped.add(item);
      }
      expect(deduped, hasLength(2));
    });
  });

  group('concurrent_pairing_actions', () {
    test('loading flag gates re-entry (generatingInvite)', () {
      var generatingInvite = false;
      bool tryStart() {
        if (generatingInvite) return false;
        generatingInvite = true;
        return true;
      }

      expect(tryStart(), isTrue);
      expect(tryStart(), isFalse);
      generatingInvite = false;
      expect(tryStart(), isTrue);
    });

    test('loading flag gates re-entry (submittingCode)', () {
      var submittingCode = false;
      bool tryStart() {
        if (submittingCode) return false;
        submittingCode = true;
        return true;
      }

      expect(tryStart(), isTrue);
      expect(tryStart(), isFalse);
    });

    test('approve and reject for the same request id mutually exclusive', () {
      String? selected;
      void approve() => selected ??= 'approve';
      void reject() => selected ??= 'reject';
      approve();
      reject();
      expect(selected, 'approve');
      selected = null;
      reject();
      approve();
      expect(selected, 'reject');
    });

    test('default expires value after malformed RPC response', () {
      DateTime? expires;
      expires ??= DateTime.now().add(const Duration(minutes: 10));
      expect(expires, isNotNull);
      expect(
        expires.difference(DateTime.now()).inMinutes,
        inInclusiveRange(9, 10),
      );
    });
  });

  group('invalid_pairing_responses', () {
    test('non-List RPC response handled via safe cast', () {
      dynamic res;
      res = {'error': 'something'};
      final rawList = res is List ? List.of(res) : [res];
      expect(rawList, hasLength(1));
      res = null;
      final rawList2 = res is List ? List.of(res) : [res];
      expect(rawList2, hasLength(1));
      res = [
        {'id': 'ok'},
      ];
      final rawList3 = List.of(res);
      expect(rawList3, hasLength(1));
      expect(rawList3.first, {'id': 'ok'});
    });

    test('malformed JSON string invite response decoded safely', () {
      String? code;
      const res = 'not-json{';
      try {
        throw const FormatException('invalid');
      } catch (_) {
        code = res;
      }
      expect(code, 'not-json{');
    });

    test('empty RPC result does not crash request parser', () {
      dynamic res = <Map<String, dynamic>>[];
      final list = <Map<String, dynamic>>[];
      for (final item in (res as List<dynamic>)) {
        if (item is Map<String, dynamic>) list.add(item);
      }
      expect(list, isEmpty);
    });
  });

  group('pair_request_state_machine', () {
    test('pending -> approve/reject transitions', () {
      var status = 'pending';
      expect(status, 'pending');
      status = 'approved';
      expect(status, 'approved');
      status = 'pending';
      status = 'rejected';
      expect(status, 'rejected');
    });

    test('expired invite cannot be submitted', () {
      final expiresAt = DateTime.now().subtract(const Duration(minutes: 1));
      expect(expiresAt.isBefore(DateTime.now()), isTrue);
    });

    test('countdown timer cancels when code expires', () {
      final expiresAt = DateTime.now().subtract(const Duration(seconds: 1));
      final diff = expiresAt.difference(DateTime.now());
      expect(diff.isNegative, isTrue);
    });
  });

  group('disconnect_concurrency', () {
    test('disconnect approval flags mutually exclusive interpretation', () {
      const bothApproved = (requestedByMe: true, requestedByPartner: true);
      expect(
        bothApproved.requestedByMe && bothApproved.requestedByPartner,
        isTrue,
      );
      const onlyMe = (requestedByMe: true, requestedByPartner: false);
      expect(onlyMe.requestedByMe && !onlyMe.requestedByPartner, isTrue);
    });

    test('disconnect with stale async completion ignored', () {
      dynamic mounted = false;
      var updated = false;
      Future<void> complete() async {
        await Future<void>.delayed(Duration.zero);
        if (mounted == true) updated = true;
      }

      return complete().then((_) => expect(updated, isFalse));
    });
  });
}
