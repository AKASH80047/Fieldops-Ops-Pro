import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../app/dependency_injection.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/presentation/auth_session.dart';
import '../data/customer_repository.dart';
import '../domain/customer_models.dart';
import '../domain/demo_catalog_store.dart';
import 'customer_blocs.dart';

class ServiceCategory {
  const ServiceCategory(
    this.slug,
    this.name,
    this.description,
    this.image,
    this.services,
  );
  final String slug, name, description, image;
  final List<String> services;
}

const serviceCategories = <ServiceCategory>[
  ServiceCategory(
    'ac-hvac',
    'AC & HVAC',
    'Cooling, heating and air-quality care',
    'assets/images/categories/ac_hvac.png',
    [
      'AC Installation',
      'AC Uninstallation',
      'AC Repair',
      'AC General Service',
      'AC Deep Cleaning',
      'AC Gas Refill',
      'AC Water Leakage Repair',
      'AC PCB Repair',
      'AC Compressor Repair',
      'Duct Cleaning',
      'Heating System Repair',
      'Annual AC Maintenance',
    ],
  ),
  ServiceCategory(
    'electrical',
    'Electrical',
    'Safe installations and electrical repairs',
    'assets/images/categories/electrical.png',
    [
      'Fan Installation',
      'Fan Repair',
      'Light & LED Installation',
      'Switch & Socket Repair',
      'Wiring & Rewiring',
      'MCB & Fuse Repair',
      'Short Circuit Repair',
      'Inverter Installation',
      'Doorbell Installation',
      'Smart Switch Installation',
      'Electrical Safety Inspection',
    ],
  ),
  ServiceCategory(
    'plumbing',
    'Plumbing',
    'Leaks, fittings and water-system services',
    'assets/images/categories/plumbing.png',
    [
      'Tap Repair',
      'Pipe Leakage Repair',
      'Bathroom Fittings',
      'Toilet Installation',
      'Flush Repair',
      'Drain Cleaning',
      'Kitchen Sink Repair',
      'Water Tank Cleaning',
      'Water Pump Repair',
      'RO Installation & Repair',
      'Shower Installation',
      'Water Leakage Detection',
    ],
  ),
  ServiceCategory(
    'cooking-chef',
    'Cooking & Chef',
    'Flexible cooks and chefs for your home',
    'assets/images/categories/cooking_chef.png',
    [
      'Daily Home Cook',
      'Part-Time Cook',
      'Full-Time Cook',
      'Personal Chef',
      'North Indian Cooking',
      'South Indian Cooking',
      'Chinese Cooking',
      'Continental Cooking',
      'Vegetarian Cooking',
      'Non-Vegetarian Cooking',
      'Party & Event Chef',
      'Meal Preparation',
      'Kitchen Assistant',
    ],
  ),
  ServiceCategory(
    'cleaning',
    'Cleaning',
    'Professional cleaning for every room',
    'assets/images/categories/cleaning.png',
    [
      'Full Home Cleaning',
      'Deep Home Cleaning',
      'Bathroom Cleaning',
      'Kitchen Deep Cleaning',
      'Sofa Cleaning',
      'Carpet Cleaning',
      'Mattress Cleaning',
      'Floor Cleaning',
      'Window Cleaning',
      'Balcony Cleaning',
      'Move-In Cleaning',
      'Move-Out Cleaning',
      'Office Cleaning',
    ],
  ),
  ServiceCategory(
    'appliance-repair',
    'Appliance Repair',
    'Diagnosis and repair for home appliances',
    'assets/images/categories/appliance_repair.png',
    [
      'Washing Machine Repair',
      'Refrigerator Repair',
      'Microwave Repair',
      'Television Repair',
      'Dishwasher Repair',
      'Geyser Repair',
      'Water Purifier Repair',
      'Chimney Repair',
      'Induction Cooktop Repair',
      'Mixer Grinder Repair',
      'Air Cooler Repair',
      'Vacuum Cleaner Repair',
    ],
  ),
  ServiceCategory(
    'carpenter',
    'Carpenter',
    'Furniture, fittings and custom woodwork',
    'assets/images/categories/carpenter.png',
    [
      'Furniture Repair',
      'Door Repair',
      'Lock Installation',
      'Bed Assembly',
      'Wardrobe Installation',
      'Modular Kitchen Work',
      'Shelf Installation',
      'Curtain Rod Installation',
      'Furniture Polishing',
      'Drawer Repair',
      'Custom Furniture Work',
    ],
  ),
  ServiceCategory(
    'pest-control',
    'Pest Control',
    'Safe treatment with clear precautions',
    'assets/images/categories/pest_control.png',
    [
      'Cockroach Control',
      'Termite Treatment',
      'Mosquito Control',
      'Bed Bug Treatment',
      'Rodent Control',
      'Ant Control',
      'Lizard Control',
      'General Pest Control',
      'Pre-Construction Termite Treatment',
      'Post-Construction Termite Treatment',
    ],
  ),
  ServiceCategory(
    'painting',
    'Painting',
    'Painting, waterproofing and renovation',
    'assets/images/categories/painting.png',
    [
      'Interior Painting',
      'Exterior Painting',
      'Wall Putty',
      'Texture Painting',
      'Waterproofing',
      'Wall Crack Repair',
      'Ceiling Painting',
      'Wallpaper Installation',
      'Tile Installation',
      'Bathroom Renovation',
      'Kitchen Renovation',
      'Complete Home Renovation',
    ],
  ),
  ServiceCategory(
    'home-maintenance',
    'Home Maintenance',
    'Repairs, inspection and preventive care',
    'assets/images/categories/home_maintenance.png',
    [
      'General Home Inspection',
      'Door & Window Repair',
      'Minor Home Repairs',
      'Fixture Installation',
      'Wall Mounting',
      'Curtain Installation',
      'Furniture Assembly',
      'Regular Home Maintenance',
      'Preventive Maintenance',
      'Annual Maintenance Contract',
      'Property Maintenance',
    ],
  ),
  ServiceCategory(
    'smart-home',
    'Smart Home',
    'Connected security and automation setup',
    'assets/images/categories/smart_home.png',
    [
      'CCTV Installation',
      'Video Doorbell',
      'Smart Lock Installation',
      'Smart Switch Installation',
      'Home Automation',
      'Smart Lighting',
      'Wi-Fi Setup',
      'Smart Thermostat',
      'Security Alarm Installation',
      'Smart Device Configuration',
    ],
  ),
  ServiceCategory(
    'laundry',
    'Laundry',
    'Pickup, garment care and delivery',
    'assets/images/categories/laundry.png',
    [
      'Clothes Washing',
      'Wash & Fold',
      'Wash & Iron',
      'Ironing Only',
      'Dry Cleaning',
      'Express Laundry',
      'Blanket Cleaning',
      'Curtain Cleaning',
      'Bedsheet Cleaning',
      'Shoe Cleaning',
      'Premium Garment Care',
      'Laundry Pickup & Delivery',
    ],
  ),
  ServiceCategory(
    'more-services',
    'More Services',
    'Additional services available in your area',
    'assets/images/categories/more_services.png',
    [
      'Gardening & Plant Care',
      'Lawn Maintenance',
      'Packers & Movers',
      'Furniture Shifting',
      'Car Wash at Home',
      'Bike Maintenance',
      'Home Salon',
      'Beauty Services',
      'Pet Grooming',
      'Pet Walking',
      'Elderly Assistance',
      'Solar Panel Installation',
      'Water Purifier Maintenance',
      'Home Security Services',
    ],
  ),
];

