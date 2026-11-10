import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:recipe_app/main.dart';

const pastaResponse = {
  'total': 27577,
  'collectionSize': 2231142,
  'recipes': [
    {
      'id': '2142191',
      'title': 'Pasta',
      'ingredients': ['12 lb whole wheat penne', '2 garlic cloves'],
      'directions': ['combine all, bake until cheese melts.'],
      'sourceUrl': 'https://www.food.com/recipe/pasta-246484',
    }
  ],
};

Future<void> submitSearch(
  WidgetTester tester,
  String query,
) async {
  final field = find.byKey(const Key('recipeSearch'));
  await tester.ensureVisible(field);
  await tester.enterText(field, query);
  tester.testTextInput.hide();

  final button = find.byKey(const Key('searchButton'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Search returns live-shaped results and opens details',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final requests = <String>[];

    final client = MockClient((request) async {
      requests.add(request.url.queryParameters['q'] ?? '');
      expect(request.method, 'GET');
      expect(request.url.path, '/recipes');
      return http.Response(
        jsonEncode(pastaResponse),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(PantryApp(client: client));

    // No request should happen on initial launch.
    expect(requests, isEmpty);
    expect(find.text('Search pasta or paneer to explore recipes.'),
        findsOneWidget);

    await submitSearch(tester, 'pasta');

    expect(requests, ['pasta']);
    expect(find.text('27577 matching recipes'), findsOneWidget);

    final card = find.byKey(const Key('recipe_2142191'));
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(find.byType(DetailPage), findsOneWidget);
    expect(find.text('Recipe details'), findsOneWidget);
    expect(find.text('Pasta'), findsOneWidget);
    expect(find.text('Ingredients'), findsOneWidget);

    final ingredient = find.text('12 lb whole wheat penne');
    await tester.ensureVisible(ingredient);
    expect(ingredient, findsOneWidget);

    final direction = find.text(
      'combine all, bake until cheese melts.',
    );
    await tester.ensureVisible(direction);
    expect(direction, findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    final source = find.byKey(const Key('sourceButton'));
    await tester.ensureVisible(source);
    expect(source, findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('27577 matching recipes'), findsOneWidget);
  });

  testWidgets('Empty results, validation, error and retry',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var calls = 0;

    final client = MockClient((request) async {
      calls++;
      final query = request.url.queryParameters['q'];

      if (query == 'paneer') {
        return http.Response(
          jsonEncode({
            'total': 0,
            'collectionSize': 2231142,
            'recipes': [],
          }),
          200,
        );
      }

      if (calls == 2) {
        return http.Response('Unavailable', 503);
      }

      return http.Response(jsonEncode(pastaResponse), 200);
    });

    await tester.pumpWidget(PantryApp(client: client));

    await submitSearch(tester, 'paneer');
    expect(find.text('0 matching recipes'), findsOneWidget);
    expect(
      find.text('No recipes found. Try another search.'),
      findsOneWidget,
    );

    await submitSearch(tester, 'pasta');
    expect(find.byKey(const Key('errorMessage')), findsOneWidget);
    expect(find.byKey(const Key('retryButton')), findsOneWidget);

    final retry = find.byKey(const Key('retryButton'));
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(find.text('27577 matching recipes'), findsOneWidget);
    expect(calls, 3);

    await submitSearch(tester, '   ');
    expect(
      find.text('Enter 1–100 characters to search.'),
      findsOneWidget,
    );
    expect(calls, 3);
  });
}
