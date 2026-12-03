import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'recipes_section.dart';

const _cream = Color(0xFFFFFAF0);
const _paper = Color(0xFFFFFEFA);
const _sage = Color(0xFFE9F2D9);
const _green = Color(0xFF39642F);
const _ink = Color(0xFF3B241C);
const _line = Color(0xFFEDE5D8);

const _pictures = {
  'eggs': ('Eggs', 'huevos'),
  'milk': ('Milk', 'leche'),
  'rice': ('Rice', 'arroz'),
  'chicken': ('Chicken', 'pollo_crudo'),
  'carrots': ('Carrots', 'zanahoria'),
  'tomatoes': ('Tomatoes', 'tomate'),
  'apples': ('Apples', 'manzana'),
  'pork': ('Pork', 'carne_de_cerdo'),
  'beef': ('Beef', 'carne_de_res'),
  'lettuce': ('Lettuce', 'lechuga'),
  'lemon': ('Lemon', 'limon'),
  'shrimp': ('Shrimp', 'camaron'),
  'sausage': ('Sausage', 'embutido'),
  'yogurt': ('Yogurt', 'yogurt'),
  'nuts': ('Nuts', 'frasco_de_frutos_secos'),
  'legumes': ('Legumes', 'legumbres'),
  'parsley': ('Parsley', 'perejil'),
  'cheese': ('Cheese', 'queso'),
  'onion': ('Onion', 'cebolla'),
  'pasta': ('Pasta', 'fideos'),
};

enum _Storage {
  fridge('Fridge', Icons.kitchen_rounded),
  pantry('Pantry', Icons.inventory_2_outlined),
  freezer('Freezer', Icons.ac_unit_rounded);

  const _Storage(this.label, this.icon);

  final String label;
  final IconData icon;
}

enum _Status {
  fresh('Fresh', Color(0xFFE9F2D9), Color(0xFF39642F)),
  useSoon('Use soon', Color(0xFFFFEDC4), Color(0xFF805018)),
  shelfStable('Shelf-stable', Color(0xFFEDE5F7), Color(0xFF634493));

  const _Status(this.label, this.background, this.foreground);

  final String label;
  final Color background;
  final Color foreground;
}

class _Ingredient {
  const _Ingredient({
    required this.name,
    required this.storage,
    required this.status,
    this.quantity,
    this.unit,
    this.picture,
    this.photo,
    this.apiIngredientId,
  });

  final String name;
  final _Storage storage;
  final _Status status;
  final String? quantity, unit, picture, apiIngredientId;
  final Uint8List? photo;

  factory _Ingredient.fromJson(Map<String, dynamic> json) => _Ingredient(
    name: json['name'] as String,
    storage: _Storage.values.byName(json['storage'] as String),
    status: _Status.values.byName(json['status'] as String),
    quantity: json['quantity'] as String?,
    unit: json['unit'] as String?,
    picture: json['picture'] as String?,
    apiIngredientId: json['apiIngredientId'] as String?,
    photo: json['photo'] == null ? null : base64Decode(json['photo'] as String),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'storage': storage.name,
    'status': status.name,
    'quantity': quantity,
    'unit': unit,
    'picture': picture,
    'apiIngredientId': apiIngredientId,
    'photo': photo == null ? null : base64Encode(photo!),
  };
}

class FridgeSection extends StatefulWidget {
  const FridgeSection({super.key, this.api = const NutromiApi()});

  final NutromiApi api;

  @override
  State<FridgeSection> createState() => _FridgeSectionState();
}

class _FridgeSectionState extends State<FridgeSection> {
  static const _key = 'nutromi.inventory.v1';

