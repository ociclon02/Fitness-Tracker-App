import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/body_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/today_screen.dart';
import 'screens/training_screen.dart';
import 'services/app_state.dart';
import 'services/local_store.dart';
import 'services/settings.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final store = LocalStore();
  await store.init();
  final settings = await Settings.load();

  runApp(FitnessApp(state: AppState(store: store, settings: settings)));
}

class FitnessApp extends StatelessWidget {
  final AppState state;
  const FitnessApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Fitness',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(),
        home: RootShell(state: state),
      );
}

/// The three sections, plus settings. Diet is first because it is the one he opens.
class RootShell extends StatefulWidget {
  final AppState state;
  const RootShell({super.key, required this.state});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver {
  int _tab = 0;

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    state.addListener(_onStateChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!state.settings.configured) {
        _promptSetup();
      } else {
        state.sync();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    state.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    // Coming back to the app is the moment he is most likely to be home and the most
    // likely time an estimate is waiting. Cheap: sync() no-ops when the hub is away.
    if (lifecycle == AppLifecycleState.resumed && state.settings.configured) {
      state.sync();
    }
  }

  void _promptSetup() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SettingsScreen(state: state)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      TodayScreen(state: state),
      TrainingScreen(state: state),
      BodyScreen(state: state),
    ];

    return Scaffold(
      body: IndexedStack(index: _tab, children: screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          if (i == 3) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SettingsScreen(state: state)),
            ).then((_) => setState(() {}));
            return;
          }
          setState(() => _tab = i);
        },
        destinations: [
          NavigationDestination(
            icon: Badge(
              isLabelVisible: state.reviewCount > 0,
              label: Text('${state.reviewCount}'),
              child: const Icon(Icons.restaurant_outlined),
            ),
            selectedIcon: const Icon(Icons.restaurant),
            label: 'Diet',
          ),
          const NavigationDestination(
            icon: Icon(Icons.fitness_center_outlined),
            selectedIcon: Icon(Icons.fitness_center),
            label: 'Training',
          ),
          const NavigationDestination(
            icon: Icon(Icons.monitor_weight_outlined),
            selectedIcon: Icon(Icons.monitor_weight),
            label: 'Body',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
