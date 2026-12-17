import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/dependency_injection.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/presentation/auth_session.dart';
import '../../integrations/data/integration_repository.dart';
import '../data/customer_repository.dart';
import '../domain/customer_models.dart';
import 'customer_activity_widgets.dart';
import 'customer_blocs.dart';
import 'real_booking_page.dart';
import 'service_categories.dart';

class RealCustomerHomeTab extends StatefulWidget {
  const RealCustomerHomeTab({
    super.key,
    required this.onShowServices,
    required this.onShowBookings,
    required this.onShowAssistant,
  });

  final VoidCallback onShowServices;
  final VoidCallback onShowBookings;
  final VoidCallback onShowAssistant;

  @override
  State<RealCustomerHomeTab> createState() => _RealCustomerHomeTabState();
}

class _RealCustomerHomeTabState extends State<RealCustomerHomeTab> {
  String _searchQuery = '';
  String _filterCategoryId = 'ALL';
  String _filterBudget = 'Any budget';
  String _filterPricingType = 'ALL';

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _filterCategoryId != 'ALL' ||
      _filterBudget != 'Any budget' ||
      _filterPricingType != 'ALL';

  List<ServiceItem> _filteredServices(List<ServiceItem> services) {
    final q = _searchQuery.trim().toLowerCase();
    return services.where((service) {
      final categoryOk =
          _filterCategoryId == 'ALL' || service.categoryId == _filterCategoryId;
      final budgetOk = service.matchesBudgetFilter(_filterBudget);
      final pricingTypeOk = switch (_filterPricingType) {
        'FIXED' => !service.isRangePricing,
        'RANGE' => service.isRangePricing,
        _ => true,
      };
      final queryOk =
          q.isEmpty ||
          service.name.toLowerCase().contains(q) ||
          service.category.toLowerCase().contains(q) ||
          (service.description ?? '').toLowerCase().contains(q);
      return categoryOk && budgetOk && pricingTypeOk && queryOk;
    }).toList();
  }

