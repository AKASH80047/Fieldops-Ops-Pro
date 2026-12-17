import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';

bool isCompactWorkspace(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
  return width / textScale < 350;
}

class WorkspaceDestination {
  const WorkspaceDestination(
    this.label,
    this.icon,
    this.selectedIcon, {
    this.compactLabel,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String? compactLabel;
}

class WorkspaceNavigationBar extends StatelessWidget {
  const WorkspaceNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<WorkspaceDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final compact = isCompactWorkspace(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 1),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: (index) {
            if (index == selectedIndex) return;
            HapticFeedback.selectionClick();
            onSelected(index);
          },
          height: 74,
          animationDuration: const Duration(milliseconds: 220),
          indicatorColor: colors.primaryContainer,
          indicatorShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          overlayColor: WidgetStatePropertyAll(
            colors.primary.withValues(alpha: .09),
          ),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? colors.primary : AppColors.muted,
            );
          }),
          destinations: [
            for (final destination in destinations)
              NavigationDestination(
                icon: Icon(destination.icon),
                selectedIcon: Icon(destination.selectedIcon),
                label: compact
                    ? destination.compactLabel ?? destination.label
                    : destination.label,
                tooltip: destination.label,
              ),
          ],
        ),
      ),
    );
  }
}

/// Uses mobile bottom navigation on phones/tablets and a persistent navigation
/// rail on desktop browsers. Keeping this decision in one widget means every
/// role gets the same responsive web behavior without duplicating breakpoints.
class AdaptiveWorkspaceScaffold extends StatelessWidget {
  const AdaptiveWorkspaceScaffold({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
    required this.body,
    this.appBar,
    this.desktopMaxWidth = 1440,
  });

  static const double desktopBreakpoint = 960;

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<WorkspaceDestination> destinations;
  final Widget body;
  final PreferredSizeWidget? appBar;
  final double desktopMaxWidth;

  void _select(int index) {
    if (index == selectedIndex) return;
    HapticFeedback.selectionClick();
    onSelected(index);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < desktopBreakpoint) {
        return Scaffold(
          appBar: appBar,
          body: body,
          bottomNavigationBar: WorkspaceNavigationBar(
            selectedIndex: selectedIndex,
            onSelected: onSelected,
            destinations: destinations,
          ),
        );
      }

      final extended = constraints.maxWidth >= 1180;
      final colors = Theme.of(context).colorScheme;
      final desktopAppBar =
          appBar ??
          _DesktopWorkspaceHeader(
            title: destinations[selectedIndex].label,
            section: selectedIndex == 0 ? 'Overview' : 'Workspace',
          );
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              if (extended)
                _DesktopSidebar(
                  selectedIndex: selectedIndex,
                  onSelected: _select,
                  destinations: destinations,
                )
              else
                LayoutBuilder(
                  builder: (context, railConstraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: railConstraints.maxHeight,
                      ),
                      child: IntrinsicHeight(
                        child: NavigationRail(
                          selectedIndex: selectedIndex,
                          onDestinationSelected: _select,
                          labelType: NavigationRailLabelType.all,
                          backgroundColor: colors.surface,
                          indicatorColor: colors.primaryContainer,
                          leading: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                            child: Tooltip(
                              message: 'FieldOps Pro',
                              child: _brandMark(),
                            ),
                          ),
                          destinations: [
                            for (final destination in destinations)
                              NavigationRailDestination(
                                icon: Icon(destination.icon),
                                selectedIcon: Icon(destination.selectedIcon),
                                label: Text(destination.label),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              const VerticalDivider(width: 1),
              Expanded(
                child: Scaffold(
                  appBar: desktopAppBar,
                  body: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: desktopMaxWidth),
                      child: body,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  static Widget _brandMark() => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [AppColors.primary, AppColors.secondary],
      ),
      borderRadius: BorderRadius.circular(14),
    ),
    child: const Icon(Icons.hub_rounded, color: Colors.white),
  );
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<WorkspaceDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 248,
      child: ColoredBox(
        color: colors.surface,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight > 34
                    ? constraints.maxHeight - 34
                    : 0,
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: _WorkspaceBrand(),
                    ),
                    const SizedBox(height: 32),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'WORKSPACE',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var index = 0; index < destinations.length; index++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: _DesktopNavItem(
                          destination: destinations[index],
                          selected: index == selectedIndex,
                          onTap: () => onSelected(index),
                        ),
                      ),
                    const Spacer(),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(alpha: .65),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: .1),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.support_agent_rounded,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Need help?',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  'Open support center',
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Divider(),
                    const SizedBox(height: 10),
                    const Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: AppColors.softPrimary,
                          child: Text(
                            'AM',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Workspace account',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              Text(
                                'Secure session',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.more_horiz_rounded, color: AppColors.muted),
                      ],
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

