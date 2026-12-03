import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'profile_section.dart';

const _inventoryKey = 'nutromi.inventory.v1';
const _api = NutromiApi();

const _allergyApiIds = {
  'milk': 'milk',
  'egg': 'egg',
  'fish': 'fish',
  'crustaceans': 'shellfish',
  'mollusks': 'shellfish',
  'peanut': 'peanut',
  'tree_nuts': 'tree_nut',
  'wheat': 'wheat',
  'soy': 'soy',
  'sesame': 'sesame',
};

const _mealTypes = {
  'main': 'Main dish',
  'breakfast': 'Breakfast',
  'snack': 'Snack',
  'dessert': 'Dessert',
  'drink': 'Drink',
  'sauce': 'Sauce',
  'bread': 'Bread',
};

const _mealPhotos = {
  'main': 'main.png',
  'breakfast': 'breakfast.png',
  'snack': 'snack.png',
  'dessert': 'dessert.png',
  'drink': 'drink.png',
  'sauce': 'sauce.png',
  'bread': 'bread.png',
};

typedef _SavedRecipe = ({String name, String? mealType});
typedef _RecipeFilters = ({double? budget, int? minutes, String? mealType});

IconData _mealIcon(String? type) => switch (type) {
  'breakfast' => Icons.wb_sunny_rounded,
  'main' => Icons.restaurant_rounded,
  'snack' => Icons.apple_rounded,
  'dessert' => Icons.cake_rounded,
  'drink' => Icons.local_drink_rounded,
  'sauce' => Icons.water_drop_rounded,
  'bread' => Icons.bakery_dining_rounded,
  _ => Icons.grid_view_rounded,
};

num? _validServings(Object? value) =>
    value is num && value.isFinite && value > 0 ? value : null;

class _MealPhoto extends StatelessWidget {
  const _MealPhoto({required this.mealType});

  final String? mealType;

  @override
  Widget build(BuildContext context) {
    final photo = _mealPhotos[mealType];
    const placeholder = ColoredBox(
      color: Color(0xFFF4EBDC),
      child: Center(
        child: Icon(Icons.restaurant_rounded, color: Color(0xFF527A43)),
      ),
    );

    if (photo == null) return placeholder;

    return Image.asset(
      'assets/recipes/$photo',
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stack) => placeholder,
    );
  }
}

Widget _thumbnail(String? mealType) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: SizedBox(
      width: 50,
      height: 50,
      child: _MealPhoto(mealType: mealType),
    ),
  );
}

Future<({List<String> ids, Set<String> useSoonIds, int unlinked})>
_readPantry() async {
  final saved = await SharedPreferencesAsync().getString(_inventoryKey);
  final rows = saved == null ? const [] : jsonDecode(saved) as List;
  final ids = <String>{};
  final useSoonIds = <String>{};
  var unlinked = 0;

  for (final row in rows.cast<Map<String, dynamic>>()) {
    final id = row['apiIngredientId'];
    if (id is String && id.isNotEmpty) {
      ids.add(id);
      if (row['status'] == 'useSoon') useSoonIds.add(id);
    } else {
      unlinked++;
    }
  }

  return (ids: ids.toList(), useSoonIds: useSoonIds, unlinked: unlinked);
}

class _FavoriteRecipesStore {
  static const _key = 'nutromi.favoriteRecipes.v1';
  static final _storage = SharedPreferencesAsync();
  static Future<void> _pendingWrite = Future<void>.value();

  static Future<Map<int, _SavedRecipe>> _readSaved() async {
    final saved = await _storage.getString(_key);
    if (saved == null) return {};

    final entries = jsonDecode(saved) as Map<String, dynamic>;
    final recipes = <int, _SavedRecipe>{};

    for (final entry in entries.entries) {
      final id = int.tryParse(entry.key);
      if (id == null) continue;

      final value = entry.value;
      if (value is String) {
        recipes[id] = (name: value, mealType: null);
      } else if (value is Map<String, dynamic> && value['name'] is String) {
        final mealType = value['meal_type'];
        recipes[id] = (
          name: value['name'] as String,
          mealType: mealType is String ? mealType : null,
        );
      }
    }

    return recipes;
  }

