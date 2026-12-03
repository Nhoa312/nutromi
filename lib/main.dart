import 'package:flutter/material.dart';

import 'calorie_section.dart';
import 'fridge_section.dart';
import 'profile_section.dart';
import 'recipes_section.dart';

void main() {
  runApp(const NutromiApp());
}

class NutromiApp extends StatelessWidget {
  const NutromiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nutromi',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Fredoka',
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF527A43),
        ),
        scaffoldBackgroundColor: const Color(0xFFFFFAF0),
      ),
      home: const NutromiTabs(),
    );
  }
}

class NutromiTabs extends StatefulWidget {
  const NutromiTabs({super.key});

  @override
  State<NutromiTabs> createState() => _NutromiTabsState();
}

class _NutromiTabsState extends State<NutromiTabs> {
  static const homeIndex = 0;
  static const recipesIndex = 1;
  static const fridgeIndex = 2;
  static const profileIndex = 3;

  static const banners = [
    'assets/banner_inicio.png',
    'assets/banner_recetas.png',
    'assets/banner_nevera.png',
    'assets/banner_perfil.png',
  ];

  static const tabs = [
    NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
    NavigationDestination(icon: Icon(Icons.restaurant_menu), label: 'Recipes'),
    NavigationDestination(icon: Icon(Icons.kitchen_rounded), label: 'My Fridge'),
    NavigationDestination(icon: Icon(Icons.person_rounded), label: 'Profile'),
  ];

  int selectedIndex = homeIndex;
  String profileName = '';

  @override
  Widget build(BuildContext context) {
    final showProfile = selectedIndex == profileIndex;
    final showFridge = selectedIndex == fridgeIndex;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Image.asset(
          'assets/logo_nutromi.png',
          height: 38,
          fit: BoxFit.contain,
          semanticLabel: 'Nutromi',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _banner(showProfile),
                if (selectedIndex == homeIndex) ...[
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: SavedRecipesSection(preview: true),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: CalorieSection(
                      onSetGoals: () {
                        setState(() => selectedIndex = profileIndex);
                      },
                    ),
                  ),
                ],
                if (selectedIndex == recipesIndex)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: RecipesSection(),
                  ),
                Visibility(
                  visible: showFridge,
                  maintainState: true,
                  child: const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: FridgeSection(),
                  ),
                ),
                Visibility(
                  visible: showProfile,
                  maintainState: true,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: ProfileSection(
                      onNameChanged: (name) {
                        if (profileName != name) {
                          setState(() => profileName = name);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showFridge)
            FridgeRecipeBar(
              onFindRecipes: () => setState(() => selectedIndex = recipesIndex),
            ),
          NavigationBar(
            selectedIndex: selectedIndex,
            destinations: tabs,
            onDestinationSelected: (index) {
              setState(() => selectedIndex = index);
            },
          ),
        ],
      ),
    );
  }

  Widget _banner(bool showProfile) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: AspectRatio(
        aspectRatio: 2005 / 784,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;

            return Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(banners[selectedIndex], fit: BoxFit.contain),
                if (selectedIndex == homeIndex) ...[
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          Color(0xF2FFFFFF),
                          Color(0xCBFFFFFF),
                          Color(0x00FFFFFF),
                        ],
                        stops: [0, 0.30, 0.48],
                      ),
                    ),
                  ),
                  _homeGreeting(width),
                ],
                if (selectedIndex == recipesIndex)
                  _bannerHeading(
                    width,
                    title: 'Recipes for You',
                    subtitle: 'Discover healthy and delicious meals '
                        'with ingredients you have.',
                  ),
                if (selectedIndex == fridgeIndex)
                  _bannerHeading(
                    width,
                    title: 'My Fridge',
                    subtitle: 'Track what’s in your fridge and pantry '
                        'and find recipes to match!',
                  ),
                if (showProfile)
                  Positioned(
                    left: width * 0.06,
                    right: width * 0.59,
                    top: 0,
                    bottom: 0,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'My Profile',
                            style: TextStyle(
                              fontSize: width * 0.058,
                              fontWeight: FontWeight.w700,
                              height: 1.05,
                              color: const Color(0xFF3B241C),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Keep your information updated for a '
                            'more personalized experience!',
                            style: TextStyle(
                              fontSize: width * 0.03,
                              height: 1.25,
                              color: const Color(0xFF514136),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _homeGreeting(double width) {
    final name = profileName.isEmpty ? 'NameUser' : profileName;

    return Positioned(
      left: width * 0.055,
      right: width * 0.56,
      top: width * 0.044,
      bottom: width * 0.025,
      child: LayoutBuilder(
        builder: (context, constraints) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: constraints.maxWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome,',
                  style: TextStyle(
                    fontSize: width * 0.055,
                    fontWeight: FontWeight.w500,
                    height: 1.1,
                    color: const Color(0xFF3B241C),
                  ),
                ),
                Text(
                  '$name!',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: width * 0.084,
                    fontWeight: FontWeight.w700,
                    height: 1.08,
                    color: const Color(0xFF3B241C),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'It’s time to take care of yourself!',
                  style: TextStyle(
                    fontSize: width * 0.045,
                    height: 1.13,
                    color: const Color(0xFF514136),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bannerHeading(
    double width, {
    required String title,
    required String subtitle,
  }) {
    return Positioned(
      left: width * 0.055,
      right: width * 0.57,
      top: width * 0.04,
      bottom: width * 0.035,
      child: LayoutBuilder(
        builder: (context, constraints) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: constraints.maxWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: width * 0.058,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                    color: const Color(0xFF3B241C),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: width * 0.03,
                    height: 1.15,
                    color: const Color(0xFF514136),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}