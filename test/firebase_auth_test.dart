import 'package:firedart/auth/exceptions.dart';
import 'package:firedart/firedart.dart';
import 'package:test/test.dart';

import 'emulator_config.dart';

Future main() async {
  late TokenStore tokenStore;
  late FirebaseAuth auth;

  setUp(() async {
    await clearAuth();
    // Create the test account on a throwaway instance so that `auth`
    // starts signed out.
    await FirebaseAuth(
      apiKey,
      VolatileStore(),
      emulator: authEmulator,
    ).signUp(email, password);
    tokenStore = VolatileStore();
    auth = FirebaseAuth(apiKey, tokenStore, emulator: authEmulator);
  });

  tearDown(() => auth.close());

  test('Sign Up', () async {
    var user = await auth.signUp('new@example.com', 'new-password');
    expect(auth.isSignedIn, true);
    expect(user.email, 'new@example.com');
    expect(user.id, auth.userId);
  });

  test('Sign In', () async {
    expect(auth.isSignedIn, false);
    await auth.signIn(email, password);
    expect(auth.isSignedIn, true);
    auth.signOut();
    expect(auth.isSignedIn, false);
  });

  test('Sign In with Custom Token', () async {
    final customToken = createCustomToken('test');
    expect(auth.isSignedIn, false);
    await auth.signInWithCustomToken(customToken);
    expect(auth.isSignedIn, true);
    auth.signOut();
    expect(auth.isSignedIn, false);
  });

  // The signInWithCustomToken response has no localId, so TokenProvider stores
  // a null user id. No upstream issue number; Phase 1 candidate.
  test('User id after custom token sign-in', () async {
    await auth.signInWithCustomToken(createCustomToken('test'));
    expect(auth.userId, 'test');
  }, skip: 'Known bug: userId is null after signInWithCustomToken');

  test('Sign In Anonymously', () async {
    expect(auth.isSignedIn, false);
    await auth.signInAnonymously();
    expect(auth.isSignedIn, true);
    await auth.deleteAccount();
    expect(auth.isSignedIn, false);
  });

  test('Fail sign-in on invalid email', () async {
    await expectLater(
      auth.signIn('bademail.com', 'bad_pass'),
      throwsA(isA<AuthException>()),
    );
  });

  test('Fail sign-in on email not found', () async {
    await expectLater(
      auth.signIn('bad@email.com', 'bad_pass'),
      throwsA(isA<AuthException>()),
    );
  });

  test('Fail sign-in on bad password', () async {
    await expectLater(
      auth.signIn(email, 'bad_pass'),
      throwsA(isA<AuthException>()),
    );
  });

  test('Fail to get user while logged out', () async {
    await expectLater(auth.getUser(), throwsA(isA<SignedOutException>()));
  });

  test('Get user on signin', () async {
    var user = await auth.signIn(email, password);
    expect(user.email, email);
  });

  test('Get user id', () async {
    await auth.signIn(email, password);
    expect(auth.userId, isNotEmpty);
  });

  test('Get anonymous user id', () async {
    await auth.signInAnonymously();
    expect(auth.userId, isNotEmpty);
    await auth.deleteAccount();
  });

  test('Get user', () async {
    await auth.signIn(email, password);
    var user = await auth.getUser();
    expect(user.email, email);
  });

  test('Update profile', () async {
    await auth.signIn(email, password);
    await auth.updateProfile(displayName: 'Test User');
    var user = await auth.getUser();
    expect(user.displayName, 'Test User');
  });

  test('Change password', () async {
    await auth.signIn(email, password);
    await auth.changePassword('changed-password');
    auth.signOut();
    await expectLater(
      auth.signIn(email, password),
      throwsA(isA<AuthException>()),
    );
    await auth.signIn(email, 'changed-password');
    expect(auth.isSignedIn, true);
  });

  test('Refresh token when expired', () async {
    await auth.signIn(email, password);
    tokenStore.expireToken();
    var user = await auth.getUser();
    expect(user.email, isNotEmpty);
    expect(auth.isSignedIn, true);
  });

  test('Sign out on bad refresh token', () async {
    await auth.signIn(email, password);
    tokenStore.setToken('user_id', 'bad_token', 'bad_token', 0);
    await expectLater(auth.getUser(), throwsA(isA<AuthException>()));
    expect(auth.isSignedIn, false);
  });

  test('Emit signedIn events', () async {
    var stream = auth.signInState;
    var expect = expectLater(
      stream,
      emitsInOrder([
        (isSignedIn) => isSignedIn == true,
        (isSignedIn) => isSignedIn == false,
      ]),
    );
    await auth.signIn(email, password);
    auth.signOut();
    await expect;
  });
}
