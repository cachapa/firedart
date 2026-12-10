import 'dart:convert';

import 'package:firedart/auth/client.dart';
import 'package:firedart/auth/token_provider.dart';
import 'package:firedart/emulator.dart';

class UserGateway {
  final UserClient _client;

    final String _baseUrl;

  UserGateway(KeyClient client, TokenProvider tokenProvider,
      {Emulator? emulator})
      : _client = UserClient(client, tokenProvider),
        _baseUrl = emulator == null
            ? 'https://identitytoolkit.googleapis.com'
            : 'http://${emulator.host}:${emulator.port}/identitytoolkit.googleapis.com';

  Future<void> requestEmailVerification({String? langCode}) => _post(
        'sendOobCode',
        {'requestType': 'VERIFY_EMAIL'},
        headers: {if (langCode != null) 'X-Firebase-Locale': langCode},
      );

  Future<User> getUser() async {
    var map = await _post('lookup', {});
    return User.fromMap(map['users'][0]);
  }

  Future<void> changePassword(String password) async {
    await _post('update', {
      'password': password,
    });
  }

  Future<void> updateProfile(String? displayName, String? photoUrl) async {
    assert(displayName != null || photoUrl != null);
    await _post('update', {
      if (displayName != null) 'displayName': displayName,
      if (photoUrl != null) 'photoUrl': photoUrl,
    });
  }

  Future<void> deleteAccount() async {
    await _post('delete', {});
  }

  Future<Map<String, dynamic>> _post<T>(String method, Map<String, String> body,
      {Map<String, String>? headers}) async {
    var requestUrl = '$_baseUrl/v1/accounts:$method';

    var response = await _client.post(
      Uri.parse(requestUrl),
      body: json.encode(body),
      headers: headers,
    );

    return json.decode(response.body);
  }
}

class User {
  final String id;
  final String? displayName;
  final String? photoUrl;
  final String? email;
  final bool? emailVerified;

  User.fromMap(Map<String, dynamic> map)
      : id = map['localId'],
        displayName = map['displayName'],
        photoUrl = map['photoUrl'],
        email = map['email'],
        emailVerified = map['emailVerified'];

  Map<String, dynamic> toMap() => {
        'localId': id,
        'displayName': displayName,
        'photoUrl': photoUrl,
        'email': email,
        'emailVerified': emailVerified,
      };

  @override
  String toString() => toMap().toString();
}
