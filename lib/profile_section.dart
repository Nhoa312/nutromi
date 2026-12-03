import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _paper = Color(0xFFFFFEFA);
const _cream = Color(0xFFFFFAF0);
const _ink = Color(0xFF3B241C);
const _muted = Color(0xFF715E51);
const _green = Color(0xFF39642F);
const _sage = Color(0xFFE9F2D9);
const _edge = Color(0xFFEDE5D8);

class NutromiProfileStore {
  static const _key = 'nutromi.profile.v1';

  static Future<Map<String, dynamic>> load() async {
    final saved = await SharedPreferencesAsync().getString(_key);
    if (saved == null) return {};
    return Map<String, dynamic>.from(jsonDecode(saved) as Map);
  }

  static Future<void> save(Map<String, dynamic> profile) {
    return SharedPreferencesAsync().setString(_key, jsonEncode(profile));
  }
}

typedef _Field = ({
  String key,
  String label,
  IconData icon,
  String unit,
  bool integer,
});

typedef _ChoiceGroup = ({
  String key,
  String heading,
  Map<String, String> options,
});

const _name = (
  key: 'name',
  label: 'Name',
  icon: Icons.person_outline_rounded,
  unit: '',
  integer: false,
);

const _age = (
  key: 'ageYears',
  label: 'Age',
  icon: Icons.calendar_today_outlined,
  unit: 'years',
  integer: true,
);

const _weight = (
  key: 'weightKg',
  label: 'Weight',
  icon: Icons.monitor_weight_outlined,
  unit: 'kg',
  integer: false,
);

const _height = (
  key: 'heightCm',
  label: 'Height',
  icon: Icons.straighten_rounded,
  unit: 'cm',
  integer: false,
);

const _goal = (
  key: 'goal',
  label: 'My goal',
  icon: Icons.flag_rounded,
  unit: '',
  integer: false,
);

const _calories = (
  key: 'calorieTarget',
  label: 'Daily calorie target',
  icon: Icons.local_fire_department_rounded,
  unit: 'kcal',
  integer: true,
);

const _preferences = [
  (id: 'vegetarian', label: 'Vegetarian', icon: Icons.eco_rounded),
  (id: 'high_protein', label: 'High protein', icon: Icons.fitness_center_rounded),
  (id: 'budget_meals', label: 'Budget meals', icon: Icons.savings_outlined),
  (id: 'quick_recipes', label: 'Quick recipes', icon: Icons.bolt_rounded),
  (id: 'hydration', label: 'Hydration', icon: Icons.water_drop_rounded),
  (id: 'healthy_snacks', label: 'Healthy snacks', icon: Icons.apple_rounded),
];

const _allergyGroups = <_ChoiceGroup>[
  (
    key: 'allergies',
    heading: 'Allergies',
    options: {
      'milk': 'Milk',
      'egg': 'Eggs',
      'fish': 'Fish',
      'crustaceans': 'Crustaceans',
      'mollusks': 'Mollusks',
      'peanut': 'Peanuts',
      'tree_nuts': 'Tree nuts',
      'wheat': 'Wheat',
      'soy': 'Soy',
      'sesame': 'Sesame',
    },
  ),
  (
    key: 'dietaryRestrictions',
    heading: 'Dietary restrictions',
    options: {
      'lactose_intolerance': 'Lactose intolerance',
      'avoid_gluten': 'Avoid gluten',
      'avoid_pork': 'Avoid pork',
      'vegan': 'Vegan',
    },
  ),
];

const _favoriteGroups = <_ChoiceGroup>[
  (
    key: 'favoriteFoods',
    heading: '',
    options: {
      'salmon': 'Salmon',
      'avocado': 'Avocado',
      'berries': 'Berries',
      'oats': 'Oats',
      'chicken': 'Chicken',
      'eggs': 'Eggs',
      'rice': 'Rice',
      'quinoa': 'Quinoa',
      'lentils': 'Lentils',
      'spinach': 'Spinach',
      'banana': 'Banana',
      'plantain': 'Plantain',
      'sweet_potato': 'Sweet potato',
      'plain_yogurt': 'Plain yogurt',
    },
  ),
];

