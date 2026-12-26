import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One call the app made, as the server got it.
typedef Call = ({
  String method,
  String path,
  Map<String, String> query,
  String body,
});

/// A small stand-in for the hosted server on this computer. It answers the
/// way PostgREST and Storage do, so the real client code runs in the test.
class FakeServer {
  FakeServer._(this._server) {
    _server.listen(_answer);
  }

  static Future<FakeServer> start() async {
    final server = FakeServer._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(() => server._server.close(force: true));
    return server;
  }

  static const me = '11111111-1111-4111-8111-111111111111';
  static const couple = '22222222-2222-4222-8222-222222222222';

  final HttpServer _server;
  final List<Call> calls = [];

  /// Files by `<bucket>/<path>`, with the type each was sent as.
  final Map<String, String> files = {};

  /// The rows of each table.
  final Map<String, List<Map<String, dynamic>>> rows = {};

  /// Called before an answer; what it returns is sent instead.
  ({int status, Map<String, dynamic> body})? Function(Call call)? refuse;

  /// Stands in for a function of the database. Null: the usual empty answer.
  ({int status, Object? body})? Function(Call call)? answer;

  /// The work is done, but the connection drops before the answer.
  bool Function(Call call)? loseAnswer;

  Future<SupabaseClient> signedIn() async {
    final client = SupabaseClient(
      'http://${_server.address.address}:${_server.port}',
      'publishable',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    String part(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    final expires =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
        1000;
    await client.auth.recoverSession(
      jsonEncode({
        'access_token':
            '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
            '${part({'sub': me, 'exp': expires})}.c2ln',
        'token_type': 'bearer',
        'expires_in': 3600,
        'refresh_token': 'refresh',
        'user': {
          'id': me,
          'aud': 'authenticated',
          'created_at': '2026-01-01T00:00:00Z',
          'app_metadata': <String, dynamic>{},
          'user_metadata': <String, dynamic>{},
        },
      }),
    );
    return client;
  }

  Future<void> _answer(HttpRequest request) async {
    try {
      await _handle(request);
    } catch (error) {
      // A mistake in this stand-in has to fail the test, not hang it.
      request.response.statusCode = 599;
      await request.response.close();
      rethrow;
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final bytes = await request.fold<List<int>>(
      [],
      (all, part) => all..addAll(part),
    );
    final call = (
      method: request.method,
      path: request.uri.path,
      query: request.uri.queryParameters,
      body: latin1.decode(bytes),
    );
    calls.add(call);
    final response = request.response;
    final refused = refuse?.call(call);
    if (refused != null) {
      response
        ..statusCode = refused.status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(refused.body));
      return response.close();
    }
    final own = answer?.call(call);
    final (status, body) = own != null
        ? (own.status, own.body)
        : call.path.startsWith('/storage/v1/')
        ? _storage(call)
        : _rest(call, request.headers.value('accept') ?? '');
    if (loseAnswer?.call(call) ?? false) {
      (await response.detachSocket(writeHeaders: false)).destroy();
      return;
    }
    response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await response.close();
  }

  (int, Object?) _storage(Call call) {
    final rest = Uri.decodeComponent(
      call.path.substring('/storage/v1/object/'.length),
    );
    if (rest.startsWith('sign/')) {
      return (200, {'signedURL': '/object/$rest?token=t'});
    }
    if (rest.startsWith('list/')) {
      final folder = '${rest.substring(5)}/${jsonDecode(call.body)['prefix']}/';
      return (
        200,
        [
          for (final path in files.keys)
            if (path.startsWith(folder))
              {'name': path.substring(folder.length)},
        ],
      );
    }
    if (call.method == 'DELETE') {
      final gone = (jsonDecode(call.body)['prefixes'] as List)
          .where((path) => files.remove('$rest/$path') != null)
          .toList();
      return (
        200,
        [
          for (final path in gone) {'name': path},
        ],
      );
    }
    if (files.containsKey(rest)) {
      return (
        400,
        {
          'statusCode': '409',
          'error': 'Duplicate',
          'message': 'The resource already exists',
        },
      );
    }
    files[rest] =
        RegExp(
          r'content-type: ((?:image|audio)/\S+)',
          caseSensitive: false,
        ).firstMatch(call.body)?.group(1) ??
        '';
    return (200, {'Key': rest, 'Id': 'id'});
  }

  (int, Object?) _rest(Call call, String accept) {
    if (call.path.contains('/rpc/')) return (200, null);
    final table = rows[call.path.split('/').last] ??= [];
    bool matches(Map<String, dynamic> row) => call.query.entries
        .where((filter) => filter.value.startsWith('eq.'))
        .every((filter) => '${row[filter.key]}' == filter.value.substring(3));
    switch (call.method) {
      case 'POST':
        final row = {
          'id': '${table.length + 1}',
          ...jsonDecode(utf8.decode(latin1.encode(call.body)))
              as Map<String, dynamic>,
        };
        table.add(row);
        return (201, accept.contains('object') ? row : [row]);
      case 'PATCH':
        final changes = jsonDecode(
          utf8.decode(latin1.encode(call.body)),
        ) as Map<String, dynamic>;
        final hit = table.where(matches).toList();
        for (final row in hit) {
          row.addAll(changes);
        }
        return (200, hit);
      case 'DELETE':
        final hit = table.where(matches).toList();
        table.removeWhere(matches);
        return (200, hit);
      default:
        return (200, table.where(matches).toList());
    }
  }
}
