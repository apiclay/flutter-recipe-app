import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const forest = Color(0xFF214D3B);
const cream = Color(0xFFFFF9F0);
const coral = Color(0xFFE97760);
const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://127.0.0.1:8787',
);

void main() => runApp(const PantryApp());

class Recipe {
  final String id, title;
  final List<String> ingredients, directions;
  final Uri? source;

  const Recipe(this.id, this.title, this.ingredients,
      this.directions, this.source);

  factory Recipe.fromJson(Map<String, dynamic> json) {
    List<String> strings(dynamic value) => value is List
        ? value.whereType<String>().toList()
        : <String>[];

    final rawUrl = json['sourceUrl'];
    final uri = rawUrl is String ? Uri.tryParse(rawUrl) : null;
    final safeUri = uri != null &&
            (uri.scheme == 'http' || uri.scheme == 'https') &&
            uri.host.isNotEmpty
        ? uri
        : null;

    return Recipe(
      json['id']?.toString() ?? '',
      json['title'] is String ? json['title'] : 'Untitled recipe',
      strings(json['ingredients']),
      strings(json['directions']),
      safeUri,
    );
  }
}

class RecipeResult {
  final int total, collectionSize;
  final List<Recipe> recipes;

  const RecipeResult(this.total, this.collectionSize, this.recipes);

  factory RecipeResult.fromJson(Map<String, dynamic> json) {
    final items = json['recipes'];
    return RecipeResult(
      (json['total'] as num?)?.toInt() ?? 0,
      (json['collectionSize'] as num?)?.toInt() ?? 0,
      items is List
          ? items.whereType<Map<String, dynamic>>()
              .map(Recipe.fromJson).toList()
          : [],
    );
  }
}

class PantryApp extends StatefulWidget {
  final http.Client? client;
  const PantryApp({super.key, this.client});

  @override
  State<PantryApp> createState() => _PantryAppState();
}

class _PantryAppState extends State<PantryApp> {
  late final http.Client client;
  late final bool ownsClient;

  @override
  void initState() {
    super.initState();
    ownsClient = widget.client == null;
    client = widget.client ?? http.Client();
  }

  @override
  void dispose() {
    if (ownsClient) client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Pantry',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: cream,
      colorScheme: ColorScheme.fromSeed(
        seedColor: forest,
        primary: forest,
        secondary: coral,
        surface: cream,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: cream,
        foregroundColor: forest,
      ),
    ),
    home: HomePage(client: client),
  );
}

class HomePage extends StatefulWidget {
  final http.Client client;
  const HomePage({super.key, required this.client});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final searchController = TextEditingController();
  RecipeResult? result;
  String? error;
  String? lastQuery;
  bool loading = false;
  int requestId = 0;