class ProfileSection extends StatefulWidget {
  const ProfileSection({super.key, this.onNameChanged});

  final ValueChanged<String>? onNameChanged;

  @override
  State<ProfileSection> createState() => _ProfileSectionState();
}

class _ProfileSectionState extends State<ProfileSection> {
  static const _photoKey = 'nutromi.profile.photo.v1';

  final _storage = SharedPreferencesAsync();
  final _picker = ImagePicker();

  Map<String, dynamic> _profile = {};
  Future<void> _pendingSave = Future<void>.value();
  Uint8List? _photo;
  bool _loading = true;
  bool _loadFailed = false;
  bool _pickingPhoto = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final profile = await NutromiProfileStore.load();
      final photo = await _loadPhoto();

      if (!mounted) return;
      setState(() {
        _profile = profile;
        _photo = photo;
        _loading = false;
        _loadFailed = false;
      });
      widget.onNameChanged?.call(profile['name']?.toString().trim() ?? '');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
      return;
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _selectPhoto(recover: true);
    }
  }

  Future<Uint8List?> _loadPhoto() async {
    try {
      final encoded = await _storage.getString(_photoKey);
      return encoded == null ? null : base64Decode(encoded);
    } catch (_) {
      return null;
    }
  }

  void _update(Map<String, dynamic> changes) {
    final next = {..._profile, ...changes};
    setState(() => _profile = next);

    if (changes.containsKey('name')) {
      widget.onNameChanged?.call(next['name']?.toString().trim() ?? '');
    }

    _pendingSave = _pendingSave.then((_) async {
      try {
        await NutromiProfileStore.save(next);
      } catch (_) {
        if (mounted) _message('Could not save your changes. Try again.');
      }
    });
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _selectPhoto({bool recover = false}) async {
    if (_pickingPhoto) return;
    setState(() => _pickingPhoto = true);

    try {
      final XFile? file;

      if (recover) {
        final response = await _picker.retrieveLostData();
        if (response.exception != null) throw response.exception!;
        final files = response.files;
        file = files == null || files.isEmpty ? null : files.first;
      } else {
        file = await _picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 640,
          maxHeight: 640,
          imageQuality: 80,
          requestFullMetadata: false,
        );
      }

      if (file == null || !mounted) return;
      final bytes = await _thumbnail(await file.readAsBytes());
      if (!mounted) return;

      setState(() => _photo = bytes);

      try {
        await _storage.setString(_photoKey, base64Encode(bytes));
      } catch (_) {
        if (mounted) _message('Photo selected, but it could not be saved.');
      }
    } catch (_) {
      if (mounted) _message('Could not open the photo. Try another image.');
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Future<Uint8List> _thumbnail(Uint8List bytes) async {
    const maxSide = 192;
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        if (width <= maxSide && height <= maxSide) {
          return const ui.TargetImageSize();
        }
        return width >= height
            ? const ui.TargetImageSize(width: maxSide)
            : const ui.TargetImageSize(height: maxSide);
      },
    );

    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) {
          throw const FormatException('Could not encode photo');
        }
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  Set<String> _selection(String key) {
    final value = _profile[key];
    return value is List ? value.whereType<String>().toSet() : {};
  }

  void _toggle(String key, String id, bool selected) {
    final choices = _selection(key);
    if (selected) {
      choices.add(id);
    } else {
      choices.remove(id);
    }
    _update({key: choices.toList()});
  }

  num? _number(_Field field, String text) {
    return field.integer
        ? int.tryParse(text)
        : double.tryParse(text.replaceAll(',', '.'));
  }

  Object? _fieldValue(_Field field, String text) {
    if (text.isEmpty) return null;
    return field.unit.isEmpty ? text : _number(field, text);
  }

  String _displayValue(_Field field) {
    final value = _profile[field.key];
    if (value == null) return 'Add';

    final text = value is double && value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();

    return field.unit.isEmpty ? text : '$text ${field.unit}';
  }

  Future<void> _editFields(String title, List<_Field> fields) async {
    final form = GlobalKey<FormState>();
    final draft = {
      for (final field in fields)
        field.key: _profile[field.key]?.toString() ?? '',
    };

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _paper,
        title: Text(title),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final field in fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextFormField(
                      initialValue: draft[field.key],
                      keyboardType: field.unit.isEmpty
                          ? TextInputType.text
                          : TextInputType.numberWithOptions(
                              decimal: !field.integer,
                            ),
                      decoration: InputDecoration(
                        labelText: field.label,
                        suffixText: field.unit.isEmpty ? null : field.unit,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (value) => draft[field.key] = value,
                      validator: (value) {
                        final text = value?.trim() ?? '';
                        if (text.isEmpty || field.unit.isEmpty) return null;
                        final number = _number(field, text);

                        if (number == null || !number.isFinite || number <= 0) {
                          return field.integer
                              ? 'Enter a positive whole number'
                              : 'Enter a positive number';
                        }
                        return null;
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.pop(dialogContext, {
                for (final field in fields)
                  field.key: _fieldValue(field, draft[field.key]!.trim()),
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (mounted && result != null) _update(result);
  }

  Future<void> _editChoices(String title, List<_ChoiceGroup> groups) async {
    final draft = {
      for (final group in groups) group.key: _selection(group.key),
    };

    final result = await showModalBottomSheet<Map<String, List<String>>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: _paper,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, updateSheet) => FractionallySizedBox(
          heightFactor: 0.78,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final group in groups) ...[
                          if (group.heading.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 12, bottom: 5),
                              child: Text(
                                group.heading,
                                style: const TextStyle(
                                  color: _muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final option in group.options.entries)
                                FilterChip(
                                  label: Text(option.value),
                                  selected: draft[group.key]!.contains(option.key),
                                  selectedColor: _sage,
                                  onSelected: (selected) {
                                    updateSheet(() {
                                      if (selected) {
                                        draft[group.key]!.add(option.key);
                                      } else {
                                        draft[group.key]!.remove(option.key);
                                      }
                                    });
                                  },
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(sheetContext, {
                        for (final entry in draft.entries)
                          entry.key: entry.value.toList(),
                      });
                    },
                    child: const Text('Save selections'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (mounted && result != null) _update(result);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadFailed) {
      return _panel(
        TextButton(
          onPressed: () {
            setState(() => _loading = true);
            _load();
          },
          child: const Text('Could not load your profile. Retry'),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 500;
        final preferenceColumns = wide
            ? 3
            : (constraints.maxWidth >= 340 ? 2 : 1);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _personalDetailsCard(),
            const SizedBox(height: 12),
            _panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _heading('My Goals', Icons.bar_chart_rounded),
                      ),
                      TextButton.icon(
                        onPressed: () => _editFields('Edit goals', [_goal, _calories]),
                        icon: const Icon(Icons.settings_outlined, size: 17),
                        label: const Text('Edit goals'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _grid(
                    [_fieldTile(_goal), _fieldTile(_calories)],
                    wide ? 2 : 1,
                  ),
                ],
              ),
              color: _sage,
            ),
            const SizedBox(height: 12),
            _heading(
              'My Preferences',
              Icons.favorite_rounded,
              iconColor: const Color(0xFFB64A31),
            ),
            const SizedBox(height: 8),
            _grid(
              [
                for (final preference in _preferences)
                  FilterChip(
                    avatar: Icon(preference.icon, color: _green, size: 18),
                    label: Text(preference.label),
                    selected: _selection('preferences').contains(preference.id),
                    onSelected: (selected) {
                      _toggle('preferences', preference.id, selected);
                    },
                    backgroundColor: _paper,
                    selectedColor: _sage,
                    side: const BorderSide(color: _edge),
                  ),
              ],
              preferenceColumns,
            ),
            const SizedBox(height: 12),
            _choicePanel(
              title: 'Dietary Restrictions & Allergies',
              icon: Icons.restaurant_rounded,
              groups: _allergyGroups,
            ),
            const SizedBox(height: 10),
            _choicePanel(
              title: 'Favorite Foods',
              icon: Icons.star_rounded,
              iconColor: const Color(0xFFAC6C14),
              groups: _favoriteGroups,
            ),
          ],
        );
      },
    );
  }

  Widget _personalDetailsCard() {
    return _panel(
      LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final metricColumns = width >= 300 ? 3 : (width >= 210 ? 2 : 1);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _avatar(width >= 450 ? 96 : 66),
                  const SizedBox(width: 12),
                  Expanded(child: _fieldTile(_name)),
                ],
              ),
              const SizedBox(height: 10),
              _grid(
                [
                  _fieldTile(_age, compact: true),
                  _fieldTile(_weight, compact: true),
                  _fieldTile(_height, compact: true),
                ],
                metricColumns,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _avatar(double size) {
    final placeholder = Icon(
      Icons.person_rounded,
      color: _green,
      size: size * 0.52,
    );

    return SizedBox(
      width: size,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: size,
            child: ClipOval(
              child: ColoredBox(
                color: _sage,
                child: _photo == null
                    ? placeholder
                    : Image.memory(
                        _photo!,
                        fit: BoxFit.cover,
                        semanticLabel: 'Profile photo',
                        errorBuilder: (_, _, _) => placeholder,
                      ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          IconButton.filledTonal(
            tooltip: _photo == null
                ? 'Choose profile photo'
                : 'Change profile photo',
            onPressed: _pickingPhoto ? null : () => _selectPhoto(),
            style: IconButton.styleFrom(
              backgroundColor: _sage,
              foregroundColor: _green,
            ),
            icon: const Icon(Icons.photo_camera_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _choicePanel({
    required String title,
    required IconData icon,
    required List<_ChoiceGroup> groups,
    Color iconColor = _green,
  }) {
    final selections = {
      for (final group in groups) group.key: _selection(group.key),
    };

    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading(title, icon, iconColor: iconColor),
          const SizedBox(height: 6),
          Wrap(
            spacing: 7,
            runSpacing: 3,
            children: [
              for (final group in groups)
                for (final option in group.options.entries)
                  if (selections[group.key]!.contains(option.key))
                    InputChip(
                      label: Text(option.value),
                      onDeleted: () => _toggle(group.key, option.key, false),
                      backgroundColor: _cream,
                      side: const BorderSide(color: _edge),
                    ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 18, color: _green),
                label: const Text('Add'),
                backgroundColor: _sage,
                side: BorderSide.none,
                onPressed: () => _editChoices(title, groups),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fieldTile(_Field field, {bool compact = false}) {
    final radius = BorderRadius.circular(14);

    return InkWell(
      borderRadius: radius,
      onTap: () => _editFields('Edit ${field.label.toLowerCase()}', [field]),
      child: Ink(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: _paper,
          borderRadius: radius,
          border: Border.all(color: _edge),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              field.label,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                if (!compact) ...[
                  Icon(field.icon, size: 17, color: _green),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    _displayValue(field),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(Icons.edit_outlined, size: 14, color: _muted),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _heading(String title, IconData icon, {Color iconColor = _green}) {
    return Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: _sage,
          foregroundColor: iconColor,
          child: Icon(icon, size: 20),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 20,
              color: _ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _panel(Widget child, {Color color = _paper}) {
    return Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: _edge),
      ),
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    );
  }

  Widget _grid(List<Widget> items, int columns) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final item in items) SizedBox(width: width, child: item),
          ],
        );
      },
    );
  }
}