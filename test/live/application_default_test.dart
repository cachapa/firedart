// Live-only test of ApplicationDefaultAuthenticator against real Firestore.
//
// This is skipped unless both variables are set:
//   GOOGLE_APPLICATION_CREDENTIALS  path to a service account key
//   FIREBASE_PROJECT_ID             project to write to
// It writes and deletes one document in the "firedart_live_test" collection.
// The emulator variant of this authenticator is covered by
// test/firestore_test.dart.
import 'dart:io';

import 'package:firedart/firedart.dart';
import 'package:firedart/firestore/application_default_authenticator.dart';
import 'package:test/test.dart';

void main() {
  final credentials = Platform.environment['GOOGLE_APPLICATION_CREDENTIALS'];
  final projectId = Platform.environment['FIREBASE_PROJECT_ID'];
  final skip = credentials == null || projectId == null
      ? 'Set GOOGLE_APPLICATION_CREDENTIALS and FIREBASE_PROJECT_ID to run'
      : null;

  test('ApplicationDefaultAuthenticator against live Firestore', () async {
    final auth = ApplicationDefaultAuthenticator(useEmulator: false);
    final firestore = Firestore(projectId!, authenticator: auth.authenticate);
    final reference = firestore.document('firedart_live_test/adc');
    try {
      await reference.set({'field': 'test'});
      expect((await reference.get())['field'], 'test');
    } finally {
      await reference.delete();
      firestore.close();
    }
  }, skip: skip);
}
