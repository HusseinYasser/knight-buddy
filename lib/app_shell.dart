import 'package:material_ui/material_ui.dart';

import 'screens/chesscom_screen.dart';
import 'screens/home_screen.dart';
import 'screens/import_screen.dart';
import 'screens/more_screen.dart';
import 'screens/puzzles_screen.dart';
import 'data/app_session.dart';
import 'theme.dart';
import 'widgets/app_logo.dart';
import 'widgets/coach_avatar.dart';
import 'widgets/nav_bar.dart';

/// The main frame of the app: four tabs and the bottom navigation bar. Each
/// tab is built the first time it is opened and then keeps its state.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialTab = 0});

  final int initialTab;

  static const tabs = [
    NavItem(
      keyName: 'home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
    ),
    NavItem(
      keyName: 'games',
      icon: Icons.grid_view_outlined,
      activeIcon: Icons.grid_view_rounded,
      label: 'Games',
    ),
    NavItem(
      keyName: 'puzzles',
      icon: Icons.extension_outlined,
      activeIcon: Icons.extension_rounded,
      label: 'Puzzles',
    ),
    NavItem(
      keyName: 'more',
      icon: Icons.menu_rounded,
      activeIcon: Icons.menu_rounded,
      label: 'More',
    ),
  ];

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index = widget.initialTab;
  final _visited = <int>{};

  void _select(int i) => setState(() => _index = i);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // So the coach's face never flickers when it first shows or changes.
    CoachAvatar.precache(context);
    AppLogo.precache(context);
  }

  @override
  Widget build(BuildContext context) {
    _visited.add(_index);
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          for (var i = 0; i < AppShell.tabs.length; i++)
            _visited.contains(i) ? _tab(i) : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: KnightBuddyNavBar(
        items: AppShell.tabs,
        currentIndex: _index,
        onSelected: _select,
      ),
    );
  }

  Widget _tab(int i) => switch (i) {
    0 => HomeScreen(onOpenTab: _select),
    1 => const _GamesTab(),
    2 => const PuzzlesScreen(),
    _ => const MoreScreen(),
  };
}

/// The Games tab: the chess.com list for the connected user. It reloads when
/// the account changes elsewhere.
class _GamesTab extends StatelessWidget {
  const _GamesTab();

  @override
  Widget build(BuildContext context) => ChessComScreen(
    title: 'Games',
    initialUsername: SessionScope.of(context).username,
    actions: [
      // The other way in: a game from anywhere else.
      TextButton.icon(
        key: const Key('paste-game'),
        style: TextButton.styleFrom(foregroundColor: Brand.greenBright),
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const ImportScreen())),
        icon: const Icon(Icons.content_paste_rounded),
        label: const Text('Paste a game'),
      ),
      const SizedBox(width: Space.sm),
    ],
  );
}
