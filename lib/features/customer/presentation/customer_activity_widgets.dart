import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';

class CustomerQuickAction {
  const CustomerQuickAction({
    required this.label,
    required this.caption,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String caption;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

class CustomerQuickActions extends StatelessWidget {
  const CustomerQuickActions({super.key, required this.actions});

  final List<CustomerQuickAction> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final availableWidth = constraints.maxWidth / textScale;
      if (availableWidth < 620) {
        final cardWidth = (constraints.maxWidth - 24) / 4;
        return SizedBox(
          height: 80 * textScale,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: actions.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final action = actions[index];
              return SizedBox(
                width: cardWidth,
                child: Material(
                  color: action.color.withValues(alpha: .06),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: action.color.withValues(alpha: .20),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: action.onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: action.color.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              action.icon,
                              color: action.color,
                              size: 19,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            action.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      }
      final columns = 3;
      final hasOrphan = columns > 1 && actions.length % columns == 1;
      final gridCount = hasOrphan ? actions.length - 1 : actions.length;
      final extent = 40 + 58 * textScale;
      return Column(
        children: [
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: gridCount,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: extent,
            ),
            itemBuilder: (context, index) =>
                _QuickActionTile(action: actions[index]),
          ),
          if (hasOrphan) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: extent * 0.85,
              width: double.infinity,
              child: _QuickActionTile(action: actions.last),
            ),
          ],
        ],
      );
    },
  );
}

class CustomerMaintenancePlanner extends StatelessWidget {
  const CustomerMaintenancePlanner({super.key});

  static const _suggestions = [
    (
      service: 'AC maintenance',
      cadence: 'Before peak summer',
      icon: Icons.ac_unit_rounded,
      color: Color(0xFF2563EB),
    ),
    (
      service: 'Water purifier service',
      cadence: 'Every 6 months',
      icon: Icons.water_drop_outlined,
      color: Color(0xFF0F766E),
    ),
    (
      service: 'Pest control',
      cadence: 'Every 3–6 months',
      icon: Icons.pest_control_rodent_rounded,
      color: Color(0xFFB45309),
    ),
  ];

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: Theme.of(
      context,
    ).colorScheme.primaryContainer.withValues(alpha: .65),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: .14),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _openPlanner(context),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.softPrimary,
                borderRadius: BorderRadius.circular(15),
              ),
              child: const Icon(
                Icons.event_repeat_rounded,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Home care planner',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Plan recurring upkeep before it becomes a repair.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    ),
  );

  void _openPlanner(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'A simple home care plan',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              const Text(
                'A few recurring services can help prevent avoidable breakdowns.',
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 14),
              for (final item in _suggestions)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: item.color.withValues(alpha: .12),
                    child: Icon(item.icon, color: item.color),
                  ),
                  title: Text(
                    item.service,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(item.cadence),
                  trailing: const Icon(Icons.arrow_forward_rounded, size: 18),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.push('/customer/booking', extra: item.service);
                  },
                ),
              const SizedBox(height: 4),
              const Text(
                'These are general suggestions. Choose a service and date that suit your home.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({required this.action});

  final CustomerQuickAction action;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${action.label}. ${action.caption}',
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: action.onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: action.color.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(action.icon, color: action.color, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      action.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      action.caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 11,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CustomerActivityEntry {
  const CustomerActivityEntry({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

class CustomerActivityList extends StatelessWidget {
  const CustomerActivityList({super.key, required this.entries});

  final List<CustomerActivityEntry> entries;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var index = 0; index < entries.length; index++) ...[
          _ActivityTile(entry: entries[index]),
          if (index < entries.length - 1)
            const Divider(indent: 68, endIndent: 16),
        ],
      ],
    ),
  );
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.entry});

  final CustomerActivityEntry entry;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: entry.onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
    leading: Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: entry.color.withValues(alpha: .11),
        shape: BoxShape.circle,
      ),
      child: Icon(entry.icon, color: entry.color, size: 21),
    ),
    title: Text(
      entry.title,
      style: const TextStyle(fontWeight: FontWeight.w800),
    ),
    subtitle: Text(entry.subtitle),
    trailing: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          entry.actionLabel,
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        const Icon(
          Icons.chevron_right_rounded,
          size: 18,
          color: AppColors.muted,
        ),
      ],
    ),
  );
}