  Future<void> search(String raw) async {
    final q = raw.trim();
    if (q.isEmpty || q.length > 100) {
      setState(() => error = 'Enter 1–100 characters to search.');
      return;
    }
    final id = ++requestId;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      loading = true;
      error = null;
      result = null;
      lastQuery = q;
    });

    try {
      final uri = Uri.parse('$apiBaseUrl/recipes')
          .replace(queryParameters: {'q': q});
      final response = await widget.client.get(uri)
          .timeout(const Duration(seconds: 35));
      if (id != requestId || !mounted) return;
      if (response.statusCode != 200) {
        throw Exception('Recipe service unavailable '
            '(HTTP ${response.statusCode}).');
      }
      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) {
        throw const FormatException('Invalid response');
      }
      setState(() => result = RecipeResult.fromJson(data));
    } catch (_) {
      if (id != requestId || !mounted) return;
      setState(() => error =
          'Could not load recipes. Check the backend and retry.');
    } finally {
      if (id == requestId && mounted) {
        setState(() => loading = false);
      }
    }
  }

  @override
  void dispose() {
    requestId++;
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          const Row(children: [
            Icon(Icons.spa_rounded, color: forest, size: 30),
            SizedBox(width: 8),
            Text('pantry.', style: TextStyle(
                fontSize: 30, fontWeight: FontWeight.w900,
                color: forest)),
            Spacer(),
            CircleAvatar(
              backgroundColor: Color(0xFFFCE6D8),
              child: Icon(Icons.restaurant_menu, color: coral),
            ),
          ]),
          const SizedBox(height: 28),
          const Text('What are we\ncooking today?',
              style: TextStyle(fontSize: 35, height: 1.15,
                  fontWeight: FontWeight.bold, color: forest)),
          const SizedBox(height: 8),
          const Text('Find something delicious to make.',
              style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 22),
          TextField(
            key: const Key('recipeSearch'),
            controller: searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: search,
            decoration: InputDecoration(
              hintText: 'Try pasta or paneer',
              prefixIcon: const Icon(Icons.search, color: forest),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('searchButton'),
            onPressed: loading
                ? null
                : () => search(searchController.text),
            icon: const Icon(Icons.search),
            label: const Text('Find recipes'),
            style: FilledButton.styleFrom(
              backgroundColor: forest,
              padding: const EdgeInsets.all(16),
            ),
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: forest,
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Row(children: [
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('FRESH IDEAS', style: TextStyle(
                      color: Color(0xFFFFC4A9),
                      fontSize: 11, letterSpacing: 2)),
                  SizedBox(height: 8),
                  Text('Good food,\ngood mood.',
                      style: TextStyle(color: Colors.white,
                          fontSize: 23, fontWeight: FontWeight.bold)),
                ],
              )),
              Text('🥕', style: TextStyle(fontSize: 60)),
            ]),
          ),
          const SizedBox(height: 24),
          if (loading)
            const Center(child: CircularProgressIndicator(
                key: Key('loadingIndicator'))),
          if (error != null) ...[
            Text(error!, key: const Key('errorMessage'),
                style: const TextStyle(color: coral)),
            if (lastQuery != null)
              TextButton.icon(
                key: const Key('retryButton'),
                onPressed: () => search(lastQuery!),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
          ],
          if (!loading && error == null && result == null)
            const Text('Search pasta or paneer to explore recipes.'),
          if (result != null) ...[
            Text('${result!.total} matching recipes',
                key: const Key('matchCount'),
                style: const TextStyle(fontSize: 21,
                    fontWeight: FontWeight.bold, color: forest)),
            const SizedBox(height: 12),
            if (result!.recipes.isEmpty)
              const Text('No recipes found. Try another search.'),
            for (final recipe in result!.recipes)
              Card(
                color: Colors.white,
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  key: Key('recipe_${recipe.id}'),
                  contentPadding: const EdgeInsets.all(12),
                  leading: const CircleAvatar(
                    radius: 29,
                    backgroundColor: Color(0xFFFFEBDD),
                    child: Icon(Icons.restaurant, color: coral),
                  ),
                  title: Text(recipe.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, color: forest)),
                  subtitle: Text(
                    recipe.ingredients.isEmpty
                        ? 'View recipe'
                        : recipe.ingredients.take(2).join(' • '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(
                          builder: (_) => DetailPage(recipe: recipe))),
                ),
              ),
          ],
          const SizedBox(height: 20),
          const Center(child: Text('Recipes powered by ApiClay',
              style: TextStyle(fontSize: 12, color: Colors.black45))),
        ],
      ),
    ),
  );
}

class DetailPage extends StatelessWidget {
  final Recipe recipe;
  const DetailPage({super.key, required this.recipe});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Recipe details')),
    body: ListView(
      padding: const EdgeInsets.all(22),
      children: [
        Container(
          height: 130,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFFFEBDD),
            borderRadius: BorderRadius.circular(24),
          ),
          child: const Icon(Icons.ramen_dining,
              color: coral, size: 85),
        ),
        const SizedBox(height: 20),
        Text(recipe.title, style: const TextStyle(
            fontSize: 29, fontWeight: FontWeight.bold, color: forest)),
        const SizedBox(height: 24),
        const Text('Ingredients', style: TextStyle(
            fontSize: 23, fontWeight: FontWeight.bold, color: forest)),
        if (recipe.ingredients.isEmpty)
          const Text('Ingredients not provided.'),
        for (final item in recipe.ingredients)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.check_circle_outline, color: coral),
            title: Text(item),
          ),
        const SizedBox(height: 20),
        const Text("Let's cook!", style: TextStyle(
            fontSize: 23, fontWeight: FontWeight.bold, color: forest)),
        if (recipe.directions.isEmpty)
          const Text('Directions not provided.'),
        for (var i = 0; i < recipe.directions.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: forest,
              child: Text('${i + 1}',
                  style: const TextStyle(color: Colors.white)),
            ),
            title: Text(recipe.directions[i]),
          ),
        if (recipe.source != null) ...[
          const SizedBox(height: 20),
          OutlinedButton.icon(
            key: const Key('sourceButton'),
            onPressed: () async {
              final opened = await launchUrl(
                recipe.source!,
                mode: LaunchMode.externalApplication,
              );
              if (!opened && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not open source link.')),
                );
              }
            },
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open original recipe'),
          ),
        ],
      ],
    ),
  );
}
