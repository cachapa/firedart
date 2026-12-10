import 'dart:async';
import 'dart:io';

import 'package:firedart/firedart.dart';
import 'package:test/test.dart';

import 'emulator_config.dart';

const _timeout = Duration(seconds: 10);

/// Advances [events] until an event satisfies [test] and returns it.
Future<T> _next<T>(StreamIterator<T> events, bool Function(T) test) async {
  while (await events.moveNext().timeout(_timeout)) {
    if (test(events.current)) return events.current;
  }
  throw StateError('Stream closed before a matching event arrived');
}

void main() {
  late Firestore firestore;

  setUp(() async {
    await clearFirestore();
    firestore = Firestore(projectId, emulator: firestoreEmulator);
  });

  tearDown(() => firestore.close());

  group('Document stream', () {
    test('emits create, update and delete', () async {
      final reference = firestore.document('stream/doc');
      final events = StreamIterator(reference.stream);

      await reference.set({'value': 1});
      expect((await _next(events, (d) => d != null))!['value'], 1);

      await reference.update({'value': 2});
      expect(
        (await _next(events, (d) => d != null && d['value'] == 2))!.id,
        'doc',
      );

      await reference.delete();
      expect(await _next(events, (d) => d == null), isNull);

      await events.cancel();
    });

    test('emits the current state to a late subscriber', () async {
      final reference = firestore.document('stream/existing');
      await reference.set({'value': 'present'});

      final document = await reference.stream
          .firstWhere((d) => d != null)
          .timeout(_timeout);
      expect(document!['value'], 'present');
    });

    test('does not emit changes of other documents', () async {
      final watched = firestore.document('stream/watched');
      final other = firestore.document('stream/other');
      final events = StreamIterator(watched.stream);

      await other.set({'value': 'other'});
      await watched.set({'value': 'watched'});

      final document = await _next(events, (d) => d != null);
      expect(document!.id, 'watched');
      await events.cancel();
    });
  });

  group('Collection stream', () {
    test('emits added, changed and deleted documents', () async {
      final collection = firestore.collection('stream_collection');
      final events = StreamIterator(collection.stream);

      await collection.document('a').set({'value': 1});
      var documents = await _next(events, (l) => l.length == 1);
      expect(documents.single.id, 'a');

      await collection.document('b').set({'value': 2});
      documents = await _next(events, (l) => l.length == 2);
      expect(documents.map((d) => d.id), unorderedEquals(['a', 'b']));

      await collection.document('a').update({'value': 10});
      documents = await _next(
        events,
        (l) => l.any((d) => d.id == 'a' && d['value'] == 10),
      );
      expect(documents.length, 2);

      await events.cancel();
    });

    test(
      'drops deleted documents',
      () async {
        final collection = firestore.collection('stream_delete');
        await collection.document('a').set({'value': 1});
        await collection.document('b').set({'value': 2});
        final events = StreamIterator(collection.stream);
        await _next(events, (l) => l.length == 2);

        await collection.document('a').delete();
        final documents = await _next(events, (l) => l.length == 1);
        expect(documents.single.id, 'b');

        await events.cancel();
      },
      skip:
          'Known bug (upstream #118): the emitted list keeps deleted documents',
    );

    test('emits existing documents to a late subscriber', () async {
      final collection = firestore.collection('stream_existing');
      await collection.document('a').set({'value': 1});
      await collection.document('b').set({'value': 2});

      final documents = await collection.stream
          .firstWhere((l) => l.length == 2)
          .timeout(_timeout);
      expect(documents.map((d) => d.id), unorderedEquals(['a', 'b']));
    });
  });

  group('Dropped connection', () {
    late _SeverableProxy proxy;
    late Firestore proxied;

    setUp(() async {
      proxy = await _SeverableProxy.start(
        firestoreEmulator.host,
        firestoreEmulator.port,
      );
      proxied = Firestore(
        projectId,
        emulator: Emulator('127.0.0.1', proxy.port),
      );
    });

    tearDown(() async {
      proxied.close();
      await proxy.close();
    });

    test('document stream resumes after the connection is cut', () async {
      final reference = firestore.document('stream/reconnect');
      await reference.set({'value': 1});

      final events = StreamIterator(
        proxied.document('stream/reconnect').stream,
      );
      expect((await _next(events, (d) => d != null))!['value'], 1);

      expect(proxy.openConnections, greaterThan(0));
      proxy.severConnections();
      await reference.update({'value': 2});

      expect(
        (await _next(events, (d) => d != null && d['value'] == 2))!['value'],
        2,
      );
      await events.cancel();
    });

    test('collection stream resumes after the connection is cut', () async {
      final collection = firestore.collection('stream_reconnect');
      await collection.document('a').set({'value': 1});

      final events = StreamIterator(
        proxied.collection('stream_reconnect').stream,
      );
      await _next(events, (l) => l.length == 1);

      expect(proxy.openConnections, greaterThan(0));
      proxy.severConnections();
      await collection.document('b').set({'value': 2});

      final documents = await _next(events, (l) => l.length == 2);
      expect(documents.map((d) => d.id), unorderedEquals(['a', 'b']));
      await events.cancel();
    });
  });
}

/// A TCP proxy in front of the emulator whose open connections can be cut,
/// simulating a dropped network connection. New connections keep working.
class _SeverableProxy {
  final ServerSocket _server;
  final String _targetHost;
  final int _targetPort;
  final _sockets = <Socket>{};

  _SeverableProxy._(this._server, this._targetHost, this._targetPort) {
    _server.listen(_forward);
  }

  static Future<_SeverableProxy> start(String host, int port) async =>
      _SeverableProxy._(await ServerSocket.bind('127.0.0.1', 0), host, port);

  int get port => _server.port;

  int get openConnections => _sockets.length;

  Future<void> _forward(Socket client) async {
    final upstream = await Socket.connect(_targetHost, _targetPort);
    _sockets
      ..add(client)
      ..add(upstream);
    void drop() {
      client.destroy();
      upstream.destroy();
      _sockets
        ..remove(client)
        ..remove(upstream);
    }

    client.listen(upstream.add, onDone: drop, onError: (_) => drop());
    upstream.listen(client.add, onDone: drop, onError: (_) => drop());
  }

  void severConnections() {
    for (final socket in _sockets.toList()) {
      socket.destroy();
    }
    _sockets.clear();
  }

  Future<void> close() async {
    severConnections();
    await _server.close();
  }
}
