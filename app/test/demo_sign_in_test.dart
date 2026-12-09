import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:volgatech_pro/core/api_client.dart';
import 'package:volgatech_pro/core/session.dart';
import 'package:volgatech_pro/core/session_endpoints.dart';
import 'package:volgatech_pro/data/volgatech_api.dart';
import 'package:volgatech_pro/mail/mail_config.dart';
import 'package:volgatech_pro/mail/mail_credentials.dart';
import 'package:volgatech_pro/models/auth.dart';
import 'package:volgatech_pro/state/auth_controller.dart';
import 'package:volgatech_pro/ui/portal_workload_page.dart';
import 'package:volgatech_pro/ui/portal_workload_web_page.dart';

import 'fakes.dart';

const _demoHost = 'demo.example.org';
const _tokens = AuthTokens(accessToken: 'first', refreshToken: 'refresh');

/// Answers cabinet requests in memory and records the URLs they use.
class _CabinetAdapter implements HttpClientAdapter {
  final urls = <Uri>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    urls.add(options.uri);
    final auth = options.path == Api.login || options.path == Api.refresh;
    final expired = options.headers['Authorization'] == 'Bearer first';
    return ResponseBody.fromString(
      jsonEncode(auth
          ? {'accessToken': 'new', 'refreshToken': 'new-refresh'}
          : <String, dynamic>{}),
      !auth && expired ? 401 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType]
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('the session restores the demo flag from secure storage', () async {
    await Session(demoHost: _demoHost).saveTokens(_tokens, demo: true);

    expect(await Session(demoHost: _demoHost).isDemo, isTrue,
        reason: 'restarting lost the demo flag');
  });

  for (final expire in [false, true]) {
    test('the demo flag is removed on ${expire ? 'expiry' : 'logout'}',
        () async {
      final session = Session(demoHost: _demoHost);
      await session.saveTokens(_tokens, demo: true);
      await (expire ? session.expire() : session.clear());

      expect(
        (await session.isDemo, await Session(demoHost: _demoHost).isDemo),
        (false, false),
        reason: 'ending the session left the demo flag set',
      );
    });
  }

  test('cabinet data, refresh, and retry use the restored demo host', () async {
    await Session(demoHost: _demoHost).saveTokens(_tokens, demo: true);
    final adapter = _CabinetAdapter();
    final client = ApiClient(Session(demoHost: _demoHost), adapter: adapter);
    await client.dio.get<dynamic>(Api.profiles);

    expect(
      adapter.urls.map((uri) => uri.toString()),
      [
        'https://$_demoHost${Api.profiles}',
        'https://$_demoHost${Api.refresh}',
        'https://$_demoHost${Api.profiles}',
      ],
      reason: 'a demo cabinet request went to the wrong endpoint',
    );
  });

  test('cabinet sign-in uses the demo host before tokens are saved', () async {
    final adapter = _CabinetAdapter();
    final client = ApiClient(Session(demoHost: _demoHost), adapter: adapter);
    await VolgatechApi(client).getToken('demo', 'anything', demo: true);

    expect(adapter.urls.single.toString(), 'https://$_demoHost${Api.login}',
        reason: 'demo sign-in sent credentials to the wrong endpoint');
  });

  test('ordinary requests keep the cabinet and EWS endpoints', () async {
    final session = Session(demoHost: _demoHost);
    final adapter = _CabinetAdapter();
    final client = ApiClient(session, adapter: adapter);
    await client.dio.get<dynamic>(Api.profiles);

    expect(
      (
        adapter.urls.single.toString(),
        (await SessionEndpoints(session).ews).uri.toString()
      ),
      ('${Api.current}${Api.profiles}', kEwsUrl),
      reason: 'an ordinary session selected a demo endpoint',
    );
  });

  test('a restored demo session uses the demo EWS endpoint', () async {
    await Session(demoHost: _demoHost).saveTokens(_tokens, demo: true);
    final endpoints = SessionEndpoints(Session(demoHost: _demoHost));

    expect((await endpoints.ews).uri.toString(),
        'https://$_demoHost/EWS/Exchange.asmx',
        reason: 'the restored session selected the wrong EWS endpoint');
  });

  for (final (host, login, normalized, demo) in [
    (_demoHost, ' DEMO@volgatech.net ', 'demo', true),
    (_demoHost, 'Regular', 'regular', false),
    ('', 'demo', 'demo', false),
  ]) {
    test('sign-in routes $login with demo mode $demo', () async {
      final session = Session(demoHost: host);
      (String, bool)? request;
      final api = FakeApi()
        ..onToken = (login, password, demo) async {
          request = (login, demo);
          return _tokens;
        };
      final auth = AuthController(api, session, FakeCache());
      addTearDown(auth.dispose);
      await auth.login(login, 'anything');

      expect(
        (request, await session.isDemo, auth.isDemo),
        ((normalized, demo), demo, demo),
        reason: 'sign-in routed the login or saved its demo mode incorrectly',
      );
    });
  }

  test('a rejected demo sign-in leaves no demo session', () async {
    final session = Session(demoHost: _demoHost);
    final auth = AuthController(FakeApi(), session, FakeCache());
    addTearDown(auth.dispose);
    await auth.login('demo', 'anything');

    expect((await session.hasSession, await session.isDemo), (false, false),
        reason: 'a rejected login left behind a demo session');
  });

  test('a build without a demo host signs out a saved demo session', () async {
    await Session(demoHost: _demoHost).saveTokens(_tokens, demo: true);
    final session = Session(demoHost: '');
    final auth = AuthController(FakeApi(), session, FakeCache());
    addTearDown(auth.dispose);
    await auth.bootstrap();

    expect((
      auth.status,
      await session.accessToken
    ), (
      AuthStatus.unauthenticated,
      null
    ), reason: 'a saved demo token remained active without a demo host');
  });

  test('mail accepts demo in the same domain forms as other mail logins', () {
    final logins = ['demo', r'MARSTU\demo', 'Demo@volgatech.net', 'other'];

    expect(
      logins.map((login) =>
          MailCredentials(loginCandidates(login).single, 'anything')
              .isDemoAccount),
      [true, true, true, false],
      reason: 'demo mail recognition did not preserve the usual domain forms',
    );
  });

  for (final web in [false, true]) {
    testWidgets(
        'the ${web ? 'web' : 'native'} workload page shows the demo note',
        (tester) async {
      final session = Session(demoHost: _demoHost);
      await session.saveTokens(_tokens, demo: true);
      final api = FakeApi();
      final auth = AuthController(api, session, FakeCache());
      addTearDown(auth.dispose);
      await auth.bootstrap();
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: auth,
        child: MaterialApp(
          home: web
              ? PortalWorkloadWebPage(api: api, personId: 7)
              : const PortalWorkloadPage(),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('В демо-режиме портал недоступен'), findsOneWidget,
          reason: 'the workload page did not show the demo portal note');
    });
  }
}
