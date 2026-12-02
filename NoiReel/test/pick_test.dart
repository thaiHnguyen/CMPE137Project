import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/api/api_client.dart';
import 'package:flutter_application_1/auth/auth_controller.dart';
import 'package:flutter_application_1/auth/auth_scope.dart';
import 'package:flutter_application_1/screens/pick_screen.dart';
import 'package:flutter_application_1/theme/noireel_theme.dart';

/// A pretend server for Pick for me (user `thai`, token `tok`). Calm has
/// no opposite, so it can't be regulated
class FakePickServer {
  FakePickServer({this.titleCount = 3});

  final int titleCount;
  final pickQueries = <Map<String, String>>[]; // GET /pick query strings
  final pickTokens = <String?>[];
  final favoritePuts = <int>[];
  final listPuts = <List<Object?>>[];
  final favorites = <int>{};

  static const moods = [
    {
      'moodId': 1,
      'name': 'Hopeful',
      'counterMoodIds': [2],
    },
    {
      'moodId': 2,
      'name': 'Gloomy',
      'counterMoodIds': [1],
    },
    {
      'moodId': 3,
      'name': 'Happy',
      'counterMoodIds': [4],
    },
    {
      'moodId': 4,
      'name': 'Melancholy',
      'counterMoodIds': [3],
    },
    {'moodId': 5, 'name': 'Calm', 'counterMoodIds': <int>[]},
  ];

  Map<String, Object?> pickTitle(int i) => {
    'titleId': i,
    'type': i == 2 ? 'tv' : 'movie',
    'name': 'Pick $i',
    'year': 2000 + i,
    'posterUrl': null,
    'runtimeMin': i == 2 ? 45 : 121,
    'seasons': i == 2 ? 2 : null,
    'episodes': i == 2 ? 16 : null,
    'makers': [i == 2 ? 'A Creator' : 'Takeshi Kitano'],
    'primaryMood': {'moodId': 3, 'name': 'Happy', 'colorHex': '#EB6661'},
  };

  Map<String, Object?> status(int id) => {
    'titleId': id,
    'favorite': favorites.contains(id),
    'watchlist': false,
    'logged': false,
    'entry': {
      'watchedOn': null,
      'stars': null,
      'review': null,
      'spoiler': false,
      'moodIds': <int>[],
    },
  };

  late final client = MockClient((req) async {
    // UTF-8 with a charset, like the real server
    http.Response json(int code, Object body) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      code,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    final path = req.url.path;
    final route = '${req.method} $path';

    if (path.startsWith('/me/') &&
        req.headers['Authorization'] != 'Bearer tok') {
      return json(401, {'error': 'unauthorized', 'message': 'Log in.'});
    }
    if (route == 'GET /moods') return json(200, {'moods': moods});
    if (route == 'GET /pick') {
      pickQueries.add(req.url.queryParameters);
      pickTokens.add(req.headers['Authorization']);
      final mood = moods.firstWhere(
        (m) => '${m['moodId']}' == req.url.queryParameters['mood'],
      );
      return json(200, {
        'mood': mood,
        'mode': req.url.queryParameters['mode'],
        'targetMoodIds': [3],
        'titles': [for (var i = 1; i <= titleCount; i++) pickTitle(i)],
      });
    }
    final titleMatch = RegExp(r'^/me/titles/(\d+)(/favorite)?$')
        .firstMatch(path);
    if (titleMatch != null) {
      final id = int.parse(titleMatch.group(1)!);
      if (req.method == 'PUT' && titleMatch.group(2) != null) {
        favoritePuts.add(id);
        favorites.add(id);
      }
      return json(200, status(id));
    }
    if (route == 'GET /me/lists') {
      return json(200, {
        'lists': [
          {'listId': 7, 'name': 'Rainy day', 'entryCount': 0},
        ],
      });
    }
    if (route == 'GET /me/lists/7') {
      return json(200, {
        'list': {'listId': 7, 'name': 'Rainy day', 'entries': <Object>[]},
      });
    }
    if (route == 'PUT /me/lists/7') {
      listPuts.add((jsonDecode(req.body) as Map)['titleIds'] as List<Object?>);
      return json(200, {
        'list': {'listId': 7, 'name': 'Rainy day', 'entries': <Object>[]},
      });
    }
    return http.Response('Route not found', 404);
  });

  ApiClient get api => ApiClient(baseUrl: 'http://test', client: client);
}

const _user = Session(token: 'tok', userId: 1, username: 'thai', role: 'user');

