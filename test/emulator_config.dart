import 'dart:convert';
import 'dart:io';

import 'package:firedart/firedart.dart';
import 'package:http/http.dart' as http;

/// A `demo-` project id guarantees the emulators never touch a real project.
const projectId = 'demo-firedart';
const apiKey = 'fake-api-key';
const email = 'test@example.com';
const password = 'test-password';

Emulator _fromEnv(String variable, String defaultValue) {
  final value = Platform.environment[variable] ?? defaultValue;
  final separator = value.lastIndexOf(':');
  return Emulator(
    value.substring(0, separator),
    int.parse(value.substring(separator + 1)),
  );
}

/// Set by `firebase emulators:exec`; the defaults match firebase.json.
final firestoreEmulator = _fromEnv('FIRESTORE_EMULATOR_HOST', '127.0.0.1:8080');
final authEmulator = _fromEnv('FIREBASE_AUTH_EMULATOR_HOST', '127.0.0.1:9099');

Future<void> _delete(Uri url) async {
  final response = await http.delete(url);
  if (response.statusCode != 200) {
    throw StateError(
      'DELETE $url failed: ${response.statusCode} '
      '${response.body}',
    );
  }
}

/// Removes all documents from the Firestore emulator.
Future<void> clearFirestore() => _delete(
  Uri.parse(
    'http://${firestoreEmulator.host}:${firestoreEmulator.port}'
    '/emulator/v1/projects/$projectId/databases/(default)/documents',
  ),
);

/// Removes all accounts from the Auth emulator.
Future<void> clearAuth() => _delete(
  Uri.parse(
    'http://${authEmulator.host}:${authEmulator.port}'
    '/emulator/v1/projects/$projectId/accounts',
  ),
);

/// The Auth emulator accepts unsigned custom tokens (alg "none").
String createCustomToken(String uid) {
  String encode(Map<String, dynamic> map) =>
      base64Url.encode(utf8.encode(json.encode(map))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  const serviceAccount =
      'firebase-auth-emulator@$projectId.iam.gserviceaccount.com';
  final header = encode({'alg': 'none', 'typ': 'JWT'});
  final payload = encode({
    'iss': serviceAccount,
    'sub': serviceAccount,
    'aud':
        'https://identitytoolkit.googleapis.com/'
        'google.identity.identitytoolkit.v1.IdentityToolkit',
    'iat': now,
    'exp': now + 3600,
    'uid': uid,
  });
  return '$header.$payload.';
}