  final _storage = SharedPreferencesAsync();
  List<_Ingredient> _items = [];
  _Storage _location = _Storage.fridge;
  bool _loading = true;
  bool _loadFailed = false;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = await _storage.getString(_key);
      final rows = value == null ? <dynamic>[] : jsonDecode(value) as List;
      final items = [
        for (final row in rows)
          _Ingredient.fromJson(Map<String, dynamic>.from(row as Map)),
      ];

      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
        _loadFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _addItem({_Ingredient? existing}) async {
    if (_adding) return;
    setState(() => _adding = true);

    try {
      final item = await showDialog<_Ingredient>(
        context: context,
        builder: (context) => _AddIngredientDialog(
          initialStorage: _location,
          existing: existing,
          api: widget.api,
        ),
      );
      if (!mounted || item == null) return;

      final updated = [..._items];
      if (existing == null) {
        updated.insert(0, item);
      } else {
        updated[updated.indexOf(existing)] = item;
      }

      await _saveInventory(
        updated,
        location: item.storage,
        message: existing == null
            ? '${item.name} added to ${item.storage.label}.'
            : '${item.name} updated.',
      );
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _saveInventory(
    List<_Ingredient> items, {
    _Storage? location,
    String? message,
  }) async {
    try {
      await _storage.setString(
        _key,
        jsonEncode(items.map((item) => item.toJson()).toList()),
      );

      if (!mounted) return;
      setState(() {
        _items = items;
        if (location != null) _location = location;
      });

      if (message != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your changes. Try again.'),
        ),
      );
    }
  }

  Future<void> _showItemOptions(_Ingredient item) async {
    if (_adding) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(item.name)),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit item'),
              onTap: () => Navigator.pop(sheetContext, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Delete item'),
              onTap: () => Navigator.pop(sheetContext, 'delete'),
            ),
          ],
        ),
      ),
    );

    if (!mounted || _adding) return;
    if (action == 'edit') {
      await _addItem(existing: item);
      return;
    }
    if (action != 'delete') return;

    setState(() => _adding = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Delete item?'),
          content: Text('Remove ${item.name} from your inventory?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );

      if (!mounted || confirmed != true) return;
      await _saveInventory(_items.where((entry) => entry != item).toList());
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadFailed) {
      return Center(
        child: TextButton(
          onPressed: () {
            setState(() => _loading = true);
            _load();
          },
          child: const Text('Could not load your ingredients. Retry'),
        ),
      );
    }

    final visible = _items.where((item) => item.storage == _location).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 520
            ? 3
            : (constraints.maxWidth >= 270 ? 2 : 1);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                for (final place in _Storage.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Semantics(
                        button: true,
                        selected: place == _location,
                        child: Material(
                          color: place == _location ? _sage : _paper,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => setState(() => _location = place),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                children: [
                                  Icon(place.icon, color: _green, size: 20),
                                  const SizedBox(height: 3),
                                  Text(place.label),
                                  Text(
                                    '${_items.where((item) => item.storage == place).length} items',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'My Ingredients',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _adding ? null : _addItem,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add item'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text('No ingredients in ${_location.label} yet.'),
              )
            else
              GridView.builder(
                primary: false,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: visible.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 9,
                  mainAxisSpacing: 9,
                  mainAxisExtent: 167,
                ),
                itemBuilder: (context, index) {
                  final item = visible[index];

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onLongPress: _adding ? null : () => _showItemOptions(item),
                    child: _IngredientCard(item: item),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _IngredientCard extends StatelessWidget {
  const _IngredientCard({required this.item});

  final _Ingredient item;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: _line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: _ingredientImage(
                  photo: item.photo,
                  picture: item.picture,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
            ),
            if (item.quantity != null)
              Text('${item.quantity} ${item.unit}', maxLines: 1),
            const SizedBox(height: 5),
            DecoratedBox(
              decoration: BoxDecoration(
                color: item.status.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                child: Text(
                  item.status.label,
                  style: TextStyle(color: item.status.foreground, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _ingredientImage({Uint8List? photo, String? picture}) {
  const placeholder = Icon(Icons.eco_rounded, color: _green, size: 35);

  if (photo != null) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.memory(
        photo,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }

  if (picture == null) return placeholder;

  final fileName = _pictures[picture]?.$2 ?? picture;
  return Image.asset(
    'assets/fridge/$fileName.png',
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => placeholder,
  );
}

class _AddIngredientDialog extends StatefulWidget {
  const _AddIngredientDialog({
    required this.initialStorage,
    this.existing,
    required this.api,
  });

  final _Storage initialStorage;
  final _Ingredient? existing;
  final NutromiApi api;

  @override
  State<_AddIngredientDialog> createState() => _AddIngredientDialogState();
}

class _AddIngredientDialogState extends State<_AddIngredientDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _quantity = TextEditingController();
  final _picker = ImagePicker();

  late _Storage _location;
  _Status _status = _Status.fresh;
  String _unit = 'g';
  String? _picture;
  String? _apiIngredientId;

  Timer? _catalogDebounce;
  int _catalogRequest = 0;
  bool _searchingCatalog = false;
  bool _catalogSearchFailed = false;
  List<CatalogIngredient>? _catalogMatches;

  Uint8List? _photo;
  bool _picking = false;
  String? _photoError;

  @override
  void initState() {
    super.initState();

    final item = widget.existing;
    _location = item?.storage ?? widget.initialStorage;
    if (item == null) return;

    _name.text = item.name;
    _quantity.text = item.quantity ?? '';
    _unit = item.unit ?? 'g';
    _status = item.status;
    _picture = item.picture;
    _photo = item.photo;
    _apiIngredientId = item.apiIngredientId;

    if (_apiIngredientId == null) _searchCatalog(_name.text);
  }

  @override
  void dispose() {
    _catalogDebounce?.cancel();
    _name.dispose();
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _choosePhoto() async {
    setState(() {
      _picking = true;
      _photoError = null;
    });

    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 480,
        maxHeight: 480,
        imageQuality: 80,
        requestFullMetadata: false,
      );
      if (file == null || !mounted) return;

      final photo = await _thumbnail(await file.readAsBytes());
      if (!mounted) return;

      setState(() {
        _photo = photo;
        _picture = null;
      });
    } catch (_) {
      if (mounted) setState(() => _photoError = 'Could not open that photo.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<Uint8List> _thumbnail(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        if (width <= 160 && height <= 160) return const ui.TargetImageSize();

        return width >= height
            ? const ui.TargetImageSize(width: 160)
            : const ui.TargetImageSize(height: 160);
      },
    );

    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) throw const FormatException('Invalid image');

        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  Future<void> _chooseDefault() async {
    final picture = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Choose a default image'),
        children: [
          for (final entry in _pictures.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, entry.key),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 36,
                    child: _ingredientImage(picture: entry.key),
                  ),
                  const SizedBox(width: 10),
                  Text(entry.value.$1),
                ],
              ),
            ),
        ],
      ),
    );

    if (picture == null || !mounted) return;

    final fillName = _name.text.trim().isEmpty;
    setState(() {
      _picture = picture;
      _photo = null;
      _photoError = null;
    });

    if (fillName) {
      _name.text = _pictures[picture]!.$1;
      _searchCatalog(_name.text);
    }
  }

  void _searchCatalog(String input) {
    _catalogDebounce?.cancel();
    final request = ++_catalogRequest;
    final query = input.trim();

    setState(() {
      _apiIngredientId = null;
      _catalogMatches = null;
      _catalogSearchFailed = false;
      _searchingCatalog = query.length >= 2;
    });

    if (query.length < 2) return;

    _catalogDebounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final matches = await widget.api.ingredients(query);
        if (!mounted || request != _catalogRequest) return;

        setState(() {
          _catalogMatches = matches.take(5).toList();
          _searchingCatalog = false;
        });
      } catch (_) {
        if (!mounted || request != _catalogRequest) return;

        setState(() {
          _catalogSearchFailed = true;
          _searchingCatalog = false;
        });
      }
    });
  }

  void _selectCatalogIngredient(CatalogIngredient ingredient) {
    _catalogDebounce?.cancel();
    _catalogRequest++;

    setState(() {
      _name.text = ingredient.name;
      _apiIngredientId = ingredient.id;
      _catalogMatches = null;
      _catalogSearchFailed = false;
      _searchingCatalog = false;
    });

    FocusScope.of(context).unfocus();
  }

  List<Widget> _catalogSuggestions() {
    if (_apiIngredientId != null) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'Ready to use in Recipes',
            style: TextStyle(color: _green),
          ),
        ),
      ];
    }

    if (_searchingCatalog) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 8),
          child: LinearProgressIndicator(),
        ),
      ];
    }

    if (_catalogSearchFailed) {
      return [
        TextButton(
          onPressed: () => _searchCatalog(_name.text),
          child: const Text('Could not load suggestions. Try again'),
        ),
      ];
    }

    final matches = _catalogMatches;
    if (matches == null) return const [];

    if (matches.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'No catalog match. Try another name or save as a custom item.',
          ),
        ),
      ];
    }

    return [
      for (final ingredient in matches)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(ingredient.name),
          trailing: const Icon(Icons.add_circle_outline, color: _green),
          onTap: () => _selectCatalogIngredient(ingredient),
        ),
    ];
  }

  void _save() {
    if (!_form.currentState!.validate()) return;

    final quantity = _quantity.text.trim().replaceAll(',', '.');

    Navigator.pop(
      context,
      _Ingredient(
        name: _name.text.trim(),
        storage: _location,
        status: _status,
        quantity: quantity.isEmpty ? null : quantity,
        unit: quantity.isEmpty ? null : _unit,
        picture: _picture,
        photo: _photo,
        apiIngredientId: _apiIngredientId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _paper,
      scrollable: true,
      title: Text(
        widget.existing == null ? 'Add ingredient' : 'Edit ingredient',
      ),
      content: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Ingredient name'),
              onChanged: _searchCatalog,
              validator: (value) {
                return value == null || value.trim().isEmpty
                    ? 'Enter a name'
                    : null;
              },
            ),
            ..._catalogSuggestions(),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _quantity,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Quantity (optional)',
                    ),
                    validator: (value) {
                      final text = value?.trim().replaceAll(',', '.') ?? '';
                      if (text.isEmpty) return null;

                      final number = double.tryParse(text);
                      return number == null || !number.isFinite || number <= 0
                          ? 'Enter a positive number'
                          : null;
                    },
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _unit,
                  onChanged: (unit) {
                    if (unit != null) setState(() => _unit = unit);
                  },
                  items: [
                    for (final unit in ['L', 'g', 'kg', 'pieces'])
                      DropdownMenuItem(value: unit, child: Text(unit)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Store in'),
            Wrap(
              spacing: 6,
              children: [
                for (final place in _Storage.values)
                  ChoiceChip(
                    label: Text(place.label),
                    selected: place == _location,
                    onSelected: (_) => setState(() => _location = place),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('Status'),
            Wrap(
              spacing: 6,
              children: [
                for (final status in _Status.values)
                  ChoiceChip(
                    label: Text(status.label),
                    selected: status == _status,
                    selectedColor: status.background,
                    onSelected: (_) => setState(() => _status = status),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 68,
              child: _ingredientImage(photo: _photo, picture: _picture),
            ),
            Wrap(
              spacing: 6,
              children: [
                OutlinedButton(
                  onPressed: _picking ? null : _choosePhoto,
                  child: const Text('Choose photo'),
                ),
                OutlinedButton(
                  onPressed: _picking ? null : _chooseDefault,
                  child: const Text('Use default'),
                ),
              ],
            ),
            if (_photoError != null)
              Text(_photoError!, style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _picking ? null : _save,
          child: const Text('Save item'),
        ),
      ],
    );
  }
}

class FridgeRecipeBar extends StatelessWidget {
  const FridgeRecipeBar({super.key, required this.onFindRecipes});

  final VoidCallback onFindRecipes;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _cream,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 672),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _sage,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Cook with what you have',
                        style: TextStyle(
                          color: _green,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.icon(
                      onPressed: onFindRecipes,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                      label: const Text('Find Recipes'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}