  Future<void> _refresh() async {
    final bloc = context.read<CustomerDashboardBloc>();
    final done = bloc.stream.firstWhere((state) => !state.loading);
    bloc.add(DashboardLoaded());
    await done;
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<CustomerDashboardBloc, DashboardState>(
    builder: (context, state) {
      if (state.loading &&
          state.services.isEmpty &&
          state.categories.isEmpty &&
          state.bookings.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      if (state.error != null &&
          state.services.isEmpty &&
          state.categories.isEmpty) {
        return _RealStateFallback(
          message: state.error!,
          sessionExpired: state.sessionExpired,
          onRetry: () =>
              context.read<CustomerDashboardBloc>().add(DashboardLoaded()),
        );
      }

      final filtered = _filteredServices(state.services);
      final upcoming = state.upcomingBooking;
      final selectedAddress = _resolveSelectedAddress(state.addresses);

      return RefreshIndicator(
        onRefresh: _refresh,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                _header(context, state, selectedAddress),
                const SizedBox(height: 16),
                if (state.error != null) ...[
                  Card(
                    color: const Color(0xFFFFEEEE),
                    child: ListTile(
                      title: Text(
                        state.error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                      trailing: TextButton(
                        onPressed: state.sessionExpired
                            ? authSession.signOut
                            : () => context.read<CustomerDashboardBloc>().add(
                                DashboardLoaded(),
                              ),
                        child: Text(state.sessionExpired ? 'Sign in' : 'Retry'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  onChanged: (value) => setState(() => _searchQuery = value),
                  decoration: InputDecoration(
                    hintText: 'Search services…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'Filter services',
                      onPressed: () =>
                          _openFilterSheet(context, state.categories),
                      icon: Icon(
                        Icons.tune_rounded,
                        color: _hasActiveFilters
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                    ),
                  ),
                ),
                if (_hasActiveFilters) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.filter_alt_outlined,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${filtered.length} matching services',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => setState(() {
                          _searchQuery = '';
                          _filterCategoryId = 'ALL';
                          _filterBudget = 'Any budget';
                          _filterPricingType = 'ALL';
                        }),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                if (upcoming != null) ...[
                  _upcomingCard(context, upcoming),
                  const SizedBox(height: 18),
                ],
                const SectionTitle('Quick actions'),
                const SizedBox(height: 8),
                CustomerQuickActions(
                  actions: [
                    CustomerQuickAction(
                      label: 'Book service',
                      caption: 'Schedule a trusted pro',
                      icon: Icons.add_circle_outline_rounded,
                      color: Theme.of(context).colorScheme.primary,
                      onTap: () => context.push('/customer/booking'),
                    ),
                    CustomerQuickAction(
                      label: 'Track visit',
                      caption: 'Follow service progress',
                      icon: Icons.location_searching_rounded,
                      color: AppColors.success,
                      onTap: () {
                        if (upcoming != null) {
                          context.push('/customer/details', extra: upcoming);
                        } else {
                          _noActiveVisitSheet(context);
                        }
                      },
                    ),
                    CustomerQuickAction(
                      label: 'Book again',
                      caption: 'Repeat a past service',
                      icon: Icons.replay_rounded,
                      color: const Color(0xFF2563EB),
                      onTap: () {
                        final previousServiceId = state.bookings
                            .where((b) => b.serviceId?.isNotEmpty == true)
                            .firstOrNull
                            ?.serviceId;
                        if (previousServiceId != null) {
                          context.push(
                            '/customer/booking?serviceId=$previousServiceId',
                          );
                        } else {
                          context.push('/customer/booking');
                        }
                      },
                    ),
                    CustomerQuickAction(
                      label: 'Bills & receipts',
                      caption: 'Review booking invoices',
                      icon: Icons.receipt_long_outlined,
                      color: const Color(0xFF0F766E),
                      onTap: () =>
                          showRealInvoicesSheet(context, state.bookings),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const CustomerMaintenancePlanner(),
                const SizedBox(height: 24),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    height: 184,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          'assets/images/ac-promo.png',
                          fit: BoxFit.cover,
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xF2FFFFFF), Color(0x00FFFFFF)],
                              stops: [0, .74],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                'AC care, without\nthe wait',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Pricing and tax confirmed by the server',
                                style: TextStyle(color: AppColors.muted),
                              ),
                              const SizedBox(height: 10),
                              FilledButton(
                                onPressed: () {
                                  final acService = state.services
                                      .where(
                                        (s) =>
                                            s.name.toLowerCase().contains(
                                              'ac',
                                            ) ||
                                            s.category.toLowerCase().contains(
                                              'ac',
                                            ),
                                      )
                                      .firstOrNull;
                                  if (acService != null) {
                                    context.push(
                                      '/customer/booking?serviceId=${acService.id}',
                                      extra: acService,
                                    );
                                  } else {
                                    context.push('/customer/booking');
                                  }
                                },
                                child: const Text('Book now'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    const Expanded(
                      child: SectionTitle('What service do you need?'),
                    ),
                    TextButton(
                      onPressed: () => context.push('/customer/categories'),
                      child: const Text('See all'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (state.categories.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No service categories published yet.'),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 520 ? 4 : 3;
                      final visibleCategories = state.categories
                          .take(8)
                          .toList();
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.05,
                        ),
                        itemCount: visibleCategories.length,
                        itemBuilder: (_, index) {
                          final category = visibleCategories[index];
                          return Card(
                            margin: EdgeInsets.zero,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => context.push(
                                '/customer/categories/${category.id}',
                                extra: category,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: AppColors.softPrimary,
                                      child: Icon(
                                        categoryIconForName(category.name),
                                        color: AppColors.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      category.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    const Expanded(child: SectionTitle('Available services')),
                    TextButton(
                      onPressed: widget.onShowServices,
                      child: const Text('View all'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (filtered.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.search_off_rounded,
                            color: AppColors.muted,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _hasActiveFilters
                                ? 'No services match these filters'
                                : 'No services are currently available',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          if (_hasActiveFilters)
                            TextButton(
                              onPressed: () => setState(() {
                                _searchQuery = '';
                                _filterCategoryId = 'ALL';
                                _filterBudget = 'Any budget';
                              }),
                              child: const Text('Clear filters'),
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  SizedBox(
                    height: 156,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, index) {
                        final item = filtered[index];
                        return InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => context.push(
                            '/customer/booking?serviceId=${item.id}',
                            extra: item,
                          ),
                          child: Container(
                            width: 176,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: AppColors.softPrimary,
                                  child: Icon(
                                    categoryIconForName(
                                      '${item.name} ${item.category}',
                                    ),
                                    color: AppColors.primary,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  item.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${item.priceLabel} · ${item.minutes} min',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.muted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    const Expanded(child: SectionTitle('Recent bookings')),
                    TextButton(
                      onPressed: widget.onShowBookings,
                      child: const Text('See all'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (state.bookings.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'No recent booking activity yet. Book a service to get started.',
                      ),
                    ),
                  )
                else
                  CustomerActivityList(
                    entries: [
                      for (final booking in state.bookings.take(3))
                        CustomerActivityEntry(
                          title: booking.service,
                          subtitle: booking.scheduledAt != null
                              ? '${formatBookingLocalTime(booking.scheduledAt!)} · ${formatInr(booking.totalAmount)}'
                              : '${booking.date} · ${formatInr(booking.totalAmount)}',
                          actionLabel: 'View',
                          icon: Icons.event_note_outlined,
                          color: booking.status == 'Completed'
                              ? AppColors.success
                              : AppColors.primary,
                          onTap: () =>
                              context.push('/customer/details', extra: booking),
                        ),
                    ],
                  ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Need help choosing?',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            Text(
                              'Describe the issue and get suggestions.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: widget.onShowAssistant,
                        child: const Text('Ask AI'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  CustomerAddress? _resolveSelectedAddress(List<CustomerAddress> addresses) {
    final selectedId = customerSelectedAddressId.value;
    if (selectedId != null) {
      final match = addresses.where((x) => x.id == selectedId).firstOrNull;
      if (match != null) return match;
    }
    return addresses.firstOrNull;
  }

  Widget _header(
    BuildContext context,
    DashboardState state,
    CustomerAddress? selectedAddress,
  ) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    final name = state.account?.name ?? 'Customer';
    final initials = state.account?.initials ?? 'C';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.white,
            Theme.of(context).colorScheme.primaryContainer,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.primary,
                ),
                alignment: Alignment.center,
                child: Text(
                  initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      greeting,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<AppPalette>(
                tooltip: 'Change theme',
                icon: const Icon(Icons.palette_outlined),
                initialValue: appPalette.value,
                onSelected: selectAppPalette,
                itemBuilder: (context) => [
                  for (final palette in AppPalette.values)
                    CheckedPopupMenuItem(
                      value: palette,
                      checked: palette == appPalette.value,
                      child: Text(palette.label),
                    ),
                ],
              ),
              IconButton(
                tooltip: 'Notifications',
                onPressed: () => showRealNotificationsSheet(context),
                icon: const Icon(Icons.notifications_none_rounded),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Material(
            color: Colors.white.withValues(alpha: .86),
            borderRadius: BorderRadius.circular(15),
            child: InkWell(
              onTap: () => showRealAddressSheet(context, state.addresses),
              borderRadius: BorderRadius.circular(15),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_on_rounded,
                      size: 19,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        selectedAddress == null
                            ? 'Add your service address'
                            : '${selectedAddress.label} · ${selectedAddress.formatted}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.expand_more_rounded,
                      color: AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _upcomingCard(BuildContext context, CustomerBooking booking) =>
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFEAE7F2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'UPCOMING SERVICE',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 11,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                StatusPill(booking.displayStatus, color: AppColors.success),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              booking.service,
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              booking.scheduledAt != null
                  ? formatBookingLocalTime(booking.scheduledAt!)
                  : booking.date,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (booking.address != null) ...[
              const SizedBox(height: 6),
              Text(
                booking.address!.formatted,
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'ID: ${booking.id} · ${formatInr(booking.totalAmount)}',
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () =>
                    context.push('/customer/details', extra: booking),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('View booking details'),
              ),
            ),
          ],
        ),
      );

  void _noActiveVisitSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 30,
                backgroundColor: AppColors.softPrimary,
                child: Icon(
                  Icons.location_searching_rounded,
                  color: AppColors.primary,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'No active visit',
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              const Text(
                'Once a service is booked, status updates and assignment details will appear here.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              AppButton(
                label: 'Book a service',
                icon: Icons.add_rounded,
                onPressed: () {
                  Navigator.pop(sheet);
                  context.push('/customer/booking');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openFilterSheet(
    BuildContext context,
    List<ServiceCategoryItem> categories,
  ) {
    var draftCategory = _filterCategoryId;
    var draftBudget = _filterBudget;
    var draftPricingType = _filterPricingType;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, update) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Filter services',
                  style: Theme.of(sheet).textTheme.headlineMedium,
                ),
                const SizedBox(height: 14),
                const Text(
                  'Category',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: draftCategory == 'ALL',
                      onSelected: (_) => update(() => draftCategory = 'ALL'),
                    ),
                    for (final category in categories)
                      ChoiceChip(
                        label: Text(category.name),
                        selected: draftCategory == category.id,
                        onSelected: (_) =>
                            update(() => draftCategory = category.id),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text(
                  'Budget',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ['Any budget', 'Under ₹500', '₹500–₹1000', '₹1000+']
                      .map(
                        (value) => ChoiceChip(
                          label: Text(value),
                          selected: draftBudget == value,
                          onSelected: (_) => update(() => draftBudget = value),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Pricing type',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      const [
                            ('ALL', 'All prices'),
                            ('FIXED', 'Fixed price'),
                            ('RANGE', 'Price range'),
                          ]
                          .map(
                            (entry) => ChoiceChip(
                              label: Text(entry.$2),
                              selected: draftPricingType == entry.$1,
                              onSelected: (_) =>
                                  update(() => draftPricingType = entry.$1),
                            ),
                          )
                          .toList(),
                ),
                const SizedBox(height: 20),
                AppButton(
                  label: 'Apply filters',
                  onPressed: () {
                    setState(() {
                      _filterCategoryId = draftCategory;
                      _filterBudget = draftBudget;
                      _filterPricingType = draftPricingType;
                    });
                    Navigator.pop(sheet);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class RealCustomerServicesTab extends StatelessWidget {
  const RealCustomerServicesTab({super.key});

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<CustomerDashboardBloc, DashboardState>(
    builder: (context, state) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Services for your home',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: state.loading && state.categories.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : state.error != null && state.categories.isEmpty
                  ? _RealStateFallback(
                      message: state.error!,
                      sessionExpired: state.sessionExpired,
                      onRetry: () => context.read<CustomerDashboardBloc>().add(
                        DashboardLoaded(),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () async {
                        final bloc = context.read<CustomerDashboardBloc>();
                        final done = bloc.stream.firstWhere((s) => !s.loading);
                        bloc.add(DashboardLoaded());
                        await done;
                      },
                      child: state.categories.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                SizedBox(height: 80),
                                Center(
                                  child: Text('No services available yet.'),
                                ),
                              ],
                            )
                          : ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                for (final category in state.categories)
                                  () {
                                    final count = state.services
                                        .where(
                                          (s) =>
                                              s.categoryId == category.id ||
                                              (s.categoryId == null &&
                                                  s.category == category.name),
                                        )
                                        .length;
                                    return Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: ListTile(
                                        onTap: () => context.push(
                                          '/customer/categories/${category.id}',
                                          extra: category,
                                        ),
                                        leading: CircleAvatar(
                                          backgroundColor:
                                              AppColors.softPrimary,
                                          child: Icon(
                                            categoryIconForName(category.name),
                                            color: AppColors.primary,
                                          ),
                                        ),
                                        title: Text(
                                          category.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        subtitle: Text(
                                          category.description?.isNotEmpty ==
                                                  true
                                              ? '${category.description!} · $count ${count == 1 ? 'service' : 'services'}'
                                              : '$count ${count == 1 ? 'service' : 'services'}',
                                        ),
                                        trailing: const Icon(
                                          Icons.chevron_right_rounded,
                                        ),
                                      ),
                                    );
                                  }(),
                              ],
                            ),
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

class RealCustomerProfileTab extends StatelessWidget {
  const RealCustomerProfileTab({super.key, required this.onConfirmLogout});

  final VoidCallback onConfirmLogout;

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<CustomerDashboardBloc, DashboardState>(
    builder: (context, state) {
      final account = state.account;
      final completedCount = state.bookings
          .where((b) => b.status == 'Completed')
          .length;
      final selectedAddress =
          state.addresses
              .where((x) => x.id == customerSelectedAddressId.value)
              .firstOrNull ??
          state.addresses.firstOrNull;
      return SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text('Account', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primary, AppColors.secondary],
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: Colors.white24,
                    child: Text(
                      account?.initials ?? 'C',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account?.name ?? 'Customer account',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (account?.email.isNotEmpty == true)
                          Text(
                            account!.email,
                            style: const TextStyle(color: Colors.white70),
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.verified_rounded, color: Colors.white),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${state.bookings.length} bookings',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const Text(
                            'Total',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$completedCount completed',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const Text(
                            'Services',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                onTap: () => showRealAddressSheet(context, state.addresses),
                leading: const CircleAvatar(
                  backgroundColor: AppColors.softPrimary,
                  child: Icon(
                    Icons.location_on_outlined,
                    color: AppColors.primary,
                  ),
                ),
                title: const Text(
                  'Service addresses',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  selectedAddress?.formatted ?? 'Add a service address',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            Card(
              child: ListTile(
                onTap: () => showRealNotificationsSheet(context),
                leading: const CircleAvatar(
                  backgroundColor: AppColors.softPrimary,
                  child: Icon(
                    Icons.notifications_none_rounded,
                    color: AppColors.primary,
                  ),
                ),
                title: const Text(
                  'Notifications',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text('Booking and job updates'),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            Card(
              child: ListTile(
                onTap: () => showRealInvoicesSheet(context, state.bookings),
                leading: const CircleAvatar(
                  backgroundColor: AppColors.softPrimary,
                  child: Icon(
                    Icons.receipt_long_outlined,
                    color: AppColors.primary,
                  ),
                ),
                title: const Text(
                  'Bills & invoices',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text('Server-confirmed totals and tax'),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Log out',
              icon: Icons.logout_rounded,
              outlined: true,
              onPressed: onConfirmLogout,
            ),
          ],
        ),
      );
    },
  );
}

Future<void> showRealAddressSheet(
  BuildContext context,
  List<CustomerAddress> addresses,
) async {
  final repo = sl<CustomerRepository>();
  final bloc = context.read<CustomerDashboardBloc>();
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Service addresses',
              style: Theme.of(sheet).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (addresses.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('No saved addresses yet.'),
              )
            else
              for (final item in addresses)
                Card(
                  child: ListTile(
                    onTap: () {
                      customerSelectedAddressId.value = item.id;
                      Navigator.pop(sheet);
                    },
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.softPrimary,
                      child: Icon(
                        Icons.home_outlined,
                        color: AppColors.primary,
                      ),
                    ),
                    title: Text('${item.label} · PIN ${item.postalCode}'),
                    subtitle: Text(item.formatted),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit address',
                          onPressed: () async {
                            Navigator.pop(sheet);
                            final updated = await showAddAddressDialog(
                              context,
                              repo,
                              initial: item,
                            );
                            if (updated != null) {
                              customerSelectedAddressId.value = updated.id;
                              bloc.add(DashboardLoaded());
                            }
                          },
                          icon: const Icon(Icons.edit_outlined, size: 20),
                        ),
                        if ((customerSelectedAddressId.value ??
                                addresses.first.id) ==
                            item.id)
                          const Icon(
                            Icons.check_circle,
                            color: AppColors.success,
                          ),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 8),
            AppButton(
              label: 'Add new address',
              icon: Icons.add_location_alt_outlined,
              onPressed: () async {
                Navigator.pop(sheet);
                final created = await showAddAddressDialog(context, repo);
                if (created != null) {
                  customerSelectedAddressId.value = created.id;
                  bloc.add(DashboardLoaded());
                }
              },
            ),
          ],
        ),
      ),
    ),
  );
}

void showRealNotificationsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: FutureBuilder<List<dynamic>>(
          future: sl<IntegrationRepository>().notifications(),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(
                height: 160,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('Could not load notifications.'),
              );
            }
            final rows = (snapshot.data ?? const [])
                .whereType<Map<String, dynamic>>()
                .toList();
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notifications',
                  style: Theme.of(sheet).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                if (rows.isEmpty)
                  const Text('No notifications yet.')
                else
                  for (final item in rows.take(8))
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.softPrimary,
                          child: Icon(
                            Icons.notifications_outlined,
                            color: AppColors.primary,
                          ),
                        ),
                        title: Text(
                          '${item['title'] ?? 'Update'}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text('${item['body'] ?? ''}'),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

void showRealInvoicesSheet(
  BuildContext context,
  List<CustomerBooking> bookings,
) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bills & invoices',
              style: Theme.of(sheet).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            const Text('Server-confirmed subtotal, tax and total per booking.'),
            const SizedBox(height: 14),
            if (bookings.isEmpty)
              const Text('No invoices yet.')
            else
              for (final booking in bookings.take(6))
                Card(
                  child: ListTile(
                    onTap: () {
                      Navigator.pop(sheet);
                      context.push('/customer/details', extra: booking);
                    },
                    title: Text(
                      booking.service,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      '${booking.invoiceNumber ?? booking.id} · ${booking.displayStatus}',
                    ),
                    trailing: Text(
                      formatInr(booking.totalAmount),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
          ],
        ),
      ),
    ),
  );
}

class RealBookingDetailsView extends StatefulWidget {
  const RealBookingDetailsView({super.key, this.booking});

  final CustomerBooking? booking;

  @override
  State<RealBookingDetailsView> createState() => _RealBookingDetailsViewState();
}

class _RealBookingDetailsViewState extends State<RealBookingDetailsView> {
  Future<CustomerBooking?>? _future;

  @override
  void initState() {
    super.initState();
    if (widget.booking == null) {
      _loadLatest();
    } else {
      _future = Future.value(widget.booking);
    }
  }

  void _loadLatest() {
    final repo = sl<CustomerRepository>();
    _future = repo.bookings().then((list) => list.firstOrNull);
  }

  @override
  Widget build(BuildContext context) => AppShell(
    title: 'Booking details',
    backLocation: '/customer',
    child: FutureBuilder<CustomerBooking?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not load booking details.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => setState(_loadLatest),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        final booking = snapshot.data;
        if (booking == null) {
          return const Center(child: Text('Booking not found.'));
        }

        final statusCode = (booking.rawStatus ?? booking.status).toUpperCase();
        final assigned =
            booking.technicianName != null ||
            const {
              'ASSIGNED',
              'ACCEPTED',
              'EN_ROUTE',
              'IN_PROGRESS',
              'COMPLETED',
            }.contains(statusCode);
        final inProgress = const {
          'EN_ROUTE',
          'IN_PROGRESS',
          'COMPLETED',
        }.contains((booking.jobStatus ?? statusCode).toUpperCase());
        final completed = statusCode == 'COMPLETED';

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF5B2EEA), Color(0xFF8B5CF6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusPill(booking.displayStatus, color: Colors.white),
                  const SizedBox(height: 14),
                  Text(
                    booking.service,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Booking ID: ${booking.id}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 8),
                  if (booking.scheduledAt != null)
                    Text(
                      formatBookingLocalTime(booking.scheduledAt!),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (booking.address != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      booking.address!.formatted,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            const SectionTitle('Service status'),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.success,
                    ),
                    title: const Text('Booking saved on server'),
                    subtitle: Text('Status: ${booking.displayStatus}'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      assigned
                          ? Icons.check_circle_rounded
                          : Icons.schedule_outlined,
                      color: assigned ? AppColors.success : AppColors.primary,
                    ),
                    title: Text(
                      booking.technicianName != null
                          ? 'Assigned to ${booking.technicianName}'
                          : assigned
                          ? 'Technician assigned'
                          : 'Awaiting eligible technician',
                    ),
                    subtitle: Text(
                      assigned
                          ? 'Your technician will arrive at the scheduled time.'
                          : 'Available for matching technicians or manager assignment.',
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      completed
                          ? Icons.check_circle_rounded
                          : inProgress
                          ? Icons.timelapse_rounded
                          : Icons.radio_button_unchecked,
                      color: completed
                          ? AppColors.success
                          : inProgress
                          ? AppColors.primary
                          : AppColors.muted,
                    ),
                    title: Text(
                      completed
                          ? 'Service completed'
                          : inProgress
                          ? 'Service in progress'
                          : 'Service pending',
                    ),
                  ),
                ],
              ),
            ),
            if (booking.instructions?.isNotEmpty == true) ...[
              const SizedBox(height: 18),
              const SectionTitle('Instructions'),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(booking.instructions!),
                ),
              ),
            ],
            const SizedBox(height: 18),
            const SectionTitle('Invoice summary'),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (booking.invoiceNumber != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Invoice: ${booking.invoiceNumber}',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ),
                    if (booking.subtotalAmount != null)
                      _InvoiceLine(
                        'Subtotal',
                        formatInr(booking.subtotalAmount!),
                      ),
                    if (booking.taxAmount != null)
                      _InvoiceLine('Tax', formatInr(booking.taxAmount!)),
                    const Divider(height: 20),
                    _InvoiceLine(
                      'Total',
                      formatInr(booking.totalAmount),
                      strong: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _InvoiceLine extends StatelessWidget {
  const _InvoiceLine(this.label, this.value, {this.strong = false});
  final String label, value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: strong ? AppColors.ink : AppColors.muted,
              fontWeight: strong ? FontWeight.w900 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: strong ? FontWeight.w900 : FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _RealStateFallback extends StatelessWidget {
  const _RealStateFallback({
    required this.message,
    required this.sessionExpired,
    required this.onRetry,
  });

  final String message;
  final bool sessionExpired;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            sessionExpired
                ? Icons.lock_clock_outlined
                : Icons.cloud_off_outlined,
            size: 46,
            color: AppColors.muted,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: sessionExpired ? authSession.signOut : onRetry,
            child: Text(sessionExpired ? 'Sign in again' : 'Retry'),
          ),
        ],
      ),
    ),
  );
}
