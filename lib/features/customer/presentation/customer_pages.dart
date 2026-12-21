import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../app/dependency_injection.dart';
import '../../../core/network/api_client.dart';
import '../../../core/notifications/firebase_messaging_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../admin/data/admin_repository.dart';
import '../../auth/presentation/auth_session.dart';
import '../../integrations/data/integration_repository.dart';
import '../data/customer_repository.dart';
import '../domain/customer_models.dart';
import '../domain/demo_catalog_store.dart';
import 'customer_activity_widgets.dart';
import 'customer_blocs.dart';
import 'map_location_picker.dart';
import 'service_categories.dart';
import 'real_booking_page.dart';
import 'real_customer_views.dart';

final customerHasUpcomingBooking = ValueNotifier<bool>(false);
final customerUpcomingServiceName = ValueNotifier<String>('AC maintenance');
final customerUpcomingSchedule = ValueNotifier<String>('Tomorrow · 10:00 AM');
final customerAssignedTechnicianName = ValueNotifier<String?>(null);
final customerPaymentMethod = ValueNotifier<String>('Pay after service');
final customerServiceAddress = ValueNotifier<String>(
  'Connaught Place, New Delhi, Delhi, 110001',
);

class _AssistantMessage {
  const _AssistantMessage({
    required this.text,
    required this.fromUser,
    this.recommendedService,
  });

  final String text;
  final bool fromUser;
  final String? recommendedService;
}

class _AssistantTypingBubble extends StatelessWidget {
  const _AssistantTypingBubble();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 10),
          Text('Finding the best service…'),
        ],
      ),
    ),
  );
}

class _PromoArrow extends StatelessWidget {
  const _PromoArrow({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon),
    style: IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: .88),
      foregroundColor: AppColors.ink,
      shadowColor: Colors.black12,
      elevation: 2,
    ),
  );
}

class CustomerHomePage extends StatefulWidget {
  const CustomerHomePage({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<CustomerHomePage> createState() => _CustomerHomePageState();
}

class _CustomerHomePageState extends State<CustomerHomePage> {
  static const _promotions = [
    (
      title: 'AC care, without\nthe wait',
      subtitle: 'Limited offer · up to 20% off',
      action: 'Book AC service',
      image: 'assets/images/ac-promo.png',
      service: 'AC deep service',
      accent: Color(0xFF6738E8),
    ),
    (
      title: 'A cleaner home,\nmore time for you',
      subtitle: 'Professional cleaning from ₹1,299',
      action: 'Book cleaning',
      image: 'assets/images/cleaning-service.png',
      service: 'Premium home cleaning',
      accent: Color(0xFF0F766E),
    ),
    (
      title: 'Leaks fixed before\nthey become costly',
      subtitle: 'Trusted plumbers available today',
      action: 'Find a plumber',
      image: 'assets/images/plumbing-service.png',
      service: 'Leak repair',
      accent: Color(0xFF2563EB),
    ),
    (
      title: 'Keep every appliance\nrunning smoothly',
      subtitle: 'Preventive inspection from ₹399',
      action: 'Book inspection',
      image: 'assets/images/categories/appliance_repair.png',
      service: 'Appliance inspection',
      accent: Color(0xFFB45309),
    ),
  ];

  int tab = 0;
  int promoIndex = 0;
  int unreadNotifications = customerHasUpcomingBooking.value ? 2 : 1;
  String filterCategory = 'All services';
  String filterBudget = 'Any budget';
  String filterTiming = 'Any time';
  double filterRating = 0;
  String customerAddress = customerServiceAddress.value;
  String bookingFilter = 'All';
  String bookingSchedule = customerUpcomingSchedule.value;
  String preferredVisitTime = 'Morning';
  String customerLanguage = 'English';
  bool preferSameTechnician = true;
  bool locating = false;
  bool assistantLoading = false;
  String? assistantRecommendedService;
  final assistantController = TextEditingController();
  final assistantScrollController = ScrollController();
  final assistantMessages = <_AssistantMessage>[
    const _AssistantMessage(
      text:
          'Hi! I can help identify the right home service. Tell me what is happening, where the problem is, and when it started.',
      fromUser: false,
    ),
  ];
  late final PageController _promoController;
  Timer? _promoTimer;
  bool _promoHovered = false;

  CustomerDashboardBloc? _dashboardBloc;
  StreamSubscription<ForegroundNotification>? _fcmSubscription;

  @override
  void initState() {
    super.initState();
    tab = widget.initialTab.clamp(0, 4);
    _promoController = PageController();
    _startPromoRotation();
    customerHasUpcomingBooking.addListener(_handleBookingStateChanged);
    customerUpcomingSchedule.addListener(_handleScheduleChanged);
    DemoCatalogStore.instance.version.addListener(_handleCatalogChanged);
    _fcmSubscription = FirebaseMessagingService.foregroundNotifications.listen((
      _,
    ) {
      if (mounted) setState(() => unreadNotifications++);
    });
    if (!ApiConfig.useMocks) {
      _dashboardBloc = CustomerDashboardBloc(sl<CustomerRepository>())
        ..add(DashboardLoaded());
      customerBookingsVersion.addListener(_refreshDashboard);
      customerSelectedAddressId.addListener(_handleAddressChanged);
    }
  }

  @override
  void didUpdateWidget(covariant CustomerHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab) {
      setState(() => tab = widget.initialTab.clamp(0, 4));
      if (!ApiConfig.useMocks) {
        _dashboardBloc?.add(DashboardLoaded());
      }
    }
  }

  void _refreshDashboard() {
    _dashboardBloc?.add(DashboardLoaded());
  }

  void _handleAddressChanged() {
    if (mounted) setState(() {});
  }

  void _handleBookingStateChanged() {
    if (!mounted) return;
    setState(() {
      if (customerHasUpcomingBooking.value) {
        unreadNotifications++;
        bookingSchedule = customerUpcomingSchedule.value;
        tab = 2;
      } else {
        unreadNotifications = 1;
      }
    });
  }

  void _handleScheduleChanged() {
    if (!mounted) return;
    setState(() => bookingSchedule = customerUpcomingSchedule.value);
  }

  void _handleCatalogChanged() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _fcmSubscription?.cancel();
    _promoTimer?.cancel();
    _promoController.dispose();
    customerHasUpcomingBooking.removeListener(_handleBookingStateChanged);
    customerUpcomingSchedule.removeListener(_handleScheduleChanged);
    DemoCatalogStore.instance.version.removeListener(_handleCatalogChanged);
    customerBookingsVersion.removeListener(_refreshDashboard);
    customerSelectedAddressId.removeListener(_handleAddressChanged);
    _dashboardBloc?.close();
    assistantController.dispose();
    assistantScrollController.dispose();
    super.dispose();
  }

