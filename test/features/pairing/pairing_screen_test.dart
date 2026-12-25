import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/pairing/pairing_api.dart';
import 'package:together/features/pairing/pairing_screen.dart';

import '../../support/app.dart';

class FakePairingApi implements PairingApi {
  List<PairRequest> requests = [];
  SentRequestState state = SentRequestState.none;
  bool paired = false;
  bool failChecks = false;
  Object? sendError;
  Object? approveError;
  final List<String> sentCodes = [];
  final List<String> answers = [];
  int checks = 0;

  @override
  Future<String> createCode() async => 'K7M2QX';

  @override
  Future<void> sendRequest(String code) async {
    if (sendError != null) throw sendError!;
    sentCodes.add(code);
    state = SentRequestState.waiting;
  }

  @override
  Future<List<PairRequest>> incoming() async => requests;

  @override
  Future<SentRequestState> sent() async => state;

  @override
  Future<void> approve(String requestId) async {
    if (approveError != null) throw approveError!;
    answers.add('yes $requestId');
    paired = true;
  }

  @override
  Future<void> reject(String requestId) async {
    answers.add('no $requestId');
    requests = [];
  }

  @override
  Future<bool> isPaired() async {
    checks++;
    if (failChecks) throw StateError('no network');
    return paired;
  }
}

void main() {
  late FakePairingApi api;
  Object? result;

  setUp(() {
    api = FakePairingApi();
    result = null;
  });

  Future<void> open(WidgetTester tester, {double textScale = 1}) async {
    useSmallPhone(tester, textScale: textScale);
    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Navigator.of(context)
                .push<bool>(
                  MaterialPageRoute(builder: (_) => PairingScreen(api: api)),
                ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  Future<void> tapText(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  group('the code in the server answer', () {
    test('is found in a list of rows, a row and plain text', () {
      expect(
        parseInviteCode([
          {'code': 'K7M2QX', 'expires_at': '2026-12-25'},
        ]),
        'K7M2QX',
      );
      expect(parseInviteCode({'code': 'K7M2QX'}), 'K7M2QX');
      expect(parseInviteCode('K7M2QX'), 'K7M2QX');
    });

    test('nothing is not a code', () {
      expect(parseInviteCode(null), isNull);
      expect(parseInviteCode(const []), isNull);
      expect(parseInviteCode(const {'code': ' '}), isNull);
    });
  });

  test('typing and pasting a code tidies it', () {
    String typed(String text) => PairCodeFormatter()
        .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text))
        .text;
    expect(typed('k7m-2qx'), 'K7M2QX');
    expect(typed(' K7M2QX extra'), 'K7M2QX');
  });

  testWidgets('shows the code that was made', (tester) async {
    await open(tester);
    await tapText(tester, 'Kod yaratish');
    expect(find.textContaining('K7M2QX'), findsWidgets);
    await close(tester);
  });

  testWidgets('a short code is caught before it is sent', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(EditableText), 'abc');
    await tapText(tester, 'So‘rov yuborish');
    expect(find.text('Kod 6 ta belgidan iborat.'), findsOneWidget);
    expect(api.sentCodes, isEmpty);
    await close(tester);
  });

  testWidgets('a sent request waits for the other person', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(EditableText), 'k7m2qx');
    await tapText(tester, 'So‘rov yuborish');
    expect(api.sentCodes, ['K7M2QX']);
    expect(find.text('So‘rovingiz yuborilgan'), findsOneWidget);
    expect(find.text('So‘rov yuborish'), findsNothing);
    await close(tester);
  });

  testWidgets('a refused code shows a reason, never the raw error', (
    tester,
  ) async {
    api.sendError = StateError('PGRST-internal-detail');
    await open(tester);
    await tester.enterText(find.byType(EditableText), 'K7M2QX');
    await tapText(tester, 'So‘rov yuborish');
    expect(find.textContaining('PGRST'), findsNothing);
    expect(find.text('So‘rovingiz yuborilgan'), findsNothing);
    await close(tester);
  });

  testWidgets('nobody is connected without this person agreeing', (
    tester,
  ) async {
    await open(tester);
    api.requests = [const PairRequest(id: 'r1', name: 'Laylo')];
    await tester.pump(PairingScreen.pollInterval);
    await tester.pumpAndSettle();
    expect(find.textContaining('Laylo'), findsWidgets);
    expect(api.answers, isEmpty);

    await tapText(tester, 'Qabul qilish');
    expect(api.answers, ['yes r1']);
    expect(result, isTrue);
    await close(tester);
  });

  testWidgets('saying no removes the request and stays here', (tester) async {
    api.requests = [const PairRequest(id: 'r1', name: 'Begona')];
    await open(tester);
    await tapText(tester, 'Rad etish');
    expect(api.answers, ['no r1']);
    expect(find.textContaining('Begona'), findsNothing);
    expect(result, isNull);
    await close(tester);
  });

  testWidgets('the one who sent the request is taken along too', (
    tester,
  ) async {
    api.state = SentRequestState.waiting;
    await open(tester);
    api.paired = true;
    await tester.pump(PairingScreen.pollInterval);
    await tester.pumpAndSettle();
    expect(result, isTrue);
    await close(tester);
  });

  testWidgets('an old rejection is no news, a fresh one is', (tester) async {
    api.state = SentRequestState.rejected;
    await open(tester);
    expect(find.text('So‘rov qabul qilinmadi'), findsNothing);

    await tester.enterText(find.byType(EditableText), 'K7M2QX');
    await tapText(tester, 'So‘rov yuborish');
    api.state = SentRequestState.rejected;
    await tester.pump(PairingScreen.pollInterval);
    await tester.pumpAndSettle();
    expect(find.text('So‘rov qabul qilinmadi'), findsOneWidget);
    await close(tester);
  });

  testWidgets('stops asking the server while the app is in the background', (
    tester,
  ) async {
    await open(tester);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final before = api.checks;
    await tester.pump(const Duration(minutes: 1));
    expect(api.checks, before);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(api.checks, greaterThan(before));
    await close(tester);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    api.requests = [
      const PairRequest(id: 'r1', name: 'Juda uzun ismli odam Abdurahmonov'),
    ];
    await open(tester, textScale: 1.6);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
