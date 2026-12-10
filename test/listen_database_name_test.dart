import 'dart:async';

import 'package:firedart/firedart.dart';
import 'package:firedart/generated/google/firestore/v1/document.pb.dart' as fs;
import 'package:firedart/generated/google/firestore/v1/firestore.pbgrpc.dart';
import 'package:firedart/generated/google/firestore/v1/write.pb.dart';
import 'package:grpc/grpc.dart';
import 'package:test/test.dart';

/// The Firestore emulator accepts any value in `ListenRequest.database`, but
/// production Firestore rejects anything other than
/// `projects/{project}/databases/{database}` with INVALID_ARGUMENT
/// (upstream issue #121). This server applies that production rule so the
/// bug can be tested without a live project.
class _StrictListenService extends FirestoreServiceBase {
  static final _databaseName = RegExp(r'^projects/[^/]+/databases/[^/]+$');

  final seenDatabases = <String>[];

  @override
  Stream<ListenResponse> listen(
    ServiceCall call,
    Stream<ListenRequest> request,
  ) async* {
    await for (final listenRequest in request) {
      final prefix = call.clientMetadata?['google-cloud-resource-prefix'];
      for (final name in [listenRequest.database, prefix ?? '']) {
        seenDatabases.add(name);
        if (!_databaseName.hasMatch(name)) {
          throw GrpcError.invalidArgument(
            'Database name "$name" has extra characters',
          );
        }
      }
      yield ListenResponse()
        ..documentChange =
            (DocumentChange()
              ..document =
                  (fs.Document()
                    ..name =
                        listenRequest.addTarget.hasDocuments()
                            ? listenRequest.addTarget.documents.documents.first
                            : '${listenRequest.addTarget.query.parent}/test/doc'
                    ..fields['field'] = (fs.Value()..stringValue = 'value')));
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Server server;
  late Firestore firestore;

  setUp(() async {
    server = Server.create(services: [_StrictListenService()]);
    await server.serve(address: '127.0.0.1', port: 0);
    firestore = Firestore(
      'demo-firedart',
      emulator: Emulator('127.0.0.1', server.port!),
    );
  });

  tearDown(() async {
    firestore.close();
    await server.shutdown();
  });

  test('document stream sends a valid database name (#121)', () async {
    final document = await firestore
        .document('test/doc')
        .stream
        .firstWhere((document) => document != null)
        .timeout(const Duration(seconds: 10));
    expect(document!['field'], 'value');
  });

  test('collection stream sends a valid database name (#121)', () async {
    final documents = await firestore
        .collection('test')
        .stream
        .first
        .timeout(const Duration(seconds: 10));
    expect(documents, isNotEmpty);
  });
}