class AllCategoriesPage extends StatefulWidget {
  const AllCategoriesPage({super.key});
  @override
  State<AllCategoriesPage> createState() => _AllCategoriesPageState();
}

class _AllCategoriesPageState extends State<AllCategoriesPage> {
  String query = '';
  Future<(List<ServiceCategoryItem>, List<ServiceItem>)>? _catalogFuture;

  @override
  void initState() {
    super.initState();
    if (!ApiConfig.useMocks) {
      _loadCatalog();
    }
  }

  void _loadCatalog() {
    final repo = sl<CustomerRepository>();
    _catalogFuture = Future.wait([repo.categories(), repo.services()]).then(
      (values) => (
        values[0] as List<ServiceCategoryItem>,
        values[1] as List<ServiceItem>,
      ),
    );
  }

  List<ServiceCategory> _mergedDemoCategories() {
    final store = DemoCatalogStore.instance;
    final bySlug = <String, ServiceCategory>{
      for (final item in serviceCategories) item.slug: item,
    };
    final result = <ServiceCategory>[];
    final seen = <String>{};

    for (final existing in serviceCategories) {
      final syncedCat = store.activeCategories
          .where((c) => c.slug == existing.slug || c.name == existing.name)
          .firstOrNull;
      final dynamicServices = store
          .servicesForCategory(existing.slug)
          .map((e) => e.item.name)
          .toList();
      final mergedNames = <String>{
        ...dynamicServices,
        ...existing.services,
      }.toList();
      seen.add(existing.slug);
      result.add(
        ServiceCategory(
          existing.slug,
          syncedCat?.name ?? existing.name,
          syncedCat?.description ?? existing.description,
          existing.image,
          mergedNames,
        ),
      );
    }

    for (final cat in store.activeCategories) {
      if (seen.contains(cat.slug) || bySlug.containsKey(cat.slug)) continue;
      final names = store
          .servicesForCategory(cat.slug)
          .map((e) => e.item.name)
          .toList();
      result.add(
        ServiceCategory(
          cat.slug,
          cat.name,
          cat.description,
          cat.image,
          names,
        ),
      );
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    if (!ApiConfig.useMocks) {
      return _buildRealCategories(context);
    }
    return ValueListenableBuilder<int>(
      valueListenable: DemoCatalogStore.instance.version,
      builder: (context, _, _) {
        final visible = _mergedDemoCategories()
            .where((x) => x.name.toLowerCase().contains(query.toLowerCase()))
            .toList();
        return AppShell(
          title: 'All Services',
          backLocation: '/customer',
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: TextField(
                  onChanged: (v) => setState(() => query = v),
                  decoration: const InputDecoration(
                    hintText: 'Search categories',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              Expanded(
                child: visible.isEmpty
                    ? const Center(child: Text('No matching services found.'))
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              childAspectRatio: .84,
                              mainAxisSpacing: 14,
                              crossAxisSpacing: 14,
                            ),
                        itemCount: visible.length,
                        itemBuilder: (_, i) =>
                            CategoryCard(category: visible[i], large: true),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRealCategories(BuildContext context) => AppShell(
    title: 'All Services',
    backLocation: '/customer',
    child: FutureBuilder<(List<ServiceCategoryItem>, List<ServiceItem>)>(
      future: _catalogFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          final expired = error is ApiException && error.status == 401;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    expired
                        ? 'Your session expired. Please sign in again.'
                        : error is ApiException
                        ? error.message
                        : 'Could not load service categories.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: expired
                        ? authSession.signOut
                        : () => setState(_loadCatalog),
                    child: Text(expired ? 'Sign in again' : 'Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        final (categories, services) = snapshot.data!;
        final visible = categories
            .where((x) => x.name.toLowerCase().contains(query.toLowerCase()))
            .toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: TextField(
                onChanged: (v) => setState(() => query = v),
                decoration: const InputDecoration(
                  hintText: 'Search categories',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? const Center(child: Text('No service categories found.'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final category = visible[index];
                        final count = services
                            .where(
                              (s) =>
                                  s.categoryId == category.id ||
                                  (s.categoryId == null &&
                                      s.category == category.name),
                            )
                            .length;
                        return Card(
                          child: ListTile(
                            onTap: () => context.push(
                              '/customer/categories/${category.id}',
                              extra: category,
                            ),
                            leading: CircleAvatar(
                              backgroundColor: AppColors.softPrimary,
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
                              category.description?.isNotEmpty == true
                                  ? '${category.description!} · $count ${count == 1 ? 'service' : 'services'}'
                                  : '$count ${count == 1 ? 'service' : 'services'}',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    ),
  );
}

IconData categoryIconForName(String name) {
  final lower = name.toLowerCase();
  if (lower.contains('ac') || lower.contains('hvac')) {
    return Icons.ac_unit_outlined;
  }
  if (lower.contains('plumb')) return Icons.plumbing_outlined;
  if (lower.contains('electric')) return Icons.electrical_services_outlined;
  if (lower.contains('clean')) return Icons.cleaning_services_outlined;
  if (lower.contains('cook') || lower.contains('chef')) {
    return Icons.restaurant_outlined;
  }
  if (lower.contains('appliance')) return Icons.home_repair_service_outlined;
  if (lower.contains('paint')) return Icons.format_paint_outlined;
  if (lower.contains('carpen')) return Icons.carpenter_outlined;
  return Icons.handyman_outlined;
}

class CategoryDetailsPage extends StatelessWidget {
  const CategoryDetailsPage({
    super.key,
    required this.slug,
    this.initialCategory,
  });
  final String slug;
  final ServiceCategoryItem? initialCategory;
  @override
  Widget build(BuildContext context) {
    if (!ApiConfig.useMocks) {
      return _RealCategoryDetailsPage(
        categoryId: slug,
        initialCategory: initialCategory,
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: DemoCatalogStore.instance.version,
      builder: (context, _, _) {
        final store = DemoCatalogStore.instance;
        final syncedCat = store.activeCategories
            .where((c) => c.slug == slug || c.id == slug)
            .firstOrNull;
        final fallback = serviceCategories.firstWhere(
          (x) => x.slug == slug,
          orElse: () => ServiceCategory(
            syncedCat?.slug ?? slug,
            syncedCat?.name ?? 'Services',
            syncedCat?.description ?? 'Available home services',
            syncedCat?.image ?? 'assets/images/categories/more_services.png',
            const [],
          ),
        );
        final categoryTitle = syncedCat?.name ?? fallback.name;
        final categoryDesc = syncedCat?.description ?? fallback.description;
        final syncedItems = store.servicesForCategory(slug).map((e) => e.item);
        final byName = <String, ServiceItem>{
          for (final item in syncedItems) item.name.toLowerCase(): item,
        };
        final items = <ServiceItem>[...syncedItems];
        for (final name in fallback.services) {
          if (byName.containsKey(name.toLowerCase())) continue;
          final existing = store.findServiceByNameOrId(name);
          if (existing != null) {
            items.add(existing);
            continue;
          }
          final (pricingType, basePrice, maxPrice, minutes) =
              defaultDemoPricingForServiceName(name);
          items.add(
            ServiceItem(
              name,
              name,
              categoryTitle,
              basePrice,
              4.8,
              minutes,
              0xe315,
              categoryId: syncedCat?.id ?? fallback.slug,
              exactBasePrice: basePrice.toDouble(),
              pricingType: pricingType,
              maxPriceAmount: maxPrice?.toDouble(),
              taxRate: 18,
            ),
          );
        }

        return AppShell(
          title: categoryTitle,
          backLocation: '/customer/categories',
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.border),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D17152A),
                      blurRadius: 18,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset(
                        syncedCat?.image ?? fallback.image,
                        height: 104,
                        width: 104,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            categoryTitle,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            categoryDesc,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.muted,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (fallback.slug == 'pest-control')
                const Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.health_and_safety_outlined,
                      color: AppColors.warning,
                    ),
                    title: Text('Safety first'),
                    subtitle: Text(
                      'Treatment precautions are shown before confirmation.',
                    ),
                  ),
                ),
              if (fallback.slug == 'laundry')
                const Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.local_shipping_outlined,
                      color: AppColors.primary,
                    ),
                    title: Text('Pickup & delivery'),
                    subtitle: Text(
                      'Pickup and delivery charges are shown separately.',
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              const SectionTitle('Available services'),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('No active services added in this category yet.'),
                )
              else
                ...items.map(
                  (service) => Card(
                    child: ListTile(
                      onTap: () =>
                          context.push('/customer/booking', extra: service),
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFEDE7FF),
                        child: Icon(Icons.check, color: AppColors.primary),
                      ),
                      title: Text(
                        service.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${service.priceLabel}'
                        '${service.isRangePricing ? ' (range)' : ' · Fixed'}'
                        ' · ${service.minutes} min',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RealCategoryDetailsPage extends StatefulWidget {
  const _RealCategoryDetailsPage({
    required this.categoryId,
    this.initialCategory,
  });
  final String categoryId;
  final ServiceCategoryItem? initialCategory;

  @override
  State<_RealCategoryDetailsPage> createState() =>
      _RealCategoryDetailsPageState();
}

class _RealCategoryDetailsPageState extends State<_RealCategoryDetailsPage> {
  late final ServiceListingBloc _bloc;
  ServiceCategoryItem? _category;

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    _bloc = ServiceListingBloc(sl<CustomerRepository>())
      ..add(ServicesLoaded(categoryId: widget.categoryId));
    if (_category == null) {
      sl<CustomerRepository>().categories().then((list) {
        if (!mounted) return;
        final match = list
            .where((item) => item.id == widget.categoryId)
            .firstOrNull;
        if (match != null) setState(() => _category = match);
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _bloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _bloc,
    child: BlocBuilder<ServiceListingBloc, ServiceState>(
      builder: (context, state) {
        final title =
            _category?.name ??
            state.all.firstOrNull?.category ??
            'Category services';
        return AppShell(
          title: title,
          backLocation: '/customer/categories',
          child: state.loading && state.all.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : state.error != null && state.all.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(state.error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: state.sessionExpired
                              ? authSession.signOut
                              : () => _bloc.add(
                                  ServicesLoaded(categoryId: widget.categoryId),
                                ),
                          child: Text(
                            state.sessionExpired ? 'Sign in again' : 'Retry',
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : state.visible.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('No active services in this category.'),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => _bloc.add(
                            ServicesLoaded(categoryId: widget.categoryId),
                          ),
                          child: const Text('Refresh'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (_category?.description?.isNotEmpty == true) ...[
                      Text(
                        _category!.description!,
                        style: const TextStyle(color: AppColors.muted),
                      ),
                      const SizedBox(height: 14),
                    ],
                    const SectionTitle('Available services'),
                    const SizedBox(height: 8),
                    ...state.visible.map(
                      (service) => Card(
                        child: ListTile(
                          onTap: () => context.push(
                            '/customer/booking?serviceId=${service.id}',
                            extra: service,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFFEDE7FF),
                            child: Icon(
                              categoryIconForName(service.name),
                              color: AppColors.primary,
                            ),
                          ),
                          title: Text(
                            service.name,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            '${service.priceLabel}'
                            '${service.isRangePricing ? ' (range)' : ''} '
                            '${service.taxRate > 0 ? '+ ${service.taxRate}% tax' : 'before tax'}'
                            ' · ${service.minutes} min'
                            '${service.description != null && service.description!.isNotEmpty ? '\n${service.description}' : ''}',
                          ),
                          isThreeLine:
                              service.description != null &&
                              service.description!.isNotEmpty,
                          trailing: const Icon(Icons.chevron_right),
                        ),
                      ),
                    ),
                    if (state.hasMore) ...[
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: state.loadingMore
                            ? null
                            : () => _bloc.add(ServicesNextPageLoaded()),
                        child: Text(
                          state.loadingMore ? 'Loading…' : 'Load more services',
                        ),
                      ),
                    ],
                  ],
                ),
        );
      },
    ),
  );
}

class CategoryCard extends StatelessWidget {
  const CategoryCard({super.key, required this.category, this.large = false});
  final ServiceCategory category;
  final bool large;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => context.push('/customer/categories/${category.slug}'),
    borderRadius: BorderRadius.circular(18),
    child: Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D17152A),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
              child: Image.asset(
                category.image,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Center(
                  child: Icon(
                    Icons.home_repair_service,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(large ? 12 : 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  category.name,
                  maxLines: large ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: large ? 14 : 12,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                  ),
                ),
                if (large)
                  Text(
                    '${category.services.length} services',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
