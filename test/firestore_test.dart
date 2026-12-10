import 'dart:convert';

import 'package:firedart/firedart.dart';
import 'package:firedart/firestore/application_default_authenticator.dart';
import 'package:firedart/firestore/token_authenticator.dart';
import 'package:grpc/grpc.dart' show StatusCode;
import 'package:test/test.dart';

import 'emulator_config.dart';

Future main() async {
  setUpAll(() async {
    await clearAuth();
  });

  group('FirebaseAuth', () {
    var tokenStore = VolatileStore();
    var auth = FirebaseAuth(apiKey, tokenStore, emulator: authEmulator);
    final authenticator = TokenAuthenticator.from(auth)?.authenticate;
    var firestore = Firestore(
      projectId,
      authenticator: authenticator,
      emulator: firestoreEmulator,
    );

    setUpAll(() async {
      await auth.signUp(email, password);
    });

    tearDownAll(() {
      firestore.close();
      auth.close();
    });

    runTests(firestore);

    test('Refresh token when expired', () async {
      tokenStore.expireToken();
      var map = await firestore.collection('test').get();
      expect(auth.isSignedIn, true);
      expect(map, isNot(null));
    });

    test('Sign out on bad refresh token', () async {
      tokenStore.setToken('user_id', 'bad_token', 'bad_token', 0);
      try {
        await firestore.collection('test').get();
      } catch (_) {}
      expect(auth.isSignedIn, false);
    });
  });

  group('Custom token', () {
    var tokenStore = VolatileStore();
    var auth = FirebaseAuth(apiKey, tokenStore, emulator: authEmulator);
    final authenticator = TokenAuthenticator.from(auth)?.authenticate;
    var firestore = Firestore(
      projectId,
      authenticator: authenticator,
      emulator: firestoreEmulator,
    );

    setUpAll(() async {
      await auth.signInWithCustomToken(createCustomToken('test'));
    });

    tearDownAll(() {
      firestore.close();
      auth.close();
    });

    runTests(firestore);
  });

  // With useEmulator the authenticator sends "Bearer owner" and needs no
  // credentials. The live variant is in test/live/.
  group('ApplicationDefaultAuthenticator (emulator)', () {
    final auth = ApplicationDefaultAuthenticator(useEmulator: true);
    var firestore = Firestore(
      projectId,
      authenticator: auth.authenticate,
      emulator: firestoreEmulator,
    );

    tearDownAll(() => firestore.close());

    runTests(firestore);
  });
}