  void _startPromoRotation() {
    _promoTimer?.cancel();
    _promoTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_promoHovered || !_promoController.hasClients) return;
      _showPromo((promoIndex + 1) % _promotions.length);
    });
  }

  void _showPromo(int index) {
    if (!_promoController.hasClients) return;
    _promoController.animateToPage(
      index,
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeInOutCubic,
    );
  }

  static List<DemoServiceRecord> get _demoServices =>
      DemoCatalogStore.instance.featuredServices;

  static const bookingHistory =
      <({String service, String date, int price, String status})>[
        (
          service: 'Premium home cleaning',
          date: '09 Nov 2026',
          price: 1299,
          status: 'Completed',
        ),
        (
          service: 'Leak & tap repair',
          date: '21 Oct 2026',
          price: 499,
          status: 'Cancelled',
        ),
      ];

  bool get hasActiveFilters =>
      filterCategory != 'All services' ||
      filterBudget != 'Any budget' ||
      filterTiming != 'Any time' ||
      filterRating > 0;

  List<DemoServiceRecord> get filteredServices => _demoServices.where((entry) {
    final service = entry.item;
    final categoryMatches =
        filterCategory == 'All services' ||
        service.category.toLowerCase() == filterCategory.toLowerCase();
    final budgetMatches = service.matchesBudgetFilter(filterBudget);
    final timingMatches =
        filterTiming == 'Any time' || entry.timing == filterTiming;
    return categoryMatches &&
        budgetMatches &&
        timingMatches &&
        service.rating >= filterRating;
  }).toList();
  @override
  Widget build(BuildContext context) {
    final scaffold = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Theme.of(context).colorScheme.surface,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: AdaptiveWorkspaceScaffold(
        selectedIndex: tab,
        onSelected: (v) => setState(() => tab = v),
        destinations: const [
          WorkspaceDestination('Home', Icons.home_outlined, Icons.home_rounded),
          WorkspaceDestination(
            'Services',
            Icons.grid_view_outlined,
            Icons.grid_view_rounded,
            compactLabel: 'Browse',
          ),
          WorkspaceDestination(
            'Bookings',
            Icons.event_note_outlined,
            Icons.event_note_rounded,
            compactLabel: 'Visits',
          ),
          WorkspaceDestination(
            'Assistant',
            Icons.auto_awesome_outlined,
            Icons.auto_awesome_rounded,
            compactLabel: 'Assist',
          ),
          WorkspaceDestination(
            'Profile',
            Icons.account_circle_outlined,
            Icons.account_circle_rounded,
            compactLabel: 'Me',
          ),
        ],
        body: SafeArea(
          child: IndexedStack(
            index: tab,
            children: ApiConfig.useMocks
                ? [
                    _home(context),
                    _services(context),
                    _bookings(context),
                    _assistant(context),
                    _profile(context),
                  ]
                : [
                    RealCustomerHomeTab(
                      onShowServices: () => setState(() => tab = 1),
                      onShowBookings: () => setState(() => tab = 2),
                      onShowAssistant: () => setState(() => tab = 3),
                    ),
                    const RealCustomerServicesTab(),
                    const RealBookingHistoryPanel(),
                    _assistant(context),
                    RealCustomerProfileTab(
                      onConfirmLogout: () => _confirmLogout(context),
                    ),
                  ],
          ),
        ),
      ),
    );
    if (_dashboardBloc != null) {
      return BlocProvider.value(value: _dashboardBloc!, child: scaffold);
    }
    return scaffold;
  }

  Widget _home(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1180),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _homeHeader(context),
          const SizedBox(height: 8),
          TextField(
            readOnly: true,
            onTap: () => _searchSheet(context),
            decoration: InputDecoration(
              hintText: 'Search AC repair, plumbing…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Filter services',
                onPressed: () => _filterSheet(context),
                icon: Icon(
                  Icons.tune_rounded,
                  color: hasActiveFilters
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
              ),
            ),
          ),
          if (hasActiveFilters) ...[
            const SizedBox(height: 2),
            Row(
              children: [
                const Icon(
                  Icons.filter_alt_outlined,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  '${filteredServices.length} matching services',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _clearFilters,
                  child: const Text('Clear'),
                ),
              ],
            ),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                if (filterCategory != 'All services') filterCategory,
                if (filterBudget != 'Any budget') filterBudget,
                if (filterTiming != 'Any time') filterTiming,
                if (filterRating > 0)
                  '${filterRating.toStringAsFixed(1)}+ rating',
              ].map((label) => Chip(label: Text(label))).toList(),
            ),
          ],
          const SizedBox(height: 6),
          if (customerHasUpcomingBooking.value) ...[
            _upcomingServiceCard(context),
            const SizedBox(height: 18),
          ],
          Row(
            children: [
              const Expanded(child: SectionTitle('Quick actions')),
              TextButton(
                onPressed: () => _activitySheet(context),
                child: const Text('View activity'),
              ),
            ],
          ),
          const SizedBox(height: 4),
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
                label: 'Urgent help',
                caption: 'Find priority home repair',
                icon: Icons.emergency_outlined,
                color: AppColors.error,
                onTap: () => _urgentHelpSheet(context),
              ),
              CustomerQuickAction(
                label: 'Track visit',
                caption: 'Follow service progress',
                icon: Icons.location_searching_rounded,
                color: AppColors.success,
                onTap: () => _trackService(context),
              ),
              CustomerQuickAction(
                label: 'Book again',
                caption: 'Repeat a past service',
                icon: Icons.replay_rounded,
                color: const Color(0xFF2563EB),
                onTap: () => context.push(
                  '/customer/booking',
                  extra: 'Premium home cleaning',
                ),
              ),
              CustomerQuickAction(
                label: 'Bills & receipts',
                caption: 'Review service payments',
                icon: Icons.receipt_long_outlined,
                color: const Color(0xFF0F766E),
                onTap: () => _invoiceSheet(context),
              ),
              CustomerQuickAction(
                label: 'Rate service',
                caption: 'Share your experience',
                icon: Icons.star_outline_rounded,
                color: AppColors.warning,
                onTap: () => _ratingSheet(context),
              ),
              CustomerQuickAction(
                label: 'Get support',
                caption: 'Register and track complaints',
                icon: Icons.support_agent_rounded,
                color: const Color(0xFFDB2777),
                onTap: () => _supportSheet(context),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const CustomerMaintenancePlanner(),
          const SizedBox(height: 14),
          _promoCarousel(context),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(child: SectionTitle('What service do you need?')),
              TextButton(
                onPressed: () => context.push('/customer/categories'),
                child: const Text('See all'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1000
                  ? 6
                  : constraints.maxWidth >= 520
                  ? 4
                  : 3;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: .9,
                ),
                itemCount: 8,
                itemBuilder: (_, i) => CategoryCard(
                  category: i < 7
                      ? serviceCategories[i]
                      : serviceCategories.last,
                ),
              );
            },
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              const Expanded(child: SectionTitle('Popular services')),
              TextButton(
                onPressed: () => setState(() => tab = 1),
                child: const Text('View all'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (filteredServices.isEmpty)
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  const Icon(Icons.search_off_rounded, color: AppColors.muted),
                  const SizedBox(height: 8),
                  const Text(
                    'No services match these filters',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextButton(
                    onPressed: _clearFilters,
                    child: const Text('Clear filters'),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(16) > 19
                  ? 204
                  : 188,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: filteredServices.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final entry = filteredServices[i];
                  final service = entry.item;
                  return InkWell(
                    onTap: () =>
                        context.push('/customer/booking', extra: service),
                    child: Container(
                      width: 158,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(
                              entry.image,
                              height: 90,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            service.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            service.isRangePricing
                                ? '${service.priceLabel} · ${service.rating} ★'
                                : 'From ${service.priceLabel} · ${service.rating} ★',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 28),
          Row(
            children: [
              const Expanded(child: SectionTitle('Recent activity')),
              TextButton(
                onPressed: () => _activitySheet(context),
                child: const Text('See all'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          CustomerActivityList(
            entries: [
              if (customerHasUpcomingBooking.value)
                CustomerActivityEntry(
                  title: 'Service visit scheduled',
                  subtitle:
                      '${customerUpcomingServiceName.value} · ${customerUpcomingSchedule.value}',
                  actionLabel: 'Track',
                  icon: Icons.event_available_outlined,
                  color: AppColors.success,
                  onTap: () => context.push('/customer/details'),
                )
              else
                CustomerActivityEntry(
                  title: 'Home cleaning completed',
                  subtitle: '09 Nov 2026 · Professional cleaning',
                  actionLabel: 'Rate',
                  icon: Icons.check_circle_outline_rounded,
                  color: AppColors.success,
                  onTap: () => _ratingSheet(context),
                ),
              CustomerActivityEntry(
                title: 'Invoice FO-1774 paid',
                subtitle: '₹1,299 · UPI · 09 Nov 2026',
                actionLabel: 'Receipt',
                icon: Icons.receipt_long_outlined,
                color: const Color(0xFF0F766E),
                onTap: () => _invoiceSheet(context),
              ),
            ],
          ),
          const SizedBox(height: 28),
          const SectionTitle('Home care plans'),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              onTap: () => _homeCarePlansSheet(context),
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFE7DFFF),
                child: Icon(Icons.verified_outlined, color: AppColors.primary),
              ),
              title: const Text('Save on routine maintenance'),
              subtitle: const Text(
                'Explore annual plans with priority support',
              ),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
          if (ApiConfig.useMocks) ...[
            const SizedBox(height: 24),
            const SectionTitle('Offers for you'),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.local_offer_outlined,
                  color: AppColors.primary,
                ),
                title: const Text('FIELD20 · 20% off your first booking'),
                subtitle: const Text('New customer offer · terms apply'),
                trailing: IconButton(
                  icon: const Icon(Icons.copy_outlined),
                  tooltip: 'Copy FIELD20',
                  onPressed: () async {
                    await Clipboard.setData(
                      const ClipboardData(text: 'FIELD20'),
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('FIELD20 copied')),
                    );
                  },
                ),
              ),
            ),
          ],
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
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => tab = 3),
                  child: const Text('Ask AI'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _promoCarousel(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final desktop = constraints.maxWidth >= 800;
      return MouseRegion(
        onEnter: (_) => _promoHovered = true,
        onExit: (_) => _promoHovered = false,
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SizedBox(
                height: desktop ? 276 : 178,
                child: Stack(
                  children: [
                    PageView.builder(
                      controller: _promoController,
                      itemCount: _promotions.length,
                      onPageChanged: (index) {
                        if (mounted) setState(() => promoIndex = index);
                      },
                      itemBuilder: (context, index) {
                        final promo = _promotions[index];
                        return Semantics(
                          label: '${promo.title}. ${promo.subtitle}',
                          button: true,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(promo.image, fit: BoxFit.cover),
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Color(0xFAFFFFFF),
                                      Color(0xE8FFFFFF),
                                      Color(0x30FFFFFF),
                                    ],
                                    stops: [0, .34, .78],
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: desktop ? 28 : 16,
                                  vertical: desktop ? 22 : 14,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: desktop ? 430 : 260,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (desktop) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: promo.accent.withValues(
                                                alpha: .1,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              'FEATURED SERVICE',
                                              style: TextStyle(
                                                color: promo.accent,
                                                fontWeight: FontWeight.w900,
                                                fontSize: 10,
                                                letterSpacing: 1,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                        ],
                                        Text(
                                          promo.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: desktop ? 30 : 20,
                                            height: 1.1,
                                            fontWeight: FontWeight.w900,
                                            color: AppColors.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 7),
                                        Text(
                                          ApiConfig.useMocks
                                              ? promo.subtitle
                                              : 'Pricing and tax confirmed by the server',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: AppColors.muted,
                                            fontSize: desktop ? 14 : 12,
                                          ),
                                        ),
                                        SizedBox(height: desktop ? 13 : 9),
                                        FilledButton.icon(
                                          style: FilledButton.styleFrom(
                                            backgroundColor: promo.accent,
                                            minimumSize: Size(
                                              0,
                                              desktop ? 50 : 40,
                                            ),
                                            padding: EdgeInsets.symmetric(
                                              horizontal: desktop ? 20 : 14,
                                            ),
                                          ),
                                          onPressed: () => context.push(
                                            '/customer/booking',
                                            extra: promo.service,
                                          ),
                                          icon: const Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 18,
                                          ),
                                          label: Text(promo.action),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    if (desktop) ...[
                      Positioned(
                        left: 12,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: _PromoArrow(
                            icon: Icons.chevron_left_rounded,
                            tooltip: 'Previous offer',
                            onPressed: () => _showPromo(
                              (promoIndex - 1 + _promotions.length) %
                                  _promotions.length,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: _PromoArrow(
                            icon: Icons.chevron_right_rounded,
                            tooltip: 'Next offer',
                            onPressed: () => _showPromo(
                              (promoIndex + 1) % _promotions.length,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var index = 0; index < _promotions.length; index++)
                  Semantics(
                    button: true,
                    selected: index == promoIndex,
                    label: 'Show offer ${index + 1}',
                    child: InkWell(
                      onTap: () => _showPromo(index),
                      borderRadius: BorderRadius.circular(10),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: index == promoIndex ? 26 : 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: index == promoIndex
                              ? Theme.of(context).colorScheme.primary
                              : AppColors.border,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );

  Widget _homeHeader(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [Colors.white, Theme.of(context).colorScheme.primaryContainer],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0F432A91),
          blurRadius: 24,
          offset: Offset(0, 8),
        ),
      ],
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
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: .22),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: const Text(
                'AM',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Good morning',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Alex Morgan',
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 21,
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
            Badge(
              isLabelVisible: unreadNotifications > 0,
              label: Text('$unreadNotifications'),
              offset: const Offset(-2, 2),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: const Color(0xFFE8E5F0)),
                ),
                child: IconButton(
                  tooltip: 'Notifications',
                  onPressed: () => _notificationSheet(context),
                  icon: const Icon(Icons.notifications_none_rounded),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Material(
          color: Colors.white.withValues(alpha: .82),
          borderRadius: BorderRadius.circular(15),
          child: InkWell(
            onTap: () => _locationSheet(context),
            borderRadius: BorderRadius.circular(15),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                      customerAddress,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const Icon(Icons.expand_more_rounded, color: AppColors.muted),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _upcomingServiceCard(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xFFEAE7F2)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0D17152A),
          blurRadius: 18,
          offset: Offset(0, 7),
        ),
      ],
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
            const StatusPill('Assigned', color: AppColors.success),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          customerUpcomingServiceName.value,
          style: TextStyle(
            color: AppColors.ink,
            fontSize: 21,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(
              Icons.calendar_today_outlined,
              size: 18,
              color: AppColors.muted,
            ),
            const SizedBox(width: 8),
            Text(
              customerUpcomingSchedule.value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.home_outlined, size: 18, color: AppColors.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                customerServiceAddress.value,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => context.push('/customer/details'),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('View booking details'),
          ),
        ),
      ],
    ),
  );

  void _trackService(BuildContext context) {
    if (customerHasUpcomingBooking.value) {
      context.push('/customer/details');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 24),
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
                'Once a service is scheduled, live status and technician updates will appear here.',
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

  void _activitySheet(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Your activity',
                    style: Theme.of(sheet).textTheme.headlineMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(sheet),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const Text('Bookings, payments and service updates in one place.'),
            const SizedBox(height: 16),
            if (customerHasUpcomingBooking.value)
              Card(
                child: ListTile(
                  onTap: () {
                    Navigator.pop(sheet);
                    context.push('/customer/details');
                  },
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFE5F7EA),
                    child: Icon(
                      Icons.location_searching_rounded,
                      color: AppColors.success,
                    ),
                  ),
                  title: Text(
                    customerUpcomingServiceName.value,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    'Scheduled · ${customerUpcomingSchedule.value}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                ),
              ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                onTap: () {
                  Navigator.pop(sheet);
                  _ratingSheet(context);
                },
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFFFF3D6),
                  child: Icon(
                    Icons.star_outline_rounded,
                    color: AppColors.warning,
                  ),
                ),
                title: const Text(
                  'Premium home cleaning',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text('Completed · 09 Nov 2026'),
                trailing: const Text(
                  'Rate now',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                onTap: () {
                  Navigator.pop(sheet);
                  _invoiceSheet(context);
                },
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE4F5F2),
                  child: Icon(
                    Icons.receipt_long_outlined,
                    color: Color(0xFF0F766E),
                  ),
                ),
                title: const Text(
                  'Invoice FO-1774 paid',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text('₹1,299 · UPI · 09 Nov 2026'),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  void _invoiceSheet(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Bills & receipts',
                    style: Theme.of(sheet).textTheme.headlineMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(sheet),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const Text('Clear payment status for every service.'),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                onTap: () {
                  Navigator.pop(sheet);
                  _receiptDialog(context);
                },
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE5F7EA),
                  child: Icon(Icons.check_rounded, color: AppColors.success),
                ),
                title: const Text(
                  'Premium home cleaning',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text('Invoice FO-1774 · Paid via UPI'),
                trailing: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '₹1,299',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    Text(
                      'Receipt',
                      style: TextStyle(color: AppColors.primary, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            if (customerHasUpcomingBooking.value) ...[
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.softPrimary,
                    child: Icon(
                      Icons.schedule_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                  title: Text(
                    customerUpcomingServiceName.value,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(customerPaymentMethod.value),
                  trailing: const Text(
                    'After service',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Future<void> _receiptDialog(BuildContext context) => showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      icon: const Icon(Icons.receipt_long_outlined, color: AppColors.primary),
      title: const Text('Payment receipt'),
      content: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ReceiptRow('Invoice', 'FO-1774'),
          _ReceiptRow('Service', 'Premium home cleaning'),
          _ReceiptRow('Paid on', '09 Nov 2026'),
          _ReceiptRow('Method', 'UPI'),
          Divider(height: 24),
          _ReceiptRow('Total paid', '₹1,299', strong: true),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Done'),
        ),
        FilledButton.icon(
          onPressed: () {
            Navigator.pop(dialog);
            notice(context, 'Receipt ready to share');
          },
          icon: const Icon(Icons.ios_share_rounded),
          label: const Text('Share'),
        ),
      ],
    ),
  );

  Future<void> _ratingSheet(BuildContext context) async {
    var rating = 0;
    final feedback = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, update) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              24 + MediaQuery.viewInsetsOf(sheet).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Rate your service',
                  style: Theme.of(sheet).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                const Text('How was your Premium home cleaning experience?'),
                const SizedBox(height: 18),
                Semantics(
                  label: '$rating out of 5 stars selected',
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var value = 1; value <= 5; value++)
                        IconButton(
                          tooltip: '$value star${value == 1 ? '' : 's'}',
                          onPressed: () => update(() => rating = value),
                          iconSize: 36,
                          icon: Icon(
                            value <= rating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            color: AppColors.warning,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: feedback,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Feedback (optional)',
                    hintText: 'Tell us what went well',
                  ),
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: 'Submit review',
                  icon: Icons.send_rounded,
                  onPressed: rating == 0
                      ? null
                      : () {
                          Navigator.pop(sheet);
                          notice(
                            context,
                            'Thanks for your $rating-star review',
                          );
                        },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    feedback.dispose();
  }

  Future<void> _urgentHelpSheet(BuildContext context) async {
    const urgentServices = <String, ({IconData icon, String service})>{
      'Water leak': (icon: Icons.water_damage_outlined, service: 'Leak repair'),
      'Electrical issue': (
        icon: Icons.electrical_services_outlined,
        service: 'Electrical safety check',
      ),
      'AC breakdown': (icon: Icons.ac_unit_rounded, service: 'AC deep service'),
    };
    var selectedIssue = urgentServices.keys.first;
    final service = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, update) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.emergency_outlined,
                        color: AppColors.error,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Urgent home repair',
                        style: Theme.of(sheet).textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(sheet),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Choose the issue and we’ll prefill a priority booking for your service address.',
                ),
                const SizedBox(height: 16),
                RadioGroup<String>(
                  groupValue: selectedIssue,
                  onChanged: (value) {
                    if (value != null) update(() => selectedIssue = value);
                  },
                  child: Column(
                    children: [
                      for (final entry in urgentServices.entries)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          clipBehavior: Clip.antiAlias,
                          child: RadioListTile<String>(
                            value: entry.key,
                            secondary: Icon(
                              entry.value.icon,
                              color: AppColors.error,
                            ),
                            title: Text(
                              entry.key,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            subtitle: const Text(
                              'Priority slots shown at checkout',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 19,
                        color: Color(0xFFB45309),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'If there is fire, flooding, exposed live wiring, or immediate danger, contact local emergency services first.',
                          style: TextStyle(fontSize: 12, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: 'Continue to priority booking',
                  icon: Icons.arrow_forward_rounded,
                  onPressed: () => Navigator.pop(
                    sheet,
                    urgentServices[selectedIssue]!.service,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (service != null && context.mounted) {
      context.push('/customer/booking', extra: service);
    }
  }

  void _supportSheet(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How can we help?',
              style: Theme.of(sheet).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            const Text('Support is available every day from 8 AM to 10 PM.'),
            const SizedBox(height: 14),
            Card(
              child: ListTile(
                onTap: () {
                  Navigator.pop(sheet);
                  notice(context, 'Support chat started');
                },
                leading: const CircleAvatar(
                  backgroundColor: AppColors.softPrimary,
                  child: Icon(
                    Icons.chat_bubble_outline_rounded,
                    color: AppColors.primary,
                  ),
                ),
                title: const Text(
                  'Chat with support',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text('Typical reply in under 2 minutes'),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                onTap: () {
                  Navigator.pop(sheet);
                  _reportIssueSheet(context);
                },
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFFFECEC),
                  child: Icon(
                    Icons.report_problem_outlined,
                    color: AppColors.error,
                  ),
                ),
                title: const Text(
                  'Register a complaint',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Report a person, service, payment or recurring problem',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _reportIssueSheet(BuildContext context) async {
    var issueType = 'Service quality';
    var complaintAgainst = 'Technician';
    var incidentPlace = 'Home';
    var desiredResolution = 'Fix the issue again';
    var preventRepeat = true;
    var submitting = false;
    String? error;
    final details = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, update) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              24 + MediaQuery.viewInsetsOf(sheet).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Register a complaint',
                        style: Theme.of(sheet).textTheme.headlineMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: submitting ? null : () => Navigator.pop(sheet),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const Text(
                  'Your complaint will be visible to Admin for investigation, resolution and prevention follow-up.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Complaint type',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      ['Service quality', 'Payment', 'Technician', 'Other']
                          .map(
                            (value) => ChoiceChip(
                              label: Text(value),
                              selected: issueType == value,
                              onSelected: (_) =>
                                  update(() => issueType = value),
                            ),
                          )
                          .toList(),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: complaintAgainst,
                  decoration: const InputDecoration(
                    labelText: 'Complaint against',
                    prefixIcon: Icon(Icons.person_search_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Technician',
                      child: Text('Technician / service person'),
                    ),
                    DropdownMenuItem(
                      value: 'Service company',
                      child: Text('Service company'),
                    ),
                    DropdownMenuItem(
                      value: 'Payment',
                      child: Text('Payment or billing'),
                    ),
                    DropdownMenuItem(
                      value: 'Other',
                      child: Text('Someone or something else'),
                    ),
                  ],
                  onChanged: submitting
                      ? null
                      : (value) => update(
                          () => complaintAgainst = value ?? complaintAgainst,
                        ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Where did it happen?',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ['Home', 'Office', 'Other place']
                      .map(
                        (value) => ChoiceChip(
                          label: Text(value),
                          selected: incidentPlace == value,
                          onSelected: submitting
                              ? null
                              : (_) => update(() => incidentPlace = value),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: details,
                  enabled: !submitting,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 5000,
                  onChanged: (_) => update(() => error = null),
                  decoration: const InputDecoration(
                    labelText: 'What happened?',
                    hintText:
                        'Mention the person, date, behaviour or repeated problem',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: desiredResolution,
                  decoration: const InputDecoration(
                    labelText: 'What solution do you prefer?',
                    prefixIcon: Icon(Icons.handyman_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Fix the issue again',
                      child: Text('Fix the issue again'),
                    ),
                    DropdownMenuItem(
                      value: 'Different technician',
                      child: Text('Send a different technician'),
                    ),
                    DropdownMenuItem(
                      value: 'Refund review',
                      child: Text('Review for refund'),
                    ),
                    DropdownMenuItem(
                      value: 'Call me',
                      child: Text('Call me to discuss'),
                    ),
                  ],
                  onChanged: submitting
                      ? null
                      : (value) => update(
                          () => desiredResolution = value ?? desiredResolution,
                        ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: preventRepeat,
                  onChanged: submitting
                      ? null
                      : (value) => update(() => preventRepeat = value ?? true),
                  title: const Text('Use this report to prevent recurrence'),
                  subtitle: const Text(
                    'Admin may add training, quality checks or service restrictions.',
                  ),
                ),
                if (error != null) ...[
                  Text(error!, style: const TextStyle(color: AppColors.error)),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 16),
                AppButton(
                  label: 'Register complaint',
                  icon: Icons.confirmation_number_outlined,
                  loading: submitting,
                  onPressed: submitting || details.text.trim().length < 10
                      ? null
                      : () async {
                          update(() {
                            submitting = true;
                            error = null;
                          });
                          try {
                            final ticket = await sl<CustomerRepository>().createTicket(
                              subject:
                                  '$issueType complaint against $complaintAgainst',
                              description:
                                  'Place: $incidentPlace\nPreferred resolution: $desiredResolution\nPrevent recurrence: ${preventRepeat ? 'Yes' : 'No'}\n\n${details.text.trim()}',
                              priority:
                                  issueType == 'Service quality' ||
                                      issueType == 'Technician'
                                  ? 'HIGH'
                                  : 'NORMAL',
                            );
                            if (!sheet.mounted) return;
                            Navigator.pop(sheet);
                            if (context.mounted) {
                              notice(
                                context,
                                'Complaint ${ticket.id} registered for Admin review',
                              );
                            }
                          } on ApiException catch (e) {
                            if (sheet.mounted) {
                              update(() {
                                submitting = false;
                                error = e.message;
                              });
                            }
                          } catch (_) {
                            if (sheet.mounted) {
                              update(() {
                                submitting = false;
                                error = 'Could not register the complaint.';
                              });
                            }
                          }
                        },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    details.dispose();
  }

  void _homeCarePlansSheet(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Home care plans',
              style: Theme.of(sheet).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            const Text('Preventive care with transparent annual pricing.'),
            const SizedBox(height: 14),
            _PlanCard(
              name: 'Essential',
              price: '₹2,499 / year',
              benefits: '2 inspections · 10% service discount',
              onTap: () {
                Navigator.pop(sheet);
                notice(context, 'Essential plan selected');
              },
            ),
            const SizedBox(height: 10),
            _PlanCard(
              name: 'Complete Home',
              price: '₹4,999 / year',
              benefits: '4 inspections · priority support · 15% off',
              featured: true,
              onTap: () {
                Navigator.pop(sheet);
                notice(context, 'Complete Home plan selected');
              },
            ),
          ],
        ),
      ),
    ),
  );

  void _notificationSheet(BuildContext context) => showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Notifications',
                    style: Theme.of(sheet).textTheme.headlineMedium,
                  ),
                ),
                if (unreadNotifications > 0)
                  TextButton(
                    onPressed: () {
                      setState(() => unreadNotifications = 0);
                      Navigator.pop(sheet);
                    },
                    child: const Text('Mark all read'),
                  ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(sheet),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final push
                in FirebaseMessagingService.notificationHistory.value)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(
                      sheet,
                    ).colorScheme.primaryContainer,
                    child: Icon(
                      Icons.notifications_active_outlined,
                      color: Theme.of(sheet).colorScheme.primary,
                    ),
                  ),
                  title: Text(
                    push.title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    push.body.isEmpty ? 'Live Firebase notification' : push.body,
                  ),
                  trailing: Icon(
                    Icons.circle,
                    size: 9,
                    color: Theme.of(sheet).colorScheme.primary,
                  ),
                ),
              ),
            if (customerHasUpcomingBooking.value)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(
                      sheet,
                    ).colorScheme.primaryContainer,
                    child: Icon(
                      Icons.event_available,
                      color: Theme.of(sheet).colorScheme.primary,
                    ),
                  ),
                  title: const Text(
                    'Booking scheduled',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    '${customerUpcomingServiceName.value} · ${customerUpcomingSchedule.value}',
                  ),
                  trailing: Icon(
                    Icons.circle,
                    size: 9,
                    color: Theme.of(sheet).colorScheme.primary,
                  ),
                ),
              ),
            const Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(0xFFFFF3D6),
                  child: Icon(
                    Icons.local_offer_outlined,
                    color: AppColors.warning,
                  ),
                ),
                title: Text(
                  '20% off AC care',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text('Limited offer available until Friday'),
                trailing: Icon(Icons.circle, size: 9, color: AppColors.primary),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _locationSheet(BuildContext context) async {
    final repo = sl<CustomerRepository>();
    var addresses = await repo.addresses();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Choose service address',
                      style: Theme.of(c).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(c),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              if (customerSelectedAddressId.value == 'live-gps')
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(
                        c,
                      ).colorScheme.primaryContainer,
                      child: Icon(
                        Icons.my_location_rounded,
                        color: Theme.of(c).colorScheme.primary,
                      ),
                    ),
                    title: const Text(
                      'Live captured address',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(customerAddress),
                    trailing: const Icon(
                      Icons.check_circle,
                      color: AppColors.success,
                    ),
                  ),
                ),
              if (addresses.isEmpty)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(
                        c,
                      ).colorScheme.primaryContainer,
                      child: Icon(
                        Icons.home_outlined,
                        color: Theme.of(c).colorScheme.primary,
                      ),
                    ),
                    title: const Text(
                      'Home',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(customerAddress),
                    trailing: const Icon(
                      Icons.check_circle,
                      color: AppColors.success,
                    ),
                  ),
                )
              else
                for (final item in addresses)
                  Card(
                    child: ListTile(
                      onTap: () {
                        final formatted =
                            '${item.formatted} (PIN ${item.postalCode})';
                        customerSelectedAddressId.value = item.id;
                        customerServiceAddress.value = formatted;
                        setState(() => customerAddress = formatted);
                        Navigator.pop(c);
                      },
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(
                          c,
                        ).colorScheme.primaryContainer,
                        child: Icon(
                          Icons.home_outlined,
                          color: Theme.of(c).colorScheme.primary,
                        ),
                      ),
                      title: Text(
                        '${item.label} · PIN ${item.postalCode}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(item.formatted),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Edit address',
                            onPressed: () async {
                              Navigator.pop(c);
                              final updated = await showAddAddressDialog(
                                context,
                                repo,
                                initial: item,
                              );
                              if (updated != null && mounted) {
                                final formatted =
                                    '${updated.formatted} (PIN ${updated.postalCode})';
                                customerSelectedAddressId.value = updated.id;
                                customerServiceAddress.value = formatted;
                                setState(() => customerAddress = formatted);
                              }
                            },
                            icon: const Icon(Icons.edit_outlined, size: 20),
                          ),
                          if (customerSelectedAddressId.value == item.id ||
                              (customerSelectedAddressId.value == null &&
                                  addresses.first.id == item.id))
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
                label: locating
                    ? 'Getting current location…'
                    : 'Use my location',
                icon: Icons.my_location_rounded,
                onPressed: locating
                    ? null
                    : () {
                        Navigator.pop(c);
                        _useCurrentLocation(context);
                      },
              ),
              ListTile(
                leading: const Icon(Icons.map_outlined),
                title: const Text('Pick on Google Map'),
                subtitle: const Text('Move pin to select live address'),
                onTap: () async {
                  Navigator.pop(c);
                  final picked = await showMapLocationPicker(context);
                  if (picked != null && mounted) {
                    customerSelectedAddressId.value = 'live-gps';
                    customerServiceAddress.value = picked;
                    setState(() => customerAddress = picked);
                    if (context.mounted) {
                      notice(context, 'Location updated');
                    }
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.add_location_alt_outlined),
                title: const Text('Add new address'),
                onTap: () async {
                  Navigator.pop(c);
                  final created = await showAddAddressDialog(context, repo);
                  if (created != null && mounted) {
                    final formatted =
                        '${created.formatted} (PIN ${created.postalCode})';
                    customerSelectedAddressId.value = created.id;
                    customerServiceAddress.value = formatted;
                    setState(() => customerAddress = formatted);
                    if (context.mounted) {
                      notice(context, 'Address ${created.label} saved');
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _useCurrentLocation(BuildContext context) async {
    setState(() => locating = true);
    notice(context, 'Getting your current location…');
    try {
      final position = await sl<IntegrationRepository>().currentLocation();
      final resolved = await reverseGeocodeCoordinates(
        position.latitude,
        position.longitude,
      );
      if (!context.mounted) return;
      setState(() {
        customerSelectedAddressId.value = 'live-gps';
        customerAddress = resolved;
        customerServiceAddress.value = resolved;
      });
      if (context.mounted) notice(context, 'Current location selected');
    } on ApiException catch (error) {
      if (context.mounted) notice(context, error.message);
    } catch (_) {
      if (context.mounted) {
        notice(context, 'Could not get your current location');
      }
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  void _searchSheet(BuildContext context) => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Search services',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(c),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'Popular searches',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            Wrap(
              spacing: 8,
              children: ['AC repair', 'Plumbing', 'Home cleaning']
                  .map(
                    (x) => ActionChip(
                      label: Text(x),
                      onPressed: () {
                        Navigator.pop(c);
                        context.push('/customer/booking');
                      },
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    ),
  );

  void _clearFilters() => setState(() {
    filterCategory = 'All services';
    filterBudget = 'Any budget';
    filterTiming = 'Any time';
    filterRating = 0;
  });

  void _filterSheet(BuildContext context) {
    var draftCategory = filterCategory;
    var draftBudget = filterBudget;
    var draftTiming = filterTiming;
    var draftRating = filterRating;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, updateSheet) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Filter services',
                        style: Theme.of(sheet).textTheme.headlineMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () => updateSheet(() {
                        draftCategory = 'All services';
                        draftBudget = 'Any budget';
                        draftTiming = 'Any time';
                        draftRating = 0;
                      }),
                      child: const Text('Reset'),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(sheet),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Category',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      [
                            'All services',
                            'AC & HVAC',
                            'Plumbing',
                            'Electrical',
                            'Cleaning',
                            'Appliance Repair',
                          ]
                          .map(
                            (value) => ChoiceChip(
                              label: Text(value),
                              selected: draftCategory == value,
                              onSelected: (_) =>
                                  updateSheet(() => draftCategory = value),
                            ),
                          )
                          .toList(),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Budget',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      [
                            'Any budget',
                            'Under ₹500',
                            '₹500–₹1000',
                            '₹1000+',
                            'Fixed price',
                            'Price range',
                          ]
                          .map(
                            (value) => ChoiceChip(
                              label: Text(value),
                              selected: draftBudget == value,
                              onSelected: (_) =>
                                  updateSheet(() => draftBudget = value),
                            ),
                          )
                          .toList(),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Availability',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ['Any time', 'Today', 'Tomorrow', 'This week']
                      .map(
                        (value) => ChoiceChip(
                          label: Text(value),
                          selected: draftTiming == value,
                          onSelected: (_) =>
                              updateSheet(() => draftTiming = value),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Minimum rating',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [0.0, 4.5, 4.8]
                      .map(
                        (value) => ChoiceChip(
                          label: Text(value == 0 ? 'Any rating' : '$value+ ★'),
                          selected: draftRating == value,
                          onSelected: (_) =>
                              updateSheet(() => draftRating = value),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 24),
                AppButton(
                  label: 'Show matching services',
                  icon: Icons.filter_alt_outlined,
                  onPressed: () {
                    setState(() {
                      filterCategory = draftCategory;
                      filterBudget = draftBudget;
                      filterTiming = draftTiming;
                      filterRating = draftRating;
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

  Widget _page(String title, List<Widget> items) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 16),
              Expanded(child: ListView(children: items)),
            ],
          ),
        ),
      ),
    ),
  );
  Widget _services(BuildContext c) => _page('Services for your home', [
    Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(c).colorScheme.primary,
            Color.lerp(Theme.of(c).colorScheme.primary, Colors.white, .22) ??
                Theme.of(c).colorScheme.primary,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.home_repair_service_rounded, color: Colors.white),
          SizedBox(height: 8),
          Text(
            'What can we help with?',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          SizedBox(height: 5),
          Text(
            'Choose a facility, compare available services and book the one you need.',
            style: TextStyle(color: Colors.white70),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    ...serviceCategories.map(
      (category) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => c.push('/customer/categories/${category.slug}'),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    category.image,
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        category.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.muted),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${category.services.length} services · View & book',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    ),
  ]);
  Widget _bookings(BuildContext c) {
    if (!ApiConfig.useMocks) return const RealBookingHistoryPanel();
    final showUpcoming =
        customerHasUpcomingBooking.value &&
        (bookingFilter == 'All' || bookingFilter == 'Upcoming');
    final visibleHistory = bookingHistory
        .where(
          (booking) =>
              bookingFilter == 'All' || booking.status == bookingFilter,
        )
        .toList();
    final hasResults = showUpcoming || visibleHistory.isNotEmpty;

    return _page('My bookings', [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: ['All', 'Upcoming', 'Completed', 'Cancelled']
              .map(
                (filter) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter),
                    selected: bookingFilter == filter,
                    onSelected: (_) => setState(() => bookingFilter = filter),
                  ),
                ),
              )
              .toList(),
        ),
      ),
      const SizedBox(height: 14),
      if (showUpcoming) ...[
        _bookingCard(c),
        if (visibleHistory.isNotEmpty) const SizedBox(height: 14),
      ],
      for (var index = 0; index < visibleHistory.length; index++) ...[
        _historyBookingCard(c, visibleHistory[index]),
        if (index < visibleHistory.length - 1) const SizedBox(height: 10),
      ],
      if (!hasResults) _emptyBookings(),
      const SizedBox(height: 14),
      AppButton(
        label: hasResults ? 'Book another service' : 'Browse services',
        icon: Icons.add_rounded,
        onPressed: () => c.push('/customer/booking'),
      ),
    ]);
  }

  Widget _emptyBookings() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        const CircleAvatar(
          radius: 28,
          backgroundColor: AppColors.softPrimary,
          child: Icon(Icons.event_available_outlined, color: AppColors.primary),
        ),
        const SizedBox(height: 10),
        Text(
          'No $bookingFilter bookings',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 4),
        const Text(
          'Bookings in this category will appear here.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
      ],
    ),
  );

  Widget _historyBookingCard(
    BuildContext context,
    ({String service, String date, int price, String status}) booking,
  ) {
    final completed = booking.status == 'Completed';
    final statusColor = completed ? AppColors.success : AppColors.muted;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    booking.service,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                StatusPill(booking.status, color: statusColor),
              ],
            ),
            const SizedBox(height: 10),
            _bookingInfo(Icons.calendar_today_outlined, booking.date),
            const SizedBox(height: 7),
            _bookingInfo(
              Icons.payments_outlined,
              '₹${booking.price} ${completed ? '· Paid' : '· Refunded'}',
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () =>
                      context.push('/customer/booking', extra: booking.service),
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('Book again'),
                ),
                if (completed)
                  OutlinedButton.icon(
                    onPressed: () => _ratingSheet(context),
                    icon: const Icon(Icons.star_outline_rounded),
                    label: const Text('Rate'),
                  ),
                if (completed)
                  OutlinedButton.icon(
                    onPressed: () => _invoiceSheet(context),
                    icon: const Icon(Icons.receipt_long_outlined),
                    label: const Text('Receipt'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bookingCard(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(16),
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
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
              ),
              const StatusPill('Scheduled', color: AppColors.success),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            customerUpcomingServiceName.value,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          _bookingInfo(Icons.calendar_today_outlined, bookingSchedule),
          const SizedBox(height: 8),
          _bookingInfo(
            Icons.location_on_outlined,
            customerServiceAddress.value,
          ),
          const SizedBox(height: 8),
          _bookingInfo(Icons.payments_outlined, customerPaymentMethod.value),
          const Divider(height: 28),
          ValueListenableBuilder<String?>(
            valueListenable: customerAssignedTechnicianName,
            builder: (context, techName, _) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: techName != null
                    ? AppColors.success.withValues(alpha: .14)
                    : null,
                child: Icon(
                  techName != null
                      ? Icons.verified_user_outlined
                      : Icons.engineering_outlined,
                  color: techName != null ? AppColors.success : null,
                ),
              ),
              title: Text(
                techName != null
                    ? 'Technician assigned: $techName'
                    : 'Technician assignment pending',
              ),
              subtitle: Text(
                techName != null
                    ? 'Your verified professional is scheduled for this visit.'
                    : 'We’ll notify you when your technician is assigned.',
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => context.push('/customer/details'),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Details'),
              ),
              OutlinedButton.icon(
                onPressed: () => _rescheduleBooking(context),
                icon: const Icon(Icons.edit_calendar_outlined),
                label: const Text('Reschedule'),
              ),
              OutlinedButton.icon(
                onPressed: () => _cancelBooking(context),
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Cancel'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    context.push('/customer/help-support', extra: 'FO-1842'),
                icon: const Icon(Icons.support_agent_rounded),
                label: const Text('Help & Support'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _bookingInfo(IconData icon, String value) => Row(
    children: [
      Icon(icon, size: 18, color: AppColors.muted),
      const SizedBox(width: 8),
      Expanded(
        child: Text(value, style: const TextStyle(color: AppColors.muted)),
      ),
    ],
  );

  Future<void> _rescheduleBooking(BuildContext context) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose a new time',
                style: Theme.of(sheet).textTheme.headlineSmall,
              ),
              const SizedBox(height: 10),
              ...[
                'Tomorrow · 02:00 PM',
                'Sat, 22 Nov · 10:00 AM',
                'Sun, 23 Nov · 11:00 AM',
              ].map(
                (slot) => ListTile(
                  leading: const Icon(Icons.schedule_outlined),
                  title: Text(slot),
                  onTap: () => Navigator.pop(sheet, slot),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted && context.mounted) {
      setState(() {
        bookingSchedule = selected;
        customerUpcomingSchedule.value = selected;
      });
      notice(context, 'Booking rescheduled to $selected');
    }
  }

  Future<void> _cancelBooking(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Cancel booking?'),
        content: const Text('This will cancel your scheduled service.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep booking'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Cancel booking'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted && context.mounted) {
      customerHasUpcomingBooking.value = false;
      setState(() => bookingFilter = 'Cancelled');
      notice(context, 'Booking cancelled');
    }
  }

  Widget _assistant(BuildContext c) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Theme.of(c).colorScheme.primary,
                          Color.lerp(
                                Theme.of(c).colorScheme.primary,
                                Colors.white,
                                .22,
                              ) ??
                              Theme.of(c).colorScheme.primary,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.auto_awesome, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'FieldOps AI',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: AppColors.success,
                            ),
                            SizedBox(width: 6),
                            Text('Service assistant'),
                            Text(' · Online'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Start a new chat',
                    onPressed: assistantLoading ? null : _resetAssistantChat,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  controller: assistantScrollController,
                  padding: const EdgeInsets.only(bottom: 12),
                  children: [
                    if (assistantMessages.length <= 1) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Theme.of(context).colorScheme.primary,
                              Color.lerp(
                                    Theme.of(context).colorScheme.primary,
                                    Colors.white,
                                    .22,
                                  ) ??
                                  Theme.of(context).colorScheme.primary,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.home_repair_service_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'What needs fixing?',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Share symptoms & location for the safest next step.',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12.5,
                                      height: 1.3,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: () => _locationSheet(c),
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: .18,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.place_outlined,
                                            size: 14,
                                            color: Colors.white,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              customerAddress,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    SizedBox(
                      height: 38,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children:
                            [
                                  'My AC is not cooling',
                                  'There is a water leak',
                                  'Power keeps tripping',
                                  'Need deep cleaning',
                                ]
                                .map(
                                  (prompt) => Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ActionChip(
                                      avatar: Icon(
                                        Icons.bolt_rounded,
                                        size: 16,
                                        color: Theme.of(
                                          c,
                                        ).colorScheme.primary,
                                      ),
                                      label: Text(prompt),
                                      onPressed: assistantLoading
                                          ? null
                                          : () => _askAssistant(c, prompt),
                                    ),
                                  ),
                                )
                                .toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...assistantMessages.map(_assistantBubble),
                    if (assistantLoading) const _AssistantTypingBubble(),
                    if (assistantRecommendedService != null)
                      _assistantRecommendation(c),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
                      child: Text(
                        'AI guidance may be imperfect. For gas smell, sparks, fire, or flooding, move to safety and contact emergency help.',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.border),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x11000000),
                      blurRadius: 16,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: assistantController,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.send,
                        onSubmitted: assistantLoading
                            ? null
                            : (value) => _askAssistant(c, value),
                        decoration: const InputDecoration(
                          hintText: 'Describe the problem…',
                          border: InputBorder.none,
                          filled: false,
                        ),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: 'Send message',
                      onPressed: assistantLoading
                          ? null
                          : () => _askAssistant(c, assistantController.text),
                      icon: assistantLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.arrow_upward_rounded),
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

  Widget _assistantBubble(_AssistantMessage message) => Align(
    alignment: message.fromUser ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 620),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        color: message.fromUser ? AppColors.primary : Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(message.fromUser ? 18 : 5),
          bottomRight: Radius.circular(message.fromUser ? 5 : 18),
        ),
        border: message.fromUser ? null : Border.all(color: AppColors.border),
      ),
      child: Text(
        message.text,
        style: TextStyle(
          color: message.fromUser ? Colors.white : AppColors.ink,
          height: 1.4,
        ),
      ),
    ),
  );

  Widget _assistantRecommendation(BuildContext c) => Container(
    margin: const EdgeInsets.only(top: 4, bottom: 10),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.softPrimary,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFD8C9FF)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.verified_rounded, color: AppColors.primary),
            SizedBox(width: 8),
            Text(
              'Recommended service',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          assistantRecommendedService!,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 12),
        AppButton(
          label: 'Book this service',
          icon: Icons.calendar_month_outlined,
          onPressed: () => _bookAssistantRecommendation(c),
        ),
      ],
    ),
  );

  void _bookAssistantRecommendation(BuildContext c) {
    if (ApiConfig.useMocks) {
      c.push('/customer/booking', extra: assistantRecommendedService);
      return;
    }
    final services = _dashboardBloc?.state.services ?? const [];
    final target = (assistantRecommendedService ?? '').toLowerCase();
    final matched = services
        .where(
          (item) =>
              item.name.toLowerCase().contains(target) ||
              item.category.toLowerCase().contains(target) ||
              target
                  .split(' ')
                  .any(
                    (word) =>
                        word.length > 2 &&
                        item.name.toLowerCase().contains(word),
                  ),
        )
        .firstOrNull;
    if (matched != null) {
      c.push('/customer/booking?serviceId=${matched.id}', extra: matched);
    } else {
      c.push('/customer/booking');
    }
  }

  Future<void> _askAssistant(BuildContext context, String issue) async {
    final cleanIssue = issue.trim();
    if (cleanIssue.length < 3) {
      notice(context, 'Please describe the issue first');
      return;
    }
    final conversation = assistantMessages
        .map(
          (message) => {
            'role': message.fromUser ? 'user' : 'assistant',
            'content': message.text,
          },
        )
        .toList();
    assistantController.clear();
    setState(() {
      assistantMessages.add(
        _AssistantMessage(text: cleanIssue, fromUser: true),
      );
      assistantLoading = true;
      assistantRecommendedService = null;
    });
    _scrollAssistantToEnd();

    final lower = cleanIssue.toLowerCase();
    var service = 'Home Maintenance Inspection';
    var guidance = 'A professional can inspect the issue and confirm the fix.';
    if (lower.contains('ac') ||
        lower.contains('cool') ||
        lower.contains('hvac')) {
      service = 'AC Inspection';
      guidance = 'Best for cooling, airflow, noise, or leakage problems.';
    } else if (lower.contains('leak') ||
        lower.contains('water') ||
        lower.contains('tap')) {
      service = 'Pipe Leakage Repair';
      guidance = 'A plumber can locate the source and prevent water damage.';
    } else if (lower.contains('electric') ||
        lower.contains('switch') ||
        lower.contains('power')) {
      service = 'Electrical Safety Inspection';
      guidance =
          'Avoid touching exposed wiring and book a verified electrician.';
    } else if (lower.contains('clean')) {
      service = 'Deep Home Cleaning';
      guidance =
          'Choose the home size and preferred cleaning add-ons while booking.';
    }

    try {
      if (!ApiConfig.useMocks) {
        final result = await sl<IntegrationRepository>().ai(
          'service_recommendation',
          cleanIssue,
          conversation: conversation,
        );
        final remoteText =
            result['reply'] ?? result['draft'] ?? result['recommendation'];
        if (remoteText != null && '$remoteText'.trim().isNotEmpty) {
          guidance = '$remoteText';
        }
        final remoteService = '${result['recommendedService'] ?? ''}'.trim();
        if (remoteService.isNotEmpty) service = remoteService;
      }
    } catch (_) {
      // Keep the deterministic recommendation available when AI is offline.
    } finally {
      if (mounted) {
        setState(() {
          assistantRecommendedService = service;
          assistantMessages.add(
            _AssistantMessage(
              text: guidance,
              fromUser: false,
              recommendedService: service,
            ),
          );
          assistantLoading = false;
        });
        _scrollAssistantToEnd();
      }
    }
  }

  void _resetAssistantChat() {
    assistantController.clear();
    setState(() {
      assistantRecommendedService = null;
      assistantMessages
        ..clear()
        ..add(
          const _AssistantMessage(
            text:
                'New chat started. Describe the problem, where it is, and when it began.',
            fromUser: false,
          ),
        );
    });
    _scrollAssistantToEnd();
  }

  void _scrollAssistantToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !assistantScrollController.hasClients) return;
      assistantScrollController.animateTo(
        assistantScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    });
  }

  // Retained as the support flow that is opened from Profile settings.
  // ignore: unused_element
  Widget _support(BuildContext c) => _page('Help & support', [
    const Text('We are here whenever you need us.'),
    const SizedBox(height: 20),
    AppButton(
      label: 'Start a support chat',
      icon: Icons.chat_bubble_outline,
      onPressed: () => notice(c, 'Support chat opened'),
    ),
    const SizedBox(height: 20),
    const Text('Recent tickets', style: TextStyle(fontWeight: FontWeight.w800)),
    _statusCard('Invoice correction', 'T-1024', 'Open', AppColors.warning),
    _statusCard('Technician feedback', 'T-981', 'Resolved', AppColors.success),
  ]);
  Widget _profile(BuildContext c) => _page('Account', [
    Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(c).colorScheme.primary,
            Color.lerp(Theme.of(c).colorScheme.primary, Colors.white, .22) ??
                Theme.of(c).colorScheme.primary,
          ],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Row(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: Colors.white24,
            child: Text(
              'AM',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Alex Morgan',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'alex@fieldops.io',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          Icon(Icons.verified_rounded, color: Colors.white),
        ],
      ),
    ),
    const SizedBox(height: 12),
    Row(
      children: [
        Expanded(
          child: _profileStatus(
            Icons.check_circle_outline_rounded,
            '12 services',
            'Completed',
            AppColors.success,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _profileStatus(
            Icons.savings_outlined,
            '₹1,240 saved',
            'With offers',
            AppColors.primary,
          ),
        ),
      ],
    ),
    const SizedBox(height: 16),
    const Text(
      'Personal settings',
      style: TextStyle(fontWeight: FontWeight.w900),
    ),
    const SizedBox(height: 8),
    _accountTile(
      Icons.location_on_outlined,
      'Service address',
      customerAddress,
      () => _locationSheet(c),
    ),
    _accountTile(
      Icons.credit_card_outlined,
      'Payment method',
      customerPaymentMethod.value,
      () => _paymentMethodsSheet(c),
    ),
    _accountTile(
      Icons.tune_rounded,
      'Service preferences',
      'Language, time and technician preferences',
      () => _preferencesSheet(c),
    ),
    const SizedBox(height: 10),
    const Text(
      'Support & privacy',
      style: TextStyle(fontWeight: FontWeight.w900),
    ),
    const SizedBox(height: 8),
    _accountTile(
      Icons.notifications_none_rounded,
      'Notifications',
      'Booking alerts and offers',
      () => _notificationSheet(c),
    ),
    _accountTile(
      Icons.support_agent_rounded,
      'Help & Support',
      '24-hour SLA · Raise & track complaints',
      () => c.push('/customer/help-support'),
    ),
    _accountTile(
      Icons.receipt_long_outlined,
      'Bills & receipts',
      'Payment history and invoices',
      () => _invoiceSheet(c),
    ),
    const SizedBox(height: 12),
    AppButton(
      label: 'Log out',
      icon: Icons.logout_rounded,
      outlined: true,
      onPressed: () => _confirmLogout(c),
    ),
  ]);

  Widget _profileStatus(
    IconData icon,
    String title,
    String status,
    Color color,
  ) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(status, style: TextStyle(fontSize: 11, color: color)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _accountTile(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: const Color(0xFFEDE7FF),
        child: Icon(icon, color: AppColors.primary),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right_rounded),
    ),
  );

  void _preferencesSheet(BuildContext context) {
    var draftTime = preferredVisitTime;
    var draftLanguage = customerLanguage;
    var draftSameTechnician = preferSameTechnician;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, update) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Service preferences',
                  style: Theme.of(sheet).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                const Text('Personalize future recommendations and visits.'),
                const SizedBox(height: 18),
                const Text(
                  'Preferred visit time',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['Morning', 'Afternoon', 'Evening']
                      .map(
                        (value) => ChoiceChip(
                          label: Text(value),
                          selected: draftTime == value,
                          onSelected: (_) => update(() => draftTime = value),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Communication language',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['English', 'Hindi']
                      .map(
                        (value) => ChoiceChip(
                          label: Text(value),
                          selected: draftLanguage == value,
                          onSelected: (_) =>
                              update(() => draftLanguage = value),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Prefer the same technician',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: const Text(
                    'When your previously rated professional is available',
                  ),
                  value: draftSameTechnician,
                  onChanged: (value) =>
                      update(() => draftSameTechnician = value),
                ),
                const SizedBox(height: 10),
                AppButton(
                  label: 'Save preferences',
                  icon: Icons.check_rounded,
                  onPressed: () {
                    setState(() {
                      preferredVisitTime = draftTime;
                      customerLanguage = draftLanguage;
                      preferSameTechnician = draftSameTechnician;
                    });
                    Navigator.pop(sheet);
                    notice(context, 'Service preferences saved');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _paymentMethodsSheet(BuildContext context) {
    var selected = customerPaymentMethod.value;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, update) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Payment methods',
                  style: Theme.of(sheet).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Choose how you want to pay for your next service.',
                  style: TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                ...[
                  (
                    'UPI',
                    Icons.qr_code_2_rounded,
                    'Pay securely with any UPI app',
                  ),
                  (
                    'Credit / debit card',
                    Icons.credit_card_rounded,
                    'Visa, Mastercard and RuPay',
                  ),
                  (
                    'Pay after service',
                    Icons.payments_outlined,
                    'Pay after the work is completed',
                  ),
                ].map(
                  (method) => Card(
                    color: selected == method.$1
                        ? const Color(0xFFF1ECFF)
                        : Colors.white,
                    child: ListTile(
                      onTap: () => update(() => selected = method.$1),
                      leading: Icon(method.$2, color: AppColors.primary),
                      title: Text(
                        method.$1,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(method.$3),
                      trailing: Icon(
                        selected == method.$1
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: selected == method.$1
                            ? AppColors.primary
                            : AppColors.muted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                AppButton(
                  label: 'Save payment preference',
                  icon: Icons.lock_outline_rounded,
                  onPressed: () {
                    customerPaymentMethod.value = selected;
                    setState(() {});
                    Navigator.pop(sheet);
                    notice(context, '$selected selected');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'You will need to sign in again to book or manage services.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      customerHasUpcomingBooking.value = false;
      authSession.signOut();
    }
  }

  Widget _statusCard(String title, String date, String status, Color color) =>
      Card(
        child: ListTile(
          contentPadding: const EdgeInsets.all(15),
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: .12),
            child: Icon(Icons.home_repair_service, color: color),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(date),
          trailing: StatusPill(status, color: color),
        ),
      );
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow(this.label, this.value, {this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: AppColors.muted)),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: AppColors.ink,
              fontWeight: strong ? FontWeight.w900 : FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.name,
    required this.price,
    required this.benefits,
    required this.onTap,
    this.featured = false,
  });

  final String name;
  final String price;
  final String benefits;
  final VoidCallback onTap;
  final bool featured;

  @override
  Widget build(BuildContext context) => Card(
    color: featured ? AppColors.softPrimary : Colors.white,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (featured)
                const StatusPill('Best value', color: AppColors.primary),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            price,
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          Text(benefits),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onTap,
              child: const Text('Choose plan'),
            ),
          ),
        ],
      ),
    ),
  );
}

class BookingPage extends StatefulWidget {
  const BookingPage({super.key, this.initialService, this.initialServiceItem});
  final String? initialService;
  final ServiceItem? initialServiceItem;

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  static const _availableSlots = [
    '08:00 AM',
    '09:00 AM',
    '10:00 AM',
    '11:30 AM',
    '01:00 PM',
    '02:00 PM',
    '04:00 PM',
    '06:00 PM',
  ];

  late int step;
  late String paymentMethod;
  String? selectedService;
  ServiceItem? selectedServiceItem;
  String? selectedSlot;
  String problemLocation = 'Home';
  final problemDescription = TextEditingController();
  late final TextEditingController serviceAddressController;

  @override
  void initState() {
    super.initState();
    selectedServiceItem =
        widget.initialServiceItem ??
        (widget.initialService == null
            ? null
            : DemoCatalogStore.instance.findServiceByNameOrId(
                widget.initialService!,
              ));
    selectedService = selectedServiceItem?.name ?? widget.initialService;
    paymentMethod = customerPaymentMethod.value;
    serviceAddressController = TextEditingController(
      text: customerServiceAddress.value,
    );
    step = selectedService == null ? 0 : 1;
  }

  @override
  void dispose() {
    problemDescription.dispose();
    serviceAddressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ApiConfig.useMocks) {
      return RealBookingPage(
        initialService: widget.initialService,
        initialServiceItem: widget.initialServiceItem,
      );
    }
    return PopScope(
      canPop: step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && step > 0) setState(() => step--);
      },
      child: AppShell(
        title: 'Book a service',
        backLocation: '/customer',
        onBack: () {
          if (step > 0) {
            setState(() => step--);
          } else if (context.canPop()) {
            context.pop();
          } else {
            context.go('/customer');
          }
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'STEP ${step + 1} OF 4',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .8,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${((step + 1) * 25)}%',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (step + 1) / 4,
                  minHeight: 7,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                [
                  'Choose a service',
                  'Pick a time',
                  'Choose payment',
                  'Review booking',
                ][step],
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 4),
              Text(
                [
                  'Select the service that best matches your problem.',
                  'Choose a convenient slot and share useful details.',
                  'Select your preferred secure payment method.',
                  'Check everything once before confirming your visit.',
                ][step],
                style: const TextStyle(color: AppColors.muted, height: 1.35),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: step == 0
                    ? ListView(
                        padding: const EdgeInsets.only(bottom: 20),
                        children: DemoCatalogStore.instance.activeServices
                            .map((entry) => entry.item)
                            .map(_mockServiceCard)
                            .toList(),
                      )
                    : step == 1
                    ? ListView(
                        children: [
                          const Text(
                            'Available times tomorrow',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _availableSlots
                                .map(
                                  (slot) => ChoiceChip(
                                    avatar: const Icon(
                                      Icons.schedule_outlined,
                                      size: 17,
                                    ),
                                    label: Text(slot),
                                    selected:
                                        selectedSlot == 'Tomorrow · $slot',
                                    onSelected: (_) => setState(
                                      () => selectedSlot = 'Tomorrow · $slot',
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'Where is the problem?',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: ['Home', 'Office', 'Other place']
                                .map(
                                  (location) => ChoiceChip(
                                    label: Text(location),
                                    selected: problemLocation == location,
                                    checkmarkColor: Colors.white,
                                    labelStyle: TextStyle(
                                      color: problemLocation == location
                                          ? Colors.white
                                          : AppColors.ink,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    onSelected: (_) => setState(
                                      () => problemLocation = location,
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: serviceAddressController,
                            minLines: 1,
                            maxLines: 2,
                            onChanged: (value) {
                              final trimmed = value.trim();
                              if (trimmed.isNotEmpty) {
                                customerServiceAddress.value = trimmed;
                              }
                              setState(() {});
                            },
                            decoration: InputDecoration(
                              labelText: 'Service address *',
                              hintText:
                                  'House / flat no., street, landmark, PIN',
                              prefixIcon: const Icon(Icons.place_outlined),
                              suffixIcon: IconButton(
                                tooltip: 'Pick on Google Map',
                                icon: const Icon(Icons.map_outlined),
                                onPressed: () async {
                                  final picked = await showMapLocationPicker(
                                    context,
                                  );
                                  if (picked != null && mounted) {
                                    setState(() {
                                      serviceAddressController.text = picked;
                                      customerServiceAddress.value = picked;
                                    });
                                  }
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: problemDescription,
                            minLines: 3,
                            maxLines: 5,
                            maxLength: 1000,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Describe the problem *',
                              hintText:
                                  'Example: Water is leaking below the kitchen sink since morning',
                              helperText:
                                  'This helps the technician bring the right tools.',
                              alignLabelWithHint: true,
                            ),
                          ),
                        ],
                      )
                    : step == 2
                    ? ListView(
                        children: [
                          _paymentChoice(
                            'UPI',
                            'Pay securely with any UPI app',
                            Icons.qr_code_2_rounded,
                          ),
                          _paymentChoice(
                            'Credit / debit card',
                            'Visa, Mastercard and RuPay',
                            Icons.credit_card_rounded,
                          ),
                          _paymentChoice(
                            'Pay after service',
                            'Pay when the service is completed',
                            Icons.handshake_outlined,
                          ),
                          const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: Text(
                              'Online payment is collected only after a secure invoice is created.',
                              style: TextStyle(
                                color: AppColors.muted,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    selectedService ?? 'Home service',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  if (selectedServiceItem != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      selectedServiceItem!.isRangePricing
                                          ? 'Price range: ${selectedServiceItem!.priceLabel} (starting ${formatInr(selectedServiceItem!.basePriceAmount)})'
                                          : 'Service price: ${selectedServiceItem!.priceLabel}',
                                      style: const TextStyle(
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                  Text(selectedSlot ?? 'Time not selected'),
                                  const SizedBox(height: 8),
                                  Text(
                                    '$problemLocation · ${customerServiceAddress.value}',
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    problemDescription.text.trim(),
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                    ),
                                  ),
                                  const Divider(height: 28),
                                  Text('Payment: $paymentMethod'),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
              if (step > 0) ...[
                const SizedBox(height: 10),
                AppButton(
                  label: step == 3 ? 'Confirm booking' : 'Continue',
                  onPressed: !_canContinue
                      ? null
                      : () {
                          if (step < 3) {
                            setState(() => step++);
                          } else {
                            customerPaymentMethod.value = paymentMethod;
                            customerUpcomingServiceName.value =
                                selectedService ?? 'Home service';
                            customerUpcomingSchedule.value =
                                selectedSlot ?? 'Tomorrow · 10:00 AM';
                            customerHasUpcomingBooking.value = true;
                            customerAssignedTechnicianName.value = null;
                            if (sl.isRegistered<AdminRepository>()) {
                              final adminRepo = sl<AdminRepository>();
                              if (adminRepo is MockAdminRepository) {
                                adminRepo.createDemoJob(
                                  'Alex Morgan',
                                  selectedService ?? 'Home service',
                                  (selectedServiceItem?.basePriceAmount ?? 799)
                                      .round(),
                                  locality:
                                      serviceAddressController.text
                                          .trim()
                                          .isEmpty
                                      ? customerServiceAddress.value
                                      : serviceAddressController.text.trim(),
                                );
                              }
                            }
                            notice(
                              context,
                              paymentMethod == 'Pay after service'
                                  ? 'Booking confirmed'
                                  : 'Booking confirmed. Pay after invoice generation.',
                            );
                            context.go('/customer');
                          }
                        },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  bool get _canContinue => switch (step) {
    0 => selectedService != null,
    1 => selectedSlot != null && problemDescription.text.trim().length >= 10,
    _ => true,
  };

  Widget _mockServiceCard(ServiceItem item) {
    final icon = _serviceIcon(item.name);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() {
          selectedServiceItem = item;
          selectedService = item.name;
          step = 1;
        }),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.softPrimary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: AppColors.primary),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      children: [
                        _bookingMetaChip(
                          item.priceLabel,
                          Icons.currency_rupee_rounded,
                        ),
                        _bookingMetaChip(
                          '${item.minutes} min',
                          Icons.schedule_rounded,
                        ),
                        _bookingMetaChip(
                          item.isRangePricing ? 'Price range' : 'Fixed price',
                          Icons.sell_outlined,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 17,
                color: AppColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bookingMetaChip(String label, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: const Color(0xFFF7F6FA),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.muted),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  IconData _serviceIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('ac')) return Icons.ac_unit_rounded;
    if (lower.contains('leak') || lower.contains('plumb')) {
      return Icons.plumbing_rounded;
    }
    if (lower.contains('electric')) return Icons.electrical_services_rounded;
    if (lower.contains('clean')) return Icons.cleaning_services_rounded;
    if (lower.contains('washing')) return Icons.local_laundry_service_rounded;
    return Icons.home_repair_service_rounded;
  }

  Widget _paymentChoice(String title, String subtitle, IconData icon) {
    final selected = paymentMethod == title;
    return Card(
      color: selected ? const Color(0xFFF1ECFF) : Colors.white,
      child: ListTile(
        onTap: () => setState(() => paymentMethod = title),
        leading: CircleAvatar(
          backgroundColor: selected
              ? AppColors.primary
              : const Color(0xFFF1ECFF),
          child: Icon(icon, color: selected ? Colors.white : AppColors.primary),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle),
        trailing: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_off,
          color: selected ? AppColors.primary : AppColors.muted,
        ),
      ),
    );
  }
}

class BookingDetailsPage extends StatelessWidget {
  const BookingDetailsPage({super.key, this.booking});
  final CustomerBooking? booking;

  @override
  Widget build(BuildContext context) {
    if (!ApiConfig.useMocks || booking != null) {
      return RealBookingDetailsView(booking: booking);
    }
    return AppShell(
      title: 'Booking details',
      backLocation: '/customer',
      child: ListView(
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
                const StatusPill('Scheduled', color: Colors.white),
                const SizedBox(height: 14),
                Text(
                  customerUpcomingServiceName.value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 14),
                _DetailLine(
                  Icons.calendar_today_outlined,
                  customerUpcomingSchedule.value,
                ),
                const SizedBox(height: 8),
                _DetailLine(
                  Icons.location_on_outlined,
                  customerServiceAddress.value,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionTitle('Service progress'),
          const SizedBox(height: 10),
          const Card(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: Column(
                children: [
                  _TrackingStep(
                    title: 'Booking confirmed',
                    subtitle: 'Your appointment is reserved',
                    completed: true,
                  ),
                  _TrackingStep(
                    title: 'Assigning a professional',
                    subtitle: 'We’ll share technician details shortly',
                    current: true,
                  ),
                  _TrackingStep(
                    title: 'Technician on the way',
                    subtitle: 'Live arrival tracking will unlock here',
                  ),
                  _TrackingStep(
                    title: 'Service completed',
                    subtitle: 'Review work and receive your invoice',
                    last: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('Payment & safety'),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.softPrimary,
                    child: Icon(
                      Icons.payments_outlined,
                      color: AppColors.primary,
                    ),
                  ),
                  title: const Text(
                    'Payment preference',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(customerPaymentMethod.value),
                ),
                const Divider(indent: 72),
                const ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Color(0xFFE5F7EA),
                    child: Icon(
                      Icons.verified_user_outlined,
                      color: AppColors.success,
                    ),
                  ),
                  title: Text(
                    'FieldOps protected',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    'Verified professionals and service support included',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          AppButton(
            label: 'Manage booking',
            icon: Icons.edit_calendar_outlined,
            onPressed: () => _manageBooking(context),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: 'Get help',
            icon: Icons.support_agent_outlined,
            outlined: true,
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (sheet) => SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Booking support',
                        style: Theme.of(sheet).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Reference FO-1908 · Support is available until the visit is complete.',
                      ),
                      const SizedBox(height: 14),
                      AppButton(
                        label: 'Start support chat',
                        icon: Icons.chat_bubble_outline_rounded,
                        onPressed: () {
                          Navigator.pop(sheet);
                          notice(context, 'Booking support chat started');
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _manageBooking(BuildContext context) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Manage booking',
                style: Theme.of(sheet).textTheme.headlineMedium,
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.edit_calendar_outlined),
                title: const Text('Reschedule visit'),
                subtitle: const Text('Move to tomorrow at 2:00 PM'),
                onTap: () => Navigator.pop(sheet, 'reschedule'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.cancel_outlined,
                  color: AppColors.error,
                ),
                title: const Text('Cancel booking'),
                subtitle: const Text('Cancellation terms may apply'),
                onTap: () => Navigator.pop(sheet, 'cancel'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'reschedule') {
      customerUpcomingSchedule.value = 'Tomorrow · 02:00 PM';
      notice(context, 'Booking rescheduled to tomorrow at 2:00 PM');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Cancel booking?'),
        content: const Text('This appointment will no longer be available.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep booking'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Cancel booking'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      customerHasUpcomingBooking.value = false;
      context.pop();
    }
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: Colors.white70, size: 18),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

class _TrackingStep extends StatelessWidget {
  const _TrackingStep({
    required this.title,
    required this.subtitle,
    this.completed = false,
    this.current = false,
    this.last = false,
  });

  final String title;
  final String subtitle;
  final bool completed;
  final bool current;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final color = completed || current ? AppColors.primary : AppColors.border;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: completed
                        ? AppColors.primary
                        : current
                        ? AppColors.softPrimary
                        : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 2),
                  ),
                  child: completed
                      ? const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 14,
                        )
                      : current
                      ? const Center(
                          child: Icon(
                            Icons.circle,
                            color: AppColors.primary,
                            size: 8,
                          ),
                        )
                      : null,
                ),
                if (!last) Expanded(child: Container(width: 2, color: color)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 10 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: current ? AppColors.primary : AppColors.ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void notice(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