void main() {
  Future<FakePickServer> pumpPick(
    WidgetTester tester, {
    FakePickServer? server,
    Session? session = _user,
  }) async {
    server ??= FakePickServer();
    // A phone-sized screen
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      AuthScope(
        auth: AuthController(server.api, session),
        child: MaterialApp(
          theme: NoiReelPalette.defaultTheme.toThemeData(),
          home: PickScreen(api: server.api),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return server;
  }

  /// Start -> Melancholy, [mode], Under 2 hours -> Show my picks
  Future<void> answer(
    WidgetTester tester, {
    String mode = 'Stay with it',
  }) async {
    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Melancholy'));
    await tester.pump();
    await tester.tap(find.text(mode));
    await tester.pump();
    await tester.ensureVisible(find.text('Under 2 hours'));
    await tester.tap(find.text('Under 2 hours'));
    await tester.pump();
    await tester.ensureVisible(find.text('Show my picks'));
    await tester.tap(find.text('Show my picks'));
    await tester.pumpAndSettle();
  }

  Future<void> tapNext(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Next'));
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
  }

  ElevatedButton button(WidgetTester tester, String label) =>
      tester.widget<ElevatedButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(ElevatedButton),
        ),
      );

  testWidgets('Manual shows the description and Start; Automatic is next', (
    tester,
  ) async {
    await pumpPick(tester);

    expect(find.text('Manual'), findsOneWidget);
    expect(find.text('Automatic'), findsOneWidget);
    expect(find.text('Pick for me'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);

    await tester.tap(find.text('Automatic'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Coming soon'), findsOneWidget);
  });

  testWidgets('Show my picks waits for all three answers', (tester) async {
    await pumpPick(tester);
    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(find.text('How do you feel?'), findsOneWidget);
    expect(button(tester, 'Show my picks').onPressed, isNull);

    await tester.tap(find.text('Melancholy'));
    await tester.pump();
    expect(find.text('Titles that feel Happy instead'), findsOneWidget);
    await tester.tap(find.text('Regulate it'));
    await tester.pump();
    expect(button(tester, 'Show my picks').onPressed, isNull);

    await tester.ensureVisible(find.text('Any length'));
    await tester.tap(find.text('Any length'));
    await tester.pump();
    expect(button(tester, 'Show my picks').onPressed, isNotNull);
  });

  testWidgets("a mood with no opposite can't be regulated", (tester) async {
    await pumpPick(tester);
    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Calm'));
    await tester.pump();
    expect(find.text('Calm has no opposite mood yet'), findsOneWidget);
    await tester.tap(find.text('Regulate it'));
    await tester.pump();
    expect(find.text('Titles that feel Calm'), findsOneWidget);

    await tester.ensureVisible(find.text('Any length'));
    await tester.tap(find.text('Any length'));
    await tester.pump();
    expect(button(tester, 'Show my picks').onPressed, isNull); // no mode
  });

  testWidgets('the answers go to GET /pick, with the login', (tester) async {
    final server = await pumpPick(tester);
    await answer(tester, mode: 'Regulate it');

    expect(server.pickQueries.single, {
      'mood': '4',
      'mode': 'regulate',
      'minutes': '120',
    });
    expect(server.pickTokens.single, 'Bearer tok');
  });

  testWidgets('the queue shows one pick at a time with its info', (
    tester,
  ) async {
    await pumpPick(tester);
    await answer(tester);

    expect(find.text('PICK 1 OF 3'), findsOneWidget);
    expect(find.text('Pick 1 (2001)'), findsOneWidget);
    expect(find.text('Directed by: Takeshi Kitano  ·  2h 1m'), findsOneWidget);
    expect(find.text('Happy'), findsOneWidget); // the mood tag
    expect(find.byTooltip('Add to Favorites'), findsOneWidget);
    expect(find.byTooltip('Add to a list'), findsOneWidget);
    expect(find.byTooltip('Add to Watchlist'), findsOneWidget);
    expect(find.text('Pick 2 (2002)'), findsNothing);
  });

  testWidgets('Next asks first; Stay keeps the pick', (tester) async {
    await pumpPick(tester);
    await answer(tester);

    await tapNext(tester);
    expect(find.text('Skip this title?'), findsOneWidget);
    expect(
      find.text('You can\'t come back to "Pick 1" once you move on.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.text('Pick 1 (2001)'), findsOneWidget);

    await tapNext(tester);
    await tester.tap(find.text('Next').last); // the dialog's
    await tester.pumpAndSettle();
    expect(find.text('PICK 2 OF 3'), findsOneWidget);
    expect(find.text('Pick 2 (2002)'), findsOneWidget);
    expect(
      find.text('Created by: A Creator  ·  2 seasons  ·  45m episodes'),
      findsOneWidget,
    );
  });

  testWidgets('the last pick has no Next', (tester) async {
    await pumpPick(tester, server: FakePickServer(titleCount: 1));
    await answer(tester);

    expect(find.text("That's the last pick in this queue."), findsOneWidget);
    expect(button(tester, 'Next').onPressed, isNull);
  });

  testWidgets('the heart adds to Favorites', (tester) async {
    final server = await pumpPick(tester);
    await answer(tester);

    await tester.tap(find.byTooltip('Add to Favorites'));
    await tester.pumpAndSettle();
    expect(server.favoritePuts, [1]);
    expect(find.byTooltip('Remove from Favorites'), findsOneWidget);
  });

  testWidgets('+ adds the pick to a list', (tester) async {
    final server = await pumpPick(tester);
    await answer(tester);

    await tester.tap(find.byTooltip('Add to a list'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rainy day'));
    await tester.pumpAndSettle();

    expect(server.listPuts.single, [1]);
    expect(find.text('Added to "Rainy day".'), findsOneWidget);
  });

  testWidgets('a guest is asked to sign in to save', (tester) async {
    final server = await pumpPick(tester, session: null);
    await answer(tester);
    expect(server.pickTokens.single, isNull);

    await tester.tap(find.byTooltip('Add to Watchlist'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in needed'), findsOneWidget);
  });

  testWidgets('Cancel goes back to Manual', (tester) async {
    await pumpPick(tester);
    await answer(tester);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('How do you feel?'), findsNothing);
  });

  testWidgets('Finish goes back to Manual too', (tester) async {
    await pumpPick(tester);
    await answer(tester);

    await tester.ensureVisible(find.text('Finish'));
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Queue finished.'), findsOneWidget);
  });

  testWidgets('no matches offers to change the answers', (tester) async {
    await pumpPick(tester, server: FakePickServer(titleCount: 0));
    await answer(tester);

    expect(find.textContaining('Nothing matches'), findsOneWidget);
    await tester.tap(find.text('Change answers'));
    await tester.pumpAndSettle();
    expect(find.text('How do you feel?'), findsOneWidget);
  });
}