  static Future<Map<int, _SavedRecipe>> read() async {
    await _pendingWrite;
    return _readSaved();
  }

  static Future<Map<int, _SavedRecipe>> setSaved(
    int id, {
    _SavedRecipe? recipe,
  }) {
    final write = _pendingWrite.then((_) async {
      final saved = await _readSaved();

      if (recipe == null) {
        saved.remove(id);
      } else {
        saved[id] = recipe;
      }

      final data = {
        for (final entry in saved.entries)
          '${entry.key}': {
            'name': entry.value.name,
            'meal_type': entry.value.mealType,
          },
      };

      await _storage.setString(_key, jsonEncode(data));
      return saved;
    });

    _pendingWrite = write.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return write;
  }
}

class CatalogIngredient {
  const CatalogIngredient({required this.id, required this.name});

  final String id;
  final String name;
}

class NutromiApi {
  const NutromiApi({this.client});

  final http.Client? client;
  static const _host = 'nutromi-api.onrender.com';
  static const _timeout = Duration(seconds: 90);

  Future<Map<String, dynamic>> _request(
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.https(_host, path, query);
    final http.Response response;

    if (body == null) {
      response = await (client?.get(uri) ?? http.get(uri)).timeout(_timeout);
    } else {
      const headers = {'Content-Type': 'application/json; charset=utf-8'};
      final content = jsonEncode(body);

      response = await (client?.post(uri, headers: headers, body: content) ??
              http.post(uri, headers: headers, body: content))
          .timeout(_timeout);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _ApiException(response.statusCode);
    }

    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<List<CatalogIngredient>> ingredients(String query) async {
    final data = await _request(
      '/ingredients',
      query: {'q': query.trim(), 'limit': '20'},
    );

    return [
      for (final item in (data['items'] as List).cast<Map<String, dynamic>>())
        CatalogIngredient(
          id: item['id'] as String,
          name: item['name_en'] as String? ?? item['name_es'] as String,
        ),
    ];
  }

  Future<List<Map<String, dynamic>>> recommendations({
    required List<String> pantry,
    double? budget,
    int? minutes,
    String? diet,
    String? goal,
    List<String> restrictions = const [],
    List<String>? mealTypes,
    List<int> likedRecipeIds = const [],
    int limit = 5,
  }) async {
    final data = await _request(
      '/recommendations',
      body: {
        'pantry': pantry,
        'max_budget_usd': ?budget,
        'max_time_min': ?minutes,
        'diet': ?diet,
        'goal': ?goal,
        if (restrictions.isNotEmpty) 'restrictions': restrictions,
        'meal_type': ?mealTypes,
        'limit': limit,
        if (likedRecipeIds.isNotEmpty) ...{
          'model': 'ltr',
          'liked_recipe_ids': likedRecipeIds,
        },
      },
    );

    return (data['results'] as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> recipe(int id, List<String> pantry) {
    return _request(
      '/recipes/$id',
      query: pantry.isEmpty ? null : {'pantry': pantry.join(',')},
    );
  }
}

class _ApiException implements Exception {
  const _ApiException(this.status);

  final int status;
}

String _errorMessage(Object error) {
  if (error is TimeoutException) {
    return 'The server is taking too long. Try again in a moment.';
  }
  if (error is _ApiException && error.status == 422) {
    return 'The server rejected the ingredients or filters. '
        'Check your pantry and try again.';
  }
  return 'Could not reach Nutromi. Check your connection and try again.';
}

void _showFavoritesError(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Could not update your favorite recipes.')),
  );
}

void _showRecipe(
  BuildContext context,
  NutromiApi api,
  int id,
  List<String> pantry,
) {
  final detail = api.recipe(id, pantry);
  showDialog<void>(
    context: context,
    builder: (_) => _RecipeDetail(detail: detail),
  );
}

Future<CatalogIngredient?> pickNutromiIngredient(
  BuildContext context, {
  String initialQuery = '',
  NutromiApi api = _api,
}) {
  return showDialog<CatalogIngredient>(
    context: context,
    builder: (_) => _IngredientPicker(initialQuery: initialQuery, api: api),
  );
}

class _IngredientPicker extends StatefulWidget {
  const _IngredientPicker({required this.initialQuery, required this.api});

  final String initialQuery;
  final NutromiApi api;

  @override
  State<_IngredientPicker> createState() => _IngredientPickerState();
}

class _IngredientPickerState extends State<_IngredientPicker> {
  late final TextEditingController _query;
  late Future<List<CatalogIngredient>> _results;

  @override
  void initState() {
    super.initState();
    _query = TextEditingController(text: widget.initialQuery);
    _results = widget.api.ingredients(_query.text);
  }

  void _search() {
    setState(() {
      _results = widget.api.ingredients(_query.text);
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = (media.size.height - media.viewInsets.bottom - 220)
        .clamp(110.0, 320.0)
        .toDouble();

    return AlertDialog(
      title: const Text('Link an ingredient'),
      content: SizedBox(
        width: 390,
        height: height,
        child: Column(
          children: [
            TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Search in English or Spanish',
                suffixIcon: IconButton(
                  tooltip: 'Search ingredient catalog',
                  icon: const Icon(Icons.search),
                  onPressed: _search,
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<CatalogIngredient>>(
                future: _results,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(
                      child: Text(
                        'Loading the catalog… The server may be waking up.',
                      ),
                    );
                  }

                  if (snapshot.hasError) {
                    return Center(child: Text(_errorMessage(snapshot.error!)));
                  }

                  final items = snapshot.data!;
                  if (items.isEmpty) {
                    return const Center(
                      child: Text('No matches. Try a shorter ingredient name.'),
                    );
                  }

                  return ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return ListTile(
                        title: Text(item.name),
                        onTap: () => Navigator.pop(context, item),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

class RecipesSection extends StatefulWidget {
  const RecipesSection({super.key, this.api = _api});

  final NutromiApi api;

  @override
  State<RecipesSection> createState() => _RecipesSectionState();
}

class _RecipesSectionState extends State<RecipesSection> {
  final _details = <int, Future<Map<String, dynamic>>>{};

  double? _budget;
  int? _minutes;
  String? _mealType;
  String? _error;

  List<String> _pantry = [];
  Set<String> _useSoonIds = {};
  List<Map<String, dynamic>>? _recipes;
  Map<int, _SavedRecipe>? _favorites;

  int _unlinked = 0;
  bool _loadingPantry = true;
  bool _searching = false;
  bool _savingFavorite = false;

  @override
  void initState() {
    super.initState();
    _loadPantry();
    _loadFavorites();
  }

  Future<void> _loadPantry() async {
    try {
      final pantry = await _readPantry();
      if (!mounted) return;

      setState(() {
        _pantry = pantry.ids;
        _useSoonIds = pantry.useSoonIds;
        _unlinked = pantry.unlinked;
        _loadingPantry = false;
        _error = null;
      });

      if (_pantry.isNotEmpty) {
        await _search(mealType: null);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingPantry = false;
        _error = 'Could not read your fridge.';
      });
    }
  }

  Future<void> _loadFavorites() async {
    try {
      final saved = await _FavoriteRecipesStore.read();
      if (mounted) setState(() => _favorites = saved);
    } catch (_) {
      if (mounted) _showFavoritesError(context);
    }
  }

  Future<void> _toggleFavorite(int id, _SavedRecipe recipe) async {
    if (_savingFavorite) return;

    setState(() => _savingFavorite = true);
    try {
      final saved = _favorites ?? await _FavoriteRecipesStore.read();
      final updated = await _FavoriteRecipesStore.setSaved(
        id,
        recipe: saved.containsKey(id) ? null : recipe,
      );

      if (mounted) setState(() => _favorites = updated);
    } catch (_) {
      if (mounted) _showFavoritesError(context);
    } finally {
      if (mounted) setState(() => _savingFavorite = false);
    }
  }

  Future<void> _openFilters() async {
    final options = await showModalBottomSheet<_RecipeFilters>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFFFFFAF0),
      builder: (_) => _RecipeFilterSheet(
        initial: (budget: _budget, minutes: _minutes, mealType: _mealType),
        linked: _pantry.length,
        unlinked: _unlinked,
      ),
    );

    if (!mounted || options == null) return;
    _budget = options.budget;
    _minutes = options.minutes;
    await _search(mealType: options.mealType);
  }

  Future<void> _search({required String? mealType}) async {
    if (_searching || _pantry.isEmpty) return;

    setState(() {
      _searching = true;
      _mealType = mealType;
      _error = null;
      _recipes = null;
      _details.clear();
    });

    try {
      final profile = await NutromiProfileStore.load();
      final preferences =
          (profile['preferences'] as List?)?.whereType<String>() ??
          const <String>[];
      final dietaryRestrictions =
          (profile['dietaryRestrictions'] as List?)?.whereType<String>() ??
          const <String>[];
      final allergies =
          (profile['allergies'] as List?)?.whereType<String>() ??
          const <String>[];

      final restrictions = allergies
          .map((id) => _allergyApiIds[id])
          .whereType<String>()
          .toSet()
          .toList();

      final vegan =
          dietaryRestrictions.contains('vegan') || preferences.contains('vegan');
      final vegetarian = preferences.contains('vegetarian');
      final diet = vegan ? 'vegan' : (vegetarian ? 'vegetarian' : null);

      final favorites = await _FavoriteRecipesStore.read().onError<Object>(
        (error, stackTrace) => <int, _SavedRecipe>{},
      );
      if (!mounted) return;

      final likedRecipeIds = favorites.keys.toList().reversed.take(100).toList();

      final recipes = await widget.api.recommendations(
        pantry: _pantry,
        budget: _budget,
        minutes: _minutes,
        diet: diet,
        goal: preferences.contains('high_protein') ? 'high_protein' : null,
        restrictions: restrictions,
        mealTypes: mealType == null ? null : [mealType],
        likedRecipeIds: likedRecipeIds,
        limit: _useSoonIds.isEmpty ? 5 : 20,
      );

      if (mounted) {
        setState(() => _recipes = _prioritizeUseSoon(recipes));
      }
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  List<Map<String, dynamic>> _prioritizeUseSoon(
    List<Map<String, dynamic>> recipes,
  ) {
    if (_useSoonIds.isEmpty) return recipes;

    final ranked = [
      for (final (index, recipe) in recipes.indexed)
        (
          index: index,
          recipe: recipe,
          matches: (recipe['have_ingredients'] as List? ?? const [])
              .whereType<String>()
              .toSet()
              .intersection(_useSoonIds)
              .length,
        ),
    ];

    ranked.sort((a, b) {
      final priority = b.matches.compareTo(a.matches);
      return priority == 0 ? a.index.compareTo(b.index) : priority;
    });

    return ranked.take(5).map((entry) => entry.recipe).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonal(
          onPressed: _loadingPantry || _searching ? null : _openFilters,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFF0F1E4),
            foregroundColor: const Color(0xFF514136),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          child: const Row(
            children: [
              Icon(Icons.search_rounded),
              SizedBox(width: 10),
              Expanded(child: Text('Search recipes…')),
              Icon(Icons.tune_rounded),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _categoryChip(null, 'All'),
              for (final entry in _mealTypes.entries)
                _categoryChip(entry.key, entry.value),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(Icons.eco_rounded, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Recommended for You',
                style: theme.textTheme.titleLarge,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_loadingPantry || _searching) const LinearProgressIndicator(),
        if (_error != null) Text(_error!),
        if (!_loadingPantry && _pantry.isEmpty && _error == null)
          const Text('Link an ingredient in My Fridge to get recommendations.'),
        if (_recipes?.isEmpty ?? false)
          const Text(
            'No recipes matched. Try a different category or adjust the filters.',
          ),
        if (_recipes case final recipes? when recipes.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 10.0;
              final width = constraints.maxWidth;
              final cardWidth = width < 300 ? width : (width - gap) / 2;

              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final recipe in recipes)
                    SizedBox(width: cardWidth, child: _recipeCard(recipe)),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _categoryChip(String? type, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: Icon(_mealIcon(type), size: 17),
        label: Text(label),
        selected: _mealType == type,
        onSelected: _loadingPantry || _searching || _pantry.isEmpty
            ? null
            : (selected) {
                final next = selected ? type : null;
                if (_mealType != next) _search(mealType: next);
              },
      ),
    );
  }

  Future<Map<String, dynamic>> _detailsFor(int id) {
    return _details.putIfAbsent(id, () => widget.api.recipe(id, _pantry));
  }

  Widget _calories(Map<String, dynamic> recipe, int id) {
    final nutrition = recipe['nutrition_per_serving'];
    final kcal = nutrition is Map ? nutrition['kcal'] : null;

    if (recipe['nutrition_reliable'] != true ||
        kcal is! num ||
        !kcal.isFinite ||
        kcal < 0) {
      return const _RecipeMetric(
        Icons.local_fire_department_rounded,
        'kcal unavailable',
      );
    }

    Widget metric(num? servings) {
      final total = servings == null ? null : kcal * servings;
      final label = total != null && total.isFinite
          ? '${total.round()} kcal total'
          : '${kcal.round()} kcal / serving';

      return _RecipeMetric(Icons.local_fire_department_rounded, label);
    }

    final servings = _validServings(recipe['servings']);
    if (servings != null) return metric(servings);

    return FutureBuilder<Map<String, dynamic>>(
      future: _detailsFor(id),
      builder: (context, snapshot) {
        return metric(_validServings(snapshot.data?['servings']));
      },
    );
  }

  Widget _recipeCard(Map<String, dynamic> recipe) {
    final id = recipe['recipe_id'] as int;
    final name = recipe['name'] as String;
    final mealType = recipe['meal_type'] as String?;
    final isFavorite = _favorites?.containsKey(id) ?? false;
    final price = recipe['missing_cost_usd'] as num?;
    final coverage = recipe['price_coverage'] as num?;
    final why = (recipe['why'] as Map?)?['en'];
    final minutes = recipe['total_time_min'];

    final missing = (recipe['missing_ingredients'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((item) => item['name_en'] ?? item['name_es'] ?? item['id'])
        .whereType<String>();
    final have = (recipe['have_ingredients'] as List? ?? const [])
        .whereType<String>()
        .map((name) => name.replaceAll('_', ' '));
    final ingredients = {...have, ...missing}.join(', ');

    void openRecipe() {
      final cached = _details[id];
      final detail = cached == null
          ? widget.api.recipe(id, _pantry)
          : cached.onError<Object>(
              (error, stack) => widget.api.recipe(id, _pantry),
            );

      showDialog<void>(
        context: context,
        builder: (_) => _RecipeDetail(
          detail: detail,
          summary: [
            if (price != null)
              'Estimated extra cost: ~USD ${price.toStringAsFixed(2)}',
            if (coverage != null && coverage < 1) 'Price partially estimated',
            if (why is String) why,
          ],
        ),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: const Color(0xFFFFFEFA),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _MealPhoto(mealType: mealType),
                Positioned(
                  top: 8,
                  left: 8,
                  right: 52,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFFE9F2DC),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_mealIcon(mealType), size: 14),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                _mealTypes[mealType] ?? 'Recipe',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: IconButton(
                    tooltip: isFavorite
                        ? 'Remove from favorites'
                        : 'Save to favorites',
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xD9FFFAF0),
                      foregroundColor: Theme.of(context).colorScheme.primary,
                    ),
                    icon: Icon(
                      isFavorite ? Icons.favorite : Icons.favorite_border,
                    ),
                    onPressed: _savingFavorite
                        ? null
                        : () => _toggleFavorite(
                            id,
                            (name: name, mealType: mealType),
                          ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (ingredients.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    ingredients,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _calories(recipe, id),
                    if (minutes is num)
                      _RecipeMetric(
                        Icons.schedule_rounded,
                        '${minutes.round()} min',
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  onPressed: openRecipe,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE9F2DC),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('View Recipe'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecipeMetric extends StatelessWidget {
  const _RecipeMetric(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 4),
        Flexible(
          child: Text(label, style: Theme.of(context).textTheme.labelSmall),
        ),
      ],
    );
  }
}

class _RecipeFilterSheet extends StatefulWidget {
  const _RecipeFilterSheet({
    required this.initial,
    required this.linked,
    required this.unlinked,
  });

  final _RecipeFilters initial;
  final int linked;
  final int unlinked;

  @override
  State<_RecipeFilterSheet> createState() => _RecipeFilterSheetState();
}

class _RecipeFilterSheetState extends State<_RecipeFilterSheet> {
  final _form = GlobalKey<FormState>();
  double? _budget;
  int? _minutes;
  String? _mealType;

  @override
  void initState() {
    super.initState();
    _mealType = widget.initial.mealType;
  }

  void _apply() {
    final form = _form.currentState!;
    if (!form.validate()) return;
    form.save();

    Navigator.pop(context, (
      budget: _budget,
      minutes: _minutes,
      mealType: _mealType,
    ));
  }

  double? _parseBudget(String? value) =>
      double.tryParse((value ?? '').trim().replaceAll(',', '.'));

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Search recipes',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text('${widget.linked} linked ingredient(s) in My Fridge'),
            if (widget.unlinked > 0)
              Text(
                '${widget.unlinked} item(s) still need to be linked in My Fridge.',
              ),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: widget.initial.budget?.toString(),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Extra budget (USD, optional)',
              ),
              validator: (value) {
                if ((value ?? '').trim().isEmpty) return null;
                final amount = _parseBudget(value);
                return amount == null || !amount.isFinite || amount < 0
                    ? 'Enter a number of 0 or more'
                    : null;
              },
              onSaved: (value) => _budget = _parseBudget(value),
            ),
            TextFormField(
              initialValue: widget.initial.minutes?.toString(),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Max time (min, optional)',
              ),
              validator: (value) {
                final input = (value ?? '').trim();
                if (input.isEmpty) return null;
                final amount = int.tryParse(input);
                return amount == null || amount <= 0
                    ? 'Enter a positive whole number'
                    : null;
              },
              onSaved: (value) => _minutes = int.tryParse((value ?? '').trim()),
            ),
            DropdownButtonFormField<String>(
              initialValue: _mealType,
              decoration: const InputDecoration(
                labelText: 'Meal type (optional)',
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('Any meal')),
                for (final entry in _mealTypes.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => setState(() => _mealType = value),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: widget.linked == 0 ? null : _apply,
              child: const Text('Apply and search'),
            ),
          ],
        ),
      ),
    );
  }
}

class SavedRecipesSection extends StatefulWidget {
  const SavedRecipesSection({
    super.key,
    this.api = _api,
    this.preview = false,
  });

  final NutromiApi api;
  final bool preview;

  @override
  State<SavedRecipesSection> createState() => _SavedRecipesSectionState();
}

class _SavedRecipesSectionState extends State<SavedRecipesSection> {
  late Future<Map<int, _SavedRecipe>> _favorites;
  String _query = '';
  bool _removing = false;

  @override
  void initState() {
    super.initState();
    _favorites = _FavoriteRecipesStore.read();
  }

  Future<void> _remove(int id) async {
    if (_removing) return;

    setState(() => _removing = true);
    try {
      final updated = await _FavoriteRecipesStore.setSaved(id);
      if (mounted) {
        setState(() {
          _favorites = Future.value(updated);
        });
      }
    } catch (_) {
      if (mounted) _showFavoritesError(context);
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  Future<void> _open(int id) async {
    var pantry = const <String>[];
    try {
      pantry = (await _readPantry()).ids;
    } catch (_) {
      // Recipe details can load without pantry data.
    }

    if (mounted) _showRecipe(context, widget.api, id, pantry);
  }

  Future<void> _seeAll() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFFFFFAF0),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: 0.85,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: SavedRecipesSection(api: widget.api),
          ),
        ),
      ),
    );

    if (mounted) {
      setState(() {
        _favorites = _FavoriteRecipesStore.read();
      });
    }
  }

  Widget _previewCard(MapEntry<int, _SavedRecipe> entry) {
    final recipe = entry.value;

    return SizedBox(
      width: 142,
      child: Card(
        color: const Color(0xFFFFFAF0),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(entry.key),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 82,
                child: _MealPhoto(mealType: recipe.mealType),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      recipe.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      color: const Color(0xFFE9F2DC),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<Map<int, _SavedRecipe>>(
          future: _favorites,
          builder: (context, snapshot) {
            final saved = snapshot.data ?? const <int, _SavedRecipe>{};
            final matches = saved.entries
                .where(
                  (entry) => entry.value.name.toLowerCase().contains(_query),
                )
                .toList()
                .reversed;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.favorite_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Favorite Recipes',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    if (widget.preview && saved.isNotEmpty)
                      TextButton(
                        onPressed: _seeAll,
                        child: const Text('See all'),
                      )
                    else if (snapshot.hasData)
                      Text('${saved.length}'),
                  ],
                ),
                const SizedBox(height: 12),
                if (snapshot.hasError)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _favorites = _FavoriteRecipesStore.read();
                      });
                    },
                    child: const Text('Could not load favorites. Try again'),
                  )
                else if (!snapshot.hasData)
                  const LinearProgressIndicator()
                else if (saved.isEmpty)
                  const Text(
                    'Tap the heart on a recipe in Recipes to save it here.',
                  )
                else if (widget.preview)
                  SizedBox(
                    height: 148,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final entry in matches.take(3)) _previewCard(entry),
                      ],
                    ),
                  )
                else ...[
                  TextField(
                    onChanged: (value) {
                      setState(() => _query = value.trim().toLowerCase());
                    },
                    decoration: const InputDecoration(
                      hintText: 'Search saved recipes',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      filled: true,
                      fillColor: Color(0xFFFFFAF0),
                      isDense: true,
                    ),
                  ),
                  if (matches.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text('No saved recipes match your search.'),
                    ),
                  for (final entry in matches)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: _thumbnail(entry.value.mealType),
                      title: Text(entry.value.name),
                      onTap: () => _open(entry.key),
                      trailing: IconButton(
                        tooltip: 'Remove from favorites',
                        color: theme.colorScheme.primary,
                        icon: const Icon(Icons.favorite),
                        onPressed: _removing ? null : () => _remove(entry.key),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RecipeDetail extends StatelessWidget {
  const _RecipeDetail({required this.detail, this.summary = const []});

  final Future<Map<String, dynamic>> detail;
  final List<String> summary;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: detail,
      builder: (context, snapshot) {
        final data = snapshot.data;

        return AlertDialog(
          title: Text(data?['name'] as String? ?? 'Recipe'),
          scrollable: true,
          content: snapshot.hasError
              ? Text(_errorMessage(snapshot.error!))
              : data == null
              ? const Text('Loading recipe…')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (summary.isNotEmpty) ...[
                      for (final line in summary) Text(line),
                      const SizedBox(height: 12),
                    ],
                    const Text(
                      'Ingredients',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    for (final ingredient in (data['ingredients'] as List)
                        .cast<Map<String, dynamic>>())
                      Text(
                        '${ingredient['original_text'] ?? ingredient['name_en']}'
                        '${ingredient['in_pantry'] == false ? ' · Missing' : ''}',
                      ),
                    const SizedBox(height: 12),
                    const Text(
                      'Instructions',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    for (final (index, step) in (data['instructions'] as List)
                        .indexed)
                      Text('${index + 1}. $step'),
                    if (data['nutrition_reliable'] == true)
                      _nutritionSection(data['nutrition_per_serving']),
                  ],
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _nutritionSection(Object? raw) {
    if (raw is! Map) return const SizedBox.shrink();

    final values = [
      if (raw['kcal'] is num) '${raw['kcal']} kcal',
      if (raw['protein_g'] is num) '${raw['protein_g']} g protein',
      if (raw['carbs_g'] is num) '${raw['carbs_g']} g carbs',
      if (raw['fat_g'] is num) '${raw['fat_g']} g fat',
    ];

    if (values.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Nutrition per serving',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          Text(values.join(' · ')),
        ],
      ),
    );
  }
}