import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'profile_section.dart';

enum _Meal {
  breakfast('Breakfast', Icons.wb_sunny_rounded, Color(0xFFB87318)),
  lunch('Lunch', Icons.light_mode_rounded, Color(0xFFB87318)),
  dinner('Dinner', Icons.nightlight_round, Color(0xFF79599F));

  const _Meal(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

typedef _CalorieDay = ({int? goal, Map<_Meal, int?> meals});

class CalorieSection extends StatefulWidget {
  const CalorieSection({super.key, required this.onSetGoals});

  final VoidCallback onSetGoals;

  @override
  State<CalorieSection> createState() => _CalorieSectionState();
}

class _CalorieSectionState extends State<CalorieSection>
    with WidgetsBindingObserver {
  static final _storage = SharedPreferencesAsync();
  static Future<void> _pendingSave = Future<void>.value();

  late Future<_CalorieDay> _day;
  Timer? _midnight;
  bool _saving = false;

  static String _key(DateTime date, _Meal meal) =>
      'nutromi.calories.v1.${date.year}-${date.month}-${date.day}.${meal.name}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _day = _load(DateTime.now());
    _scheduleRollover();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _scheduleRollover() {
    _midnight?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now), _refresh);
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      _day = _load(DateTime.now());
    });
    _scheduleRollover();
  }

  Future<_CalorieDay> _load(DateTime date) async {
    await _pendingSave;
    final profile = await NutromiProfileStore.load();
    final goal = int.tryParse(profile['calorieTarget']?.toString() ?? '');
    final values = await Future.wait([
      for (final meal in _Meal.values) _storage.getInt(_key(date, meal)),
    ]);

    return (
      goal: goal != null && goal > 0 ? goal : null,
      meals: {for (final meal in _Meal.values) meal: values[meal.index]},
    );
  }

  Future<void> _edit(_Meal meal, int? previous) async {
    if (_saving) return;

    final date = DateTime.now();
    final form = GlobalKey<FormState>();
    var input = previous?.toString() ?? '';

    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(meal.label),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: input,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Calories',
              suffixText: 'kcal',
            ),
            onChanged: (text) => input = text.trim(),
            validator: (text) {
              final amount = int.tryParse(text?.trim() ?? '');
              return amount == null || amount < 0
                  ? 'Enter 0 or a whole number'
                  : null;
            },
          ),
        ),
        actions: [
          if (previous != null)
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, -1),
              child: const Text('Remove'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(dialogContext, int.parse(input));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (!mounted || value == null) return;
    setState(() => _saving = true);

    final key = _key(date, meal);
    final write = _pendingSave.then((_) {
      return value < 0 ? _storage.remove(key) : _storage.setInt(key, value);
    });
    _pendingSave = write.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );

    try {
      await write;
      _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save calories. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      color: const Color(0xFFE9F2DC),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.bar_chart_rounded, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Calorie Calculator',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: _saving ? null : widget.onSetGoals,
                  child: const Text('Set Goals'),
                ),
              ],
            ),
            FutureBuilder<_CalorieDay>(
              future: _day,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator();
                }

                final data = snapshot.data;
                if (data == null) {
                  return TextButton(
                    onPressed: _refresh,
                    child: const Text('Could not load calories. Try again'),
                  );
                }

                return _summary(data);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(_CalorieDay day) {
    final total = day.meals.values.fold<int>(
      0,
      (sum, kcal) => sum + (kcal ?? 0),
    );
    final goal = day.goal;
    final difference = goal == null ? null : goal - total;
    final progress =
        goal == null ? 0.0 : (total / goal).clamp(0.0, 1.0).toDouble();
    final theme = Theme.of(context);

    final ring = SizedBox.square(
      dimension: 112,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: progress,
            strokeWidth: 8,
            backgroundColor: const Color(0xFFD3E2C7),
            color: theme.colorScheme.primary,
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$total', style: theme.textTheme.headlineSmall),
                    const Text('kcal logged'),
                    if (goal != null) Text('of $goal kcal'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final meals = Row(
      children: [
        for (final meal in _Meal.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _mealCard(meal, day.meals[meal]),
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 450) {
              return Row(
                children: [
                  ring,
                  const SizedBox(width: 12),
                  Expanded(child: meals),
                ],
              );
            }
            return Column(children: [ring, const SizedBox(height: 12), meals]);
          },
        ),
        const SizedBox(height: 10),
        Text(
          switch (difference) {
            null => 'Set your daily calorie goal in Profile.',
            0 => 'Daily goal reached',
            > 0 => '$difference kcal remaining',
            _ => '${difference.abs()} kcal above your goal',
          },
          textAlign: TextAlign.center,
          style: theme.textTheme.labelLarge,
        ),
      ],
    );
  }

  Widget _mealCard(_Meal meal, int? calories) {
    return Card(
      margin: EdgeInsets.zero,
      color: const Color(0xFFFFFEFA),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _saving ? null : () => _edit(meal, calories),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Column(
            children: [
              Icon(meal.icon, color: meal.color, size: 20),
              const SizedBox(height: 4),
              FittedBox(fit: BoxFit.scaleDown, child: Text(meal.label)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(calories == null ? 'Add kcal' : '$calories kcal'),
              ),
              const SizedBox(height: 4),
              Icon(
                calories == null ? Icons.add_circle_outline : Icons.check_circle,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}