class _DesktopNavItem extends StatelessWidget {
  const _DesktopNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final WorkspaceDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: selected ? colors.primaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Icon(
                selected ? destination.selectedIcon : destination.icon,
                size: 21,
                color: selected ? colors.primary : AppColors.muted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  destination.label,
                  style: TextStyle(
                    color: selected ? colors.primary : AppColors.ink,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
              if (selected)
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopWorkspaceHeader extends StatelessWidget
    implements PreferredSizeWidget {
  const _DesktopWorkspaceHeader({required this.title, required this.section});

  final String title;
  final String section;

  @override
  Size get preferredSize => const Size.fromHeight(76);

  void _showNotice(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => AppBar(
    automaticallyImplyLeading: false,
    toolbarHeight: 76,
    backgroundColor: Theme.of(context).colorScheme.surface,
    titleSpacing: 28,
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          section.toUpperCase(),
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.3,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          title,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        ),
      ],
    ),
    actionsPadding: const EdgeInsets.only(right: 24),
    actions: [
      SizedBox(
        width: 260,
        height: 42,
        child: TextField(
          onSubmitted: (value) {
            if (value.trim().isNotEmpty) {
              _showNotice(
                context,
                'Use the filters inside $title to refine results.',
              );
            }
          },
          decoration: const InputDecoration(
            hintText: 'Search workspace',
            prefixIcon: Icon(Icons.search_rounded, size: 20),
            contentPadding: EdgeInsets.symmetric(vertical: 10),
          ),
        ),
      ),
      const SizedBox(width: 10),
      IconButton.filledTonal(
        tooltip: 'Notifications',
        onPressed: () => _showNotice(context, 'You are all caught up.'),
        icon: const Badge(
          smallSize: 7,
          child: Icon(Icons.notifications_none_rounded),
        ),
      ),
      const SizedBox(width: 8),
      IconButton(
        tooltip: 'Help',
        onPressed: () =>
            _showNotice(context, 'Support center is ready to help.'),
        icon: const Icon(Icons.help_outline_rounded),
      ),
    ],
    bottom: const PreferredSize(
      preferredSize: Size.fromHeight(1),
      child: Divider(height: 1),
    ),
  );
}

class _WorkspaceBrand extends StatelessWidget {
  const _WorkspaceBrand();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      AdaptiveWorkspaceScaffold._brandMark(),
      const SizedBox(width: 12),
      const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'FieldOps',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
          Text(
            'PRO',
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
            ),
          ),
        ],
      ),
    ],
  );
}

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.outlined = false,
    this.loading = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool outlined;
  final bool loading;
  @override
  Widget build(BuildContext context) {
    if (loading) {
      return SizedBox(
        width: double.infinity,
        height: 52,
        child: FilledButton(
          onPressed: null,
          child: const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
      );
    }
    final button = switch ((outlined, icon)) {
      (true, final IconData value) => OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(value),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.primary),
        ),
      ),
      (true, null) => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.primary),
        ),
        child: Text(label),
      ),
      (false, final IconData value) => FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(value),
        label: Text(label),
      ),
      (false, null) => FilledButton(onPressed: onPressed, child: Text(label)),
    };
    return SizedBox(width: double.infinity, height: 52, child: button);
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      ?action,
    ],
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.color = AppColors.primary});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .11),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
    ),
  );
}

class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.title,
    required this.child,
    this.actions,
    this.bottom,
    this.backLocation,
    this.onBack,
  });
  final String title;
  final Widget child;
  final List<Widget>? actions;
  final Widget? bottom;
  final String? backLocation;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) {
    final showBack = onBack != null || context.canPop() || backLocation != null;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: showBack
            ? IconButton(
                tooltip: 'Back',
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.ink,
                ),
                onPressed:
                    onBack ??
                    () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(backLocation!);
                      }
                    },
              )
            : null,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: actions,
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(child: child),
      bottomNavigationBar: bottom,
    );
  }
}
