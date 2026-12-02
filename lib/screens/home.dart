import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../services/settings.dart';
import '../services/word_store.dart';
import '../theme.dart';
import 'practice_screen.dart';
import 'translate_screen.dart';
import 'words_screen.dart';

/// Оболочка приложения: слева тетрадный «корешок» с навигацией на
/// широких окнах (macOS), снизу панель навигации на телефоне (Android).
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.store,
    required this.settings,
    this.practiceRng,
  });

  final WordStore store;
  final Settings settings;

  /// Фиксированный генератор тренировки для детерминированных тестов.
  final Random? practiceRng;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _select(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final screens = [
      TranslateScreen(store: store, settings: widget.settings),
      WordsScreen(store: store),
      PracticeScreen(
        store: store,
        onBrowse: () => _select(0),
        rng: widget.practiceRng,
      ),
    ];
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width >= 760;
        if (wide) {
          return Row(
            children: [
              _Sidebar(
                index: _index,
                onSelect: _select,
                store: store,
                extended: MediaQuery.sizeOf(context).width >= 900,
              ),
              Container(width: 1, color: Inks.hairline),
              // IndexedStack: вкладки живут постоянно — набранный текст
              // и прогресс тренировки не сбрасываются при переключении.
              Expanded(
                child: IndexedStack(index: _index, children: screens),
              ),
            ],
          );
        }
        return Scaffold(
          backgroundColor: Inks.paper,
          body: IndexedStack(index: _index, children: screens),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _select,
            backgroundColor: Inks.paper,
            indicatorColor: Inks.ruled,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.translate_outlined),
                selectedIcon: Icon(Icons.translate),
                label: 'Переводчик',
              ),
              NavigationDestination(
                icon: Icon(Icons.auto_stories_outlined),
                selectedIcon: Icon(Icons.auto_stories),
                label: 'Слова',
              ),
              NavigationDestination(
                icon: Icon(Icons.style_outlined),
                selectedIcon: Icon(Icons.style),
                label: 'Тренировка',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.index,
    required this.onSelect,
    required this.store,
    required this.extended,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final WordStore store;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final width = extended ? 220.0 : 72.0;
    return Material(
      color: Inks.paper,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Слово', style: Type.wordmark(extended ? 19 : 13)),
                  if (extended) ...[
                    const SizedBox(height: 5),
                    Text('англ ⇄ рус', style: Type.label),
                  ],
                ],
              ),
            ),
            _NavItem(
              icon: Icons.translate_outlined,
              activeIcon: Icons.translate,
              label: 'Переводчик',
              selected: index == 0,
              extended: extended,
              onTap: () => onSelect(0),
            ),
            _NavItem(
              icon: Icons.auto_stories_outlined,
              activeIcon: Icons.auto_stories,
              label: 'Слова',
              selected: index == 1,
              extended: extended,
              onTap: () => onSelect(1),
            ),
            _NavItem(
              icon: Icons.style_outlined,
              activeIcon: Icons.style,
              label: 'Тренировка',
              selected: index == 2,
              extended: extended,
              onTap: () => onSelect(2),
            ),
            const Spacer(),
            if (extended)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'В словаре — ${store.words.length}',
                      style: Type.label,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Выучено — ${store.learned.length}',
                      style: Type.label.copyWith(color: Inks.zachet),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final item = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? Inks.ruled : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              selected ? activeIcon : icon,
              size: 19,
              color: selected ? Inks.inkBlue : Inks.muted,
            ),
            if (extended) ...[
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Type.body.copyWith(
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? Inks.inkBlue : Inks.graphite,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    if (extended) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: item,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Tooltip(message: label, child: item),
    );
  }
}
