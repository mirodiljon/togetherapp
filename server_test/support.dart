import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:together/features/auth/auth_screen.dart';
import 'package:together/features/pairing/pairing_api.dart';
import 'package:together/features/shell/session_controller.dart';

// The addresses and the public test key `supabase start` prints. They are the
// same on every computer and open nothing outside it.
const serverUrl = String.fromEnvironment(
  'SERVER_URL',
  defaultValue: 'http://127.0.0.1:54321',
);
const serverKey = String.fromEnvironment(
  'SERVER_KEY',
  defaultValue: 'sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH',
);
const mailUrl = String.fromEnvironment(
  'MAIL_URL',
  defaultValue: 'http://127.0.0.1:54324',
);

/// These tests make and delete accounts, so they only ever touch a server on
/// this computer.
void refuseRealServers() {
  final host = Uri.parse(serverUrl).host;
  if (host != '127.0.0.1' && host != 'localhost') {
    throw StateError('The server tests run only against this computer.');
  }
}

class _MemoryStorage extends GotrueAsyncStorage {
  final _values = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => _values[key];

  @override
  Future<void> setItem({required String key, required String value}) async =>
      _values[key] = value;

  @override
  Future<void> removeItem({required String key}) async => _values.remove(key);
}

/// One person with their own phone.
class Person {
  Person(this.name)
    : email = '${name.toLowerCase()}.${_run++}.$_start@example.com';

  static final _start = DateTime.now().millisecondsSinceEpoch;
  static var _run = 0;

  final String name;
  final String email;
  String password = 'juda-uzun-parol-1';

  // As `Supabase.initialize` makes it in the app.
  final client = SupabaseClient(
    serverUrl,
    serverKey,
    authOptions: AuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      pkceAsyncStorage: _MemoryStorage(),
    ),
  );

  late final auth = SupabaseAuthApi(client);
  late final session = SupabaseSessionApi(client);
  late final pairing = SupabasePairingApi(client);

  String get id => client.auth.currentUser!.id;

  /// Registers and opens the link from the mail, as the phone would.
  Future<void> join() async {
    final signedIn = await auth.signUp(name, email, password);
    expect(signedIn, isFalse, reason: 'the address has to be confirmed first');
    await client.auth.getSessionFromUrl(await openMailLink(email));
    expect(client.auth.currentUser?.email, email);
  }

  Future<void> leave() async {
    await client.removeAllChannels();
    await client.dispose();
  }
}

/// Waits for the newest mail to [address], opens its link and returns the
/// address the server sends the phone to.
Future<Uri> openMailLink(String address, {String? subject}) async {
  final http = HttpClient();
  try {
    Future<Map<String, dynamic>> get(String path) async {
      final request = await http.getUrl(Uri.parse('$mailUrl$path'));
      final response = await request.close();
      return jsonDecode(await response.transform(utf8.decoder).join())
          as Map<String, dynamic>;
    }

    Map<String, dynamic>? mail;
    await waitFor('a mail to $address', () async {
      final found = await get(
        '/api/v1/search?query=${Uri.encodeQueryComponent('to:$address')}',
      );
      final mails = (found['messages'] as List).cast<Map<String, dynamic>>();
      mail = mails
          .where(
            (mail) => subject == null || '${mail['Subject']}'.contains(subject),
          )
          .firstOrNull;
      return mail != null;
    });
    final body = await get('/api/v1/message/${mail!['ID']}');
    final link = RegExp(r'href="([^"]+/verify[^"]+)"')
        .firstMatch('${body['HTML']}')!
        .group(1)!
        .replaceAll('&amp;', '&');
    final request = await http.getUrl(Uri.parse(link));
    request.followRedirects = false;
    final response = await request.close();
    await response.drain<void>();
    return Uri.parse(response.headers.value('location')!);
  } finally {
    http.close(force: true);
  }
}

/// Live updates take a moment. Fails when [ready] stays false.
Future<void> waitFor(
  String what,
  FutureOr<bool> Function() ready, {
  Duration limit = const Duration(seconds: 12),
}) async {
  final end = DateTime.now().add(limit);
  while (!await ready()) {
    if (DateTime.now().isAfter(end)) fail('Waited in vain for $what.');
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }
}

/// Makes two people a pair the way the app does it.
Future<String> pair(Person first, Person second) async {
  final code = await first.pairing.createCode();
  await second.pairing.sendRequest(code);
  expect(await second.pairing.sent(), SentRequestState.waiting);
  final requests = await first.pairing.incoming();
  expect(requests.map((request) => request.name), [second.name]);
  await first.pairing.approve(requests.single.id);
  expect(await first.pairing.isPaired(), isTrue);
  expect(await second.pairing.isPaired(), isTrue);
  return (await first.session.loadPair())!.coupleId;
}

/// The smallest real picture.
final png = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
    '+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  ),
);

/// Whether the file behind a private path opens for [person].
Future<bool> opens(Person person, String bucket, String path) async {
  try {
    final link = await person.client.storage
        .from(bucket)
        .createSignedUrl(path, 60);
    final http = HttpClient();
    try {
      final response = await (await http.getUrl(Uri.parse(link))).close();
      await response.drain<void>();
      return response.statusCode == 200;
    } finally {
      http.close(force: true);
    }
  } on StorageException {
    return false;
  }
}