void runTests(Firestore firestore) {
  setUp(() async {
    await clearFirestore();
    await firestore.document('test/seed1').set({'field': 'seed'});
    await firestore.document('test/seed2').set({'field': 'seed'});
  });

  test('Create reference', () async {
    // Ensure document exists
    var reference = firestore.document('test/reference');
    await reference.set({'field': 'test'});

    var collectionReference = firestore.reference('test');
    expect(collectionReference.runtimeType, equals(CollectionReference));
    var documentReference = firestore.reference('test/types');
    expect(documentReference.runtimeType, equals(DocumentReference));

    await reference.delete();
  });

  test('Get collection', () async {
    var reference = firestore.collection('test');
    var documents = await reference.get();
    expect(documents.isNotEmpty, true);
  });

  test('Limit collection page size', () async {
    var reference = firestore.collection('test');
    var documents = await reference.get(pageSize: 1);
    expect(documents.length, 1);
    expect(documents.hasNextPage, isTrue);
  });

  test('Get next collection page', () async {
    var reference = firestore.collection('test');
    var documents = await reference.get(pageSize: 1);
    var first = documents[0];
    documents = await reference.get(
      pageSize: 1,
      nextPageToken: documents.nextPageToken,
    );
    var second = documents[0];
    expect(first.id, isNot(second.id));
  });

  test('Simple query', () async {
    await firestore.document('test/query').set({'test_field': 'test_value'});
    var query =
        await firestore
            .collection('test')
            .where('test_field', isEqualTo: 'test_value')
            .get();
    expect(query.isNotEmpty, true);
  });

  test('Timestamp query', () async {
    await firestore.document('test/query').set({'test_field': DateTime.now()});
    var query =
        await firestore
            .collection('test')
            .where('test_field', isLessThan: DateTime.now())
            .get();
    expect(query.isNotEmpty, true);
  });

  test('Multiple query parameters', () async {
    await firestore.document('test/query').set({'test_field': 42});
    var query =
        await firestore
            .collection('test')
            .where(
              'test_field',
              isEqualTo: 42,
              isGreaterThan: 41,
              isLessThan: 43,
            )
            .get();
    expect(query.isNotEmpty, true);
  });

  test('Add and delete collection document', () async {
    var reference = firestore.collection('test');
    var docReference = await reference.add({'field': 'test'});
    expect(docReference['field'], 'test');
    var document = reference.document(docReference.id);
    expect(await document.exists, true);
    await document.delete();
    expect(await document.exists, false);
  });

  test('Add and delete named document', () async {
    var reference = firestore.document('test/add_remove');
    await reference.set({'field': 'test'});
    expect(await reference.exists, true);
    await reference.delete();
    expect(await reference.exists, false);
  });

  test('Path with leading slash', () async {
    var reference = firestore.document('/test/path');
    await reference.set({'field': 'test'});
    expect(await reference.exists, true);
    await reference.delete();
    expect(await reference.exists, false);
  });

  test('Path with trailing slash', () async {
    var reference = firestore.document('test/path/');
    await reference.set({'field': 'test'});
    expect(await reference.exists, true);
    await reference.delete();
    expect(await reference.exists, false);
  });

  test('Path with leading and trailing slashes', () async {
    var reference = firestore.document('/test/path/');
    await reference.set({'field': 'test'});
    expect(await reference.exists, true);
    await reference.delete();
    expect(await reference.exists, false);
  });

  test('Read data from document', () async {
    var reference = firestore.collection('test').document('read_data');
    await reference.set({'field': 'test'});
    var map = await reference.get();
    expect(map['field'], 'test');
    await reference.delete();
  });

  test('Overwrite document', () async {
    var reference = firestore.collection('test').document('overwrite');
    await reference.set({'field1': 'test1', 'field2': 'test1'});
    await reference.set({'field1': 'test2'});
    var doc = await reference.get();
    expect(doc['field1'], 'test2');
    expect(doc['field2'], null);
    await reference.delete();
  });

  test('Update document', () async {
    var reference = firestore.collection('test').document('update');
    await reference.set({'field1': 'test1', 'field2': 'test1'});
    await reference.update({'field1': 'test2'});
    var doc = await reference.get();
    expect(doc['field1'], 'test2');
    expect(doc['field2'], 'test1');
    await reference.delete();
  });

  test('Order and limit query', () async {
    var reference = firestore.collection('test');
    await reference.document('q1').set({'rank': 3});
    await reference.document('q2').set({'rank': 1});
    await reference.document('q3').set({'rank': 2});
    var query =
        await reference
            .where('rank', isGreaterThan: 0)
            .orderBy('rank', descending: true)
            .limit(2)
            .get();
    expect(query.map((doc) => doc.id), ['q1', 'q3']);
  });

  test('Query without matches', () async {
    var query =
        await firestore
            .collection('test')
            .where('field', isEqualTo: 'no such value')
            .get();
    expect(query, isEmpty);
  });

  test('Array contains query', () async {
    var reference = firestore.collection('test');
    await reference.document('tags').set({
      'tags': ['a', 'b'],
    });
    var query = await reference.where('tags', arrayContains: 'b').get();
    expect(query.map((doc) => doc.id), ['tags']);
  });

  test('Create document with an id', () async {
    var reference = firestore.collection('test').document('created');
    var document = await reference.create({'field': 'test'});
    expect(document.id, 'created');
    expect((await reference.get())['field'], 'test');
  });

  test('Get missing document', () async {
    await expectLater(
      firestore.document('test/missing').get(),
      throwsA(
        isA<GrpcError>().having((e) => e.code, 'code', StatusCode.notFound),
      ),
    );
  });

  test('Document field types', () async {
    var reference = firestore.collection('test').document('types');
    var dateTime = DateTime.now();
    var geoPoint = GeoPoint(38.7223, 9.1393);
    await reference.set({
      'null': null,
      'bool': true,
      'int': 1,
      'double': 0.1,
      'timestamp': dateTime,
      'bytes': utf8.encode('byte array'),
      'string': 'text',
      'reference': reference,
      'coordinates': geoPoint,
      'list': [1, 'text'],
      'map': {'int': 1, 'string': 'text'},
    });
    var doc = await reference.get();
    expect(doc['null'], null);
    expect(doc['bool'], true);
    expect(doc['int'], 1);
    expect(doc['double'], 0.1);
    expect(doc['timestamp'], dateTime);
    expect(doc['bytes'], utf8.encode('byte array'));
    expect(doc['string'], 'text');
    expect(doc['reference'], reference);
    expect(doc['coordinates'], geoPoint);
    expect(doc['list'], [1, 'text']);
    expect(doc['map'], {'int': 1, 'string': 'text'});
  });
}
