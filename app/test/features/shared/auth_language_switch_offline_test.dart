import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/app_session.dart';
import 'package:archipelago/src/features/shared/data/language_change_store.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

import '../../support/account_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final server = AccountServer();

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server.reset();
    await sessionStore.saveToken('token');
    await sessionStore.saveUser(server.user);
  });

  /// The app started with the saved session, its first requests done (or failed).
  Future<AuthProvider> start() async {
    final auth = AuthProvider();
    await auth.initialized;
    await settle();
    return auth;
  }

  /// Started without a connection, which stays away.
  Future<AuthProvider> startOffline() {
    server.offline = true;
    return start();
  }

  String pair(User? user) => '${user?.langNative}-${user?.langLearning}';
  Future<String> savedPair() async => pair(User.fromJson((await sessionStore.user())!));

  group('without a connection', () {
    test('the switch takes effect on the device and waits', () async {
      final auth = await startOffline();
      server.requests.clear();
      var told = 0;
      auth.addListener(() => told++);

      final result = await auth.updateUserLanguages(null, 'es');

      expect(result['success'], isTrue);
      expect(result['offline'], isTrue);
      expect(pair(result['user'] as User), 'en-es');
      expect(server.requests, ['languages -es']); // the network is tried first
      expect(pair(auth.currentUser), 'en-es');
      expect(auth.languageChangeWaiting, isTrue);
      expect(await LanguageChangeStore.waiting(7), isTrue);
      expect(await savedPair(), 'en-es');
      expect(told, 1);
    });

    test('a saved session with a waiting change is loaded as it was left', () async {
      await (await startOffline()).updateUserLanguages(null, 'es');
      // A renewed session saves the user of the server, which has the older pair.
      await sessionStore.saveUser(server.user);

      final auth = await startOffline();
      expect(pair(auth.currentUser), 'en-es');
      expect(auth.languageChangeWaiting, isTrue);
    });

    test("switching back to the server's pair drops the waiting change", () async {
      final auth = await startOffline();
      await auth.updateUserLanguages(null, 'es');
      expect(auth.languageChangeWaiting, isTrue);
      await auth.updateUserLanguages(null, 'it');

      expect(pair(auth.currentUser), 'en-it');
      expect(auth.languageChangeWaiting, isFalse);
      expect(await LanguageChangeStore.waiting(7), isFalse);

      server
        ..offline = false
        ..requests.clear();
      await auth.sendLanguageChange();
      expect(server.requests, isEmpty);
    });

    test('a second switch keeps the first server pair, and only the last is sent', () async {
      final auth = await startOffline();
      await auth.updateUserLanguages('nl', null);
      await auth.updateUserLanguages(null, 'es');
      await auth.updateUserLanguages(null, 'fr');
      expect(
        await LanguageChangeStore.read(7),
        (native: 'nl', learning: 'fr', serverNative: 'en', serverLearning: 'it'),
      );

      server
        ..offline = false
        ..requests.clear();
      await auth.sendLanguageChange();
      expect(server.requests, ['languages nl-fr']);
    });

    test('a first language choice needs the server', () async {
      server.user = AccountServer.userJson(7, learning: '');
      await sessionStore.saveUser(server.user);
      final auth = await startOffline();

      final result = await auth.updateUserLanguages('en', 'es');
      expect(result['success'], isFalse);
      expect(result['message'], isNotEmpty);
      expect(auth.currentUser!.needsLanguageSetup, isTrue);
      expect(await LanguageChangeStore.waiting(7), isFalse);
    });
  });

  group('back online', () {
    /// Switched to Spanish without a connection, which is back now.
    Future<AuthProvider> switched() async {
      final auth = await startOffline();
      await auth.updateUserLanguages(null, 'es');
      server
        ..offline = false
        ..requests.clear();
      return auth;
    }

    test("the waiting pair is sent, the server's user taken, and nothing waits", () async {
      final auth = await switched();
      server.user = {...server.user, 'full_name': 'From the server'};
      var told = 0;
      auth.addListener(() => told++);

      expect(await auth.sendLanguageChange(), isNull);

      expect(server.requests, ['languages en-es']);
      expect(pair(auth.currentUser), 'en-es');
      expect(auth.currentUser!.fullName, 'From the server');
      expect(auth.languageChangeWaiting, isFalse);
      expect(await LanguageChangeStore.waiting(7), isFalse);
      expect(await savedPair(), 'en-es');
      expect(told, 1);
      await auth.sendLanguageChange();
      expect(server.requests, hasLength(1));
    });

    for (final status in [null, 422]) {
      test('it waits until everyone is told of the answer (${status ?? 'taken'})', () async {
        final auth = await switched();
        server.languagesStatus = status;
        var told = false;
        auth.addListener(() => told = true);
        final sending = auth.sendLanguageChange();
        while (!told) {
          for (var i = 0; i < 50 && !told; i++) {
            expect(auth.languageChangeWaiting, isTrue);
            expect(pair(auth.currentUser), 'en-es');
            await Future<void>.microtask(() {});
          }
          await Future<void>.delayed(Duration.zero);
        }
        expect(auth.languageChangeWaiting, isFalse);
        await sending;
      });
    }

    test('signing out while the answer is taken leaves nobody signed in', () async {
      final auth = await switched();
      final sending = auth.sendLanguageChange();
      while (await LanguageChangeStore.waiting(7)) {
        await Future<void>.delayed(Duration.zero);
      }
      await Future.wait([sending, auth.logout()]);
      expect(auth.currentUser, isNull);
    });

    test('two triggers at once send it once', () async {
      final auth = await switched();
      await Future.wait([auth.sendLanguageChange(), auth.sendLanguageChange()]);
      expect(server.requests, ['languages en-es']);
    });

    test("it is sent before the account is refreshed; the server's older pair never replaces it", () async {
      await switched();
      final auth = await start();
      expect(server.requests, ['languages en-es', 'profile']);
      expect(pair(auth.currentUser), 'en-es');
      expect(auth.languageChangeWaiting, isFalse);
    });

    test('a server error leaves it waiting, and the rest of the account comes in', () async {
      await switched();
      server
        ..languagesStatus = 503
        ..user = {...server.user, 'full_name': 'From the server'};
      final auth = await start();

      expect(server.requests, ['languages en-es', 'profile']); // tried once
      expect(auth.currentUser!.fullName, 'From the server');
      expect(pair(auth.currentUser), 'en-es');
      expect(await savedPair(), 'en-es');
      expect(auth.languageChangeWaiting, isTrue);
      expect(auth.takeLanguageChangeRefusal(), isNull);
    });

    for (final status in [401, 408, 429]) {
      test('a $status is no refusal of the change', () async {
        final auth = await switched();
        server.languagesStatus = status;
        await auth.sendLanguageChange();
        expect(pair(auth.currentUser), 'en-es');
        expect(auth.languageChangeWaiting, isTrue);
      });
    }

    test("a change the server refuses puts the server's pair back and stops waiting", () async {
      final auth = await switched();
      server.languagesStatus = 422;
      var told = 0;
      auth.addListener(() => told++);

      expect(await auth.sendLanguageChange(), 'refused');

      expect(pair(auth.currentUser), 'en-it');
      expect(auth.languageChangeWaiting, isFalse);
      expect(await LanguageChangeStore.waiting(7), isFalse);
      expect(await savedPair(), 'en-it');
      expect(told, 1);
      expect(auth.takeLanguageChangeRefusal(), 'refused');
      expect(auth.takeLanguageChangeRefusal(), isNull); // said once
    });

    test('a renewed session and a saved setting keep the pair while the change cannot be sent', () async {
      await switched();
      server.languagesStatus = 503;
      final auth = await start();

      await auth.signedIn('firebase-token');
      await settle();
      expect(server.requests, contains('firebase'));
      expect(pair(auth.currentUser), 'en-es');
      expect(auth.languageChangeWaiting, isTrue);

      server.requests.clear();
      await auth.updateDailyGoal(20);
      expect(server.requests, ['languages en-es', 'goal']);
      expect(pair(auth.currentUser), 'en-es');

      server.requests.clear();
      await auth.saveProfile(fullName: 'Someone');
      expect(server.requests, ['languages en-es', 'profile']);
      expect(pair(auth.currentUser), 'en-es');
      expect(await savedPair(), 'en-es');
    });

    test('an answer from before the change was sent does not bring the older pair back', () async {
      await switched();
      server.languagesStatus = 503;
      final auth = await start();
      final renewal = server.holding['firebase'] = Completer<void>();
      final renewed = auth.signedIn('firebase-token'); // the API answers with Italian
      await settle();
      server.languagesStatus = null;
      await auth.sendLanguageChange();
      expect(auth.languageChangeWaiting, isFalse);

      renewal.complete();
      await renewed;
      expect(pair(auth.currentUser), 'en-es');
    });

    test('another switch waits for the one being sent, so the last one wins', () async {
      final auth = await switched();
      final first = server.holding['languages'] = Completer<void>();
      final sending = auth.sendLanguageChange();
      final switching = auth.updateUserLanguages(null, 'fr');
      await settle();
      expect(server.requests, ['languages en-es']);
      first.complete();
      await Future.wait([sending, switching]);
      expect(server.requests, ['languages en-es', 'languages -fr']);
      expect(pair(auth.currentUser), 'en-fr');
    });

    test('a switch made online while another waits sends the whole pair and ends the wait', () async {
      final auth = await startOffline();
      await auth.updateUserLanguages('nl', null);
      server
        ..offline = false
        ..requests.clear();
      await auth.updateUserLanguages(null, 'es');
      expect(server.requests, ['languages nl-es']);
      expect(pair(auth.currentUser), 'nl-es');
      expect(auth.languageChangeWaiting, isFalse);
      expect(await LanguageChangeStore.waiting(7), isFalse);
    });
  });

  group('signing out', () {
    test('clears the waiting change', () async {
      final auth = await startOffline();
      await auth.updateUserLanguages(null, 'es');
      expect(await LanguageChangeStore.waiting(7), isTrue);
      await auth.logout();
      expect(auth.languageChangeWaiting, isFalse);
      expect(await LanguageChangeStore.waiting(7), isFalse);
    });

    test('while it is being sent, its answer is not for the next user', () async {
      final auth = await startOffline();
      await auth.updateUserLanguages(null, 'es');
      server.offline = false;
      final answer = server.holding['languages'] = Completer<void>();
      final sending = auth.sendLanguageChange();
      await settle();
      expect(server.requests.last, 'languages en-es');
      await auth.logout();
      server.user = AccountServer.userJson(8, learning: 'de');
      await auth.signedIn('firebase-token');
      server.requests.clear();

      answer.complete();
      await sending;
      await settle();
      expect(auth.currentUser!.id, 8);
      expect(pair(auth.currentUser), 'en-de');
      expect(await savedPair(), 'en-de');
      expect(server.languageRequests, 0);
    });
  });

  group('a write that waits for the change being sent', () {
    final writes = <String, Future<Object?> Function(AuthProvider auth)>{
      'a switch': (auth) => auth.updateUserLanguages(null, 'fr'),
      'a daily goal': (auth) => auth.updateDailyGoal(20),
      'a Leitner setting': (auth) => auth.updateLeitnerConfig(intervalStartHours: 3),
      'push preferences': (auth) => auth.updatePushPreferences(pushTrophyEnabled: false),
      'a purchase': (auth) => auth.registerSubscriptionFromPurchase(store: 'app_store', purchaseToken: 'bought'),
      'a profile': (auth) async {
        try {
          await auth.saveProfile(fullName: 'User Seven');
        } on ApiException catch (e) {
          return {'success': false, 'message': e.message};
        }
        return null;
      },
    };

    for (final MapEntry(key: name, value: write) in writes.entries) {
      for (final isNextUser in [true, false]) {
        test('$name is dropped after a sign-out${isNextUser ? ' and another sign-in' : ''}', () async {
          final auth = await startOffline();
          await auth.updateUserLanguages(null, 'es');
          server.offline = false;
          final answer = server.holding['languages'] = Completer<void>();
          final sending = auth.sendLanguageChange();
          final written = write(auth);
          await settle();
          await auth.logout();
          if (isNextUser) {
            server.user = AccountServer.userJson(8, learning: 'de');
            await auth.signedIn('firebase-token');
            await settle();
          }
          server.paths.clear();

          answer.complete();
          await sending;
          expect(await written, {'success': false, 'message': 'No user logged in'});
          expect(server.paths, isEmpty);
          expect(pair(auth.currentUser), isNextUser ? 'en-de' : 'null-null');
          expect(auth.isLoading, isFalse);
        });
      }
    }
  });

  test('online, a switch behaves as before', () async {
    final auth = await start();
    server.requests.clear();
    final result = await auth.updateUserLanguages(null, 'es');
    expect(result['success'], isTrue);
    expect(result.containsKey('offline'), isFalse);
    expect(server.requests, ['languages -es']);
    expect(pair(auth.currentUser), 'en-es');
    expect(auth.languageChangeWaiting, isFalse);
    expect(await LanguageChangeStore.waiting(7), isFalse);
  });

  test('online, a switch the server refuses or fails on changes nothing', () async {
    final auth = await start();
    for (final status in [422, 500]) {
      server.languagesStatus = status;
      final result = await auth.updateUserLanguages(null, 'es');
      expect(result['success'], isFalse);
      expect(result['message'], 'refused');
      expect(pair(auth.currentUser), 'en-it');
      expect(auth.languageChangeWaiting, isFalse);
    }
  });
}
