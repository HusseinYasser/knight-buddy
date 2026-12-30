import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../look.dart';

/// One tab of the [KnightBuddyNavBar].
class NavItem {
  const NavItem({
    required this.keyName,
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  /// Used for the widget key: `nav-<keyName>`.
  final String keyName;
  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// The bottom navigation bar: the open tab sits in a yellow ink box. A light
/// haptic tick when the tab changes.
class KnightBuddyNavBar extends StatelessWidget {
  const KnightBuddyNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelected,
  });

  final List<NavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: look.bar,
      border: Border(top: BorderSide(color: look.line, width: 2.5)),
    ),
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: 68,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: _NavButton(
                  item: items[i],
                  selected: i == currentIndex,
                  onTap: () {
                    if (i == currentIndex) return;
                    HapticFeedback.selectionClick();
                    onSelected(i);
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: item.label,
    excludeSemantics: true,
    child: GestureDetector(
      key: Key('nav-${item.keyName}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: selected
            ? ShapeDecoration(
                color: const Color(0xFFFFD23F),
                shape: look.buttonShape,
              )
            : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? item.activeIcon : item.icon,
              size: 24,
              color: look.text,
            ),
            Text(
              item.label,
              maxLines: 1,
              style: TextStyle(
                fontSize: Type.label,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: look.text,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
