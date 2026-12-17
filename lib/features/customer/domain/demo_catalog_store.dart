import 'package:flutter/foundation.dart';

import 'customer_models.dart';

class DemoServiceRecord {
  const DemoServiceRecord({
    required this.item,
    required this.categorySlug,
    this.image = 'assets/images/ac-service.png',
    this.timing = 'Today',
    this.active = true,
    this.featured = false,
  });

  final ServiceItem item;
  final String categorySlug, image, timing;
  final bool active, featured;

  DemoServiceRecord copyWith({
    ServiceItem? item,
    String? categorySlug,
    String? image,
    String? timing,
    bool? active,
    bool? featured,
  }) => DemoServiceRecord(
    item: item ?? this.item,
    categorySlug: categorySlug ?? this.categorySlug,
    image: image ?? this.image,
    timing: timing ?? this.timing,
    active: active ?? this.active,
    featured: featured ?? this.featured,
  );
}

class DemoCategoryRecord {
  const DemoCategoryRecord({
    required this.id,
    required this.slug,
    required this.name,
    required this.description,
    required this.image,
    this.displayOrder = 0,
    this.active = true,
  });

  final String id, slug, name, description, image;
  final int displayOrder;
  final bool active;

  DemoCategoryRecord copyWith({
    String? name,
    String? description,
    String? image,
    int? displayOrder,
    bool? active,
  }) => DemoCategoryRecord(
    id: id,
    slug: slug,
    name: name ?? this.name,
    description: description ?? this.description,
    image: image ?? this.image,
    displayOrder: displayOrder ?? this.displayOrder,
    active: active ?? this.active,
  );
}

class DemoCatalogStore {
  DemoCatalogStore._() {
    resetToDefaults();
  }

  static final DemoCatalogStore instance = DemoCatalogStore._();

  final ValueNotifier<int> version = ValueNotifier<int>(0);
  final List<DemoCategoryRecord> _categories = <DemoCategoryRecord>[];
  final List<DemoServiceRecord> _services = <DemoServiceRecord>[];

  List<DemoCategoryRecord> get activeCategories =>
      _categories.where((c) => c.active).toList()
        ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

  List<DemoServiceRecord> get activeServices =>
      _services.where((s) => s.active).toList();

  List<DemoServiceRecord> get featuredServices {
    final active = _services.where((s) => s.active).toList();
    final featured = active.where((s) => s.featured).toList();
    final customAdded = active
        .where((s) => !s.featured && s.item.id.startsWith('S-'))
        .toList();
    return [...customAdded, ...featured];
  }

  List<DemoServiceRecord> servicesForCategory(String slugOrIdOrName) {
    final normalized = slugOrIdOrName.trim().toLowerCase();
    return _services.where((record) {
      if (!record.active) return false;
      final item = record.item;
      return record.categorySlug.toLowerCase() == normalized ||
          (item.categoryId ?? '').toLowerCase() == normalized ||
          item.category.toLowerCase() == normalized ||
          _slugify(item.category) == normalized;
    }).toList();
  }

  ServiceItem? findServiceByNameOrId(String query) {
    final q = query.trim().toLowerCase();
    for (final entry in _services) {
      if (!entry.active) continue;
      if (entry.item.id.toLowerCase() == q ||
          entry.item.name.toLowerCase() == q) {
        return entry.item;
      }
    }
    return null;
  }

  void resetToDefaults() {
    _categories
      ..clear()
      ..addAll(_defaultCategories);
    _services
      ..clear()
      ..addAll(_defaultServices);
    version.value++;
  }

  void syncCategory({
    required String id,
    required String name,
    String? description,
    int displayOrder = 0,
    bool active = true,
  }) {
    final slug = _slugify(name);
    final idx = _categories.indexWhere(
      (c) => c.id == id || c.slug == slug || c.name.toLowerCase() == name.trim().toLowerCase(),
    );
    final desc = (description ?? '').trim();
    if (idx >= 0) {
      _categories[idx] = _categories[idx].copyWith(
        name: name.trim(),
        description: desc.isEmpty ? _categories[idx].description : desc,
        displayOrder: displayOrder,
        active: active,
      );
    } else {
      _categories.add(
        DemoCategoryRecord(
          id: id,
          slug: slug,
          name: name.trim(),
          description: desc.isEmpty ? 'Professional $name services' : desc,
          image: _imageForCategory(name),
          displayOrder: displayOrder,
          active: active,
        ),
      );
    }
    version.value++;
  }

  void setCategoryActive(String id, bool active) {
    final idx = _categories.indexWhere((c) => c.id == id);
    if (idx >= 0) {
      _categories[idx] = _categories[idx].copyWith(active: active);
      version.value++;
    }
  }

  void syncService({
    required String id,
    required String categoryId,
    required String categoryName,
    required String name,
    required String description,
    required String pricingType,
    required double basePrice,
    double? maxPrice,
    required int durationMinutes,
    required double taxRate,
    bool active = true,
  }) {
    final normalizedType =
        pricingType.toUpperCase() == 'RANGE' &&
            maxPrice != null &&
            maxPrice >= basePrice
        ? 'RANGE'
        : 'FIXED';
    final resolvedMax = normalizedType == 'RANGE' ? maxPrice : null;
    final cleanName = name.trim();
    final idx = _services.indexWhere(
      (s) =>
          s.item.id == id ||
          s.item.name.toLowerCase() == cleanName.toLowerCase(),
    );
    final resolvedCategory = _resolveCategorySlug(categoryId, categoryName);
    final previous = idx >= 0 ? _services[idx] : null;
    final item = ServiceItem(
      previous?.item.id ?? id,
      cleanName,
      categoryName.trim().isEmpty ? 'Home Maintenance' : categoryName.trim(),
      basePrice.round(),
      previous?.item.rating ?? 4.8,
      durationMinutes,
      previous?.item.icon ?? 0xe315,
      categoryId: categoryId,
      description: description.trim(),
      exactBasePrice: basePrice,
      pricingType: normalizedType,
      maxPriceAmount: resolvedMax,
      taxRate: taxRate,
    );
    if (idx >= 0) {
      _services[idx] = previous!.copyWith(
        item: item,
        categorySlug: resolvedCategory,
        active: active,
      );
    } else {
      _services.add(
        DemoServiceRecord(
          item: item,
          categorySlug: resolvedCategory,
          image: _imageForCategory(categoryName),
          timing: 'Today',
          active: active,
          featured: true,
        ),
      );
    }
    version.value++;
  }

  void setServiceActive(String id, bool active) {
    final idx = _services.indexWhere((s) => s.item.id == id);
    if (idx >= 0) {
      _services[idx] = _services[idx].copyWith(active: active);
      version.value++;
    }
  }

  String _resolveCategorySlug(String categoryId, String categoryName) {
    final byId = _categories.where((c) => c.id == categoryId).firstOrNull;
    if (byId != null) return byId.slug;
    return _slugify(categoryName);
  }

  static String _slugify(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll('&', ' ')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  static String _imageForCategory(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('ac') || lower.contains('hvac')) {
      return 'assets/images/categories/ac_hvac.png';
    }
    if (lower.contains('electric')) {
      return 'assets/images/categories/electrical.png';
    }
    if (lower.contains('plumb')) {
      return 'assets/images/categories/plumbing.png';
    }
    if (lower.contains('cook') || lower.contains('chef')) {
      return 'assets/images/categories/cooking_chef.png';
    }
    if (lower.contains('clean')) {
      return 'assets/images/categories/cleaning.png';
    }
    if (lower.contains('appliance')) {
      return 'assets/images/categories/appliance_repair.png';
    }
    if (lower.contains('carp')) {
      return 'assets/images/categories/carpenter.png';
    }
    if (lower.contains('pest')) {
      return 'assets/images/categories/pest_control.png';
    }
    if (lower.contains('paint')) {
      return 'assets/images/categories/painting.png';
    }
    if (lower.contains('smart')) {
      return 'assets/images/categories/smart_home.png';
    }
    if (lower.contains('laundry')) {
      return 'assets/images/categories/laundry.png';
    }
    return 'assets/images/categories/more_services.png';
  }
}

const _defaultCategories = <DemoCategoryRecord>[
  DemoCategoryRecord(
    id: 'CAT-01',
    slug: 'ac-hvac',
    name: 'AC & HVAC',
    description: 'Cooling, heating and air-quality care',
    image: 'assets/images/categories/ac_hvac.png',
    displayOrder: 0,
  ),
  DemoCategoryRecord(
    id: 'CAT-EL',
    slug: 'electrical',
    name: 'Electrical',
    description: 'Safe installations and electrical repairs',
    image: 'assets/images/categories/electrical.png',
    displayOrder: 1,
  ),
  DemoCategoryRecord(
    id: 'CAT-PL',
    slug: 'plumbing',
    name: 'Plumbing',
    description: 'Leaks, fittings and water-system services',
    image: 'assets/images/categories/plumbing.png',
    displayOrder: 2,
  ),
  DemoCategoryRecord(
    id: 'CAT-CK',
    slug: 'cooking-chef',
    name: 'Cooking & Chef',
    description: 'Flexible cooks and chefs for your home',
    image: 'assets/images/categories/cooking_chef.png',
    displayOrder: 3,
  ),
  DemoCategoryRecord(
    id: 'CAT-03',
    slug: 'cleaning',
    name: 'Cleaning',
    description: 'Professional cleaning for every room',
    image: 'assets/images/categories/cleaning.png',
    displayOrder: 4,
  ),
  DemoCategoryRecord(
    id: 'CAT-02',
    slug: 'appliance-repair',
    name: 'Appliance Repair',
    description: 'Diagnosis and repair for home appliances',
    image: 'assets/images/categories/appliance_repair.png',
    displayOrder: 5,
  ),
  DemoCategoryRecord(
    id: 'CAT-CP',
    slug: 'carpenter',
    name: 'Carpenter',
    description: 'Furniture, fittings and custom woodwork',
    image: 'assets/images/categories/carpenter.png',
    displayOrder: 6,
  ),
  DemoCategoryRecord(
    id: 'CAT-PC',
    slug: 'pest-control',
    name: 'Pest Control',
    description: 'Safe treatment with clear precautions',
    image: 'assets/images/categories/pest_control.png',
    displayOrder: 7,
  ),
  DemoCategoryRecord(
    id: 'CAT-PT',
    slug: 'painting',
    name: 'Painting',
    description: 'Painting, waterproofing and renovation',
    image: 'assets/images/categories/painting.png',
    displayOrder: 8,
  ),
  DemoCategoryRecord(
    id: 'CAT-HM',
    slug: 'home-maintenance',
    name: 'Home Maintenance',
    description: 'Repairs, inspection and preventive care',
    image: 'assets/images/categories/home_maintenance.png',
    displayOrder: 9,
  ),
  DemoCategoryRecord(
    id: 'CAT-SH',
    slug: 'smart-home',
    name: 'Smart Home',
    description: 'Connected security and automation setup',
    image: 'assets/images/categories/smart_home.png',
    displayOrder: 10,
  ),
  DemoCategoryRecord(
    id: 'CAT-LD',
    slug: 'laundry',
    name: 'Laundry',
    description: 'Pickup, garment care and delivery',
    image: 'assets/images/categories/laundry.png',
    displayOrder: 11,
  ),
  DemoCategoryRecord(
    id: 'CAT-MS',
    slug: 'more-services',
    name: 'More Services',
    description: 'Additional services available in your area',
    image: 'assets/images/categories/more_services.png',
    displayOrder: 12,
  ),
];

const _defaultServices = <DemoServiceRecord>[
  DemoServiceRecord(
    item: ServiceItem(
      'S-01',
      'AC deep service',
      'AC & HVAC',
      799,
      4.9,
      60,
      0xe1d3,
      categoryId: 'CAT-01',
      description: 'Foam jet coil cleaning and cooling check.',
      exactBasePrice: 799,
      pricingType: 'FIXED',
      taxRate: 18,
    ),
    categorySlug: 'ac-hvac',
    image: 'assets/images/ac-service.png',
    timing: 'Today',
    featured: true,
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'S-02',
      'Leak repair',
      'Plumbing',
      499,
      4.8,
      45,
      0xe4ca,
      categoryId: 'CAT-PL',
      description: 'Tap, valve, or hidden pipe inspection & repair.',
      exactBasePrice: 499,
      pricingType: 'RANGE',
      maxPriceAmount: 899,
      taxRate: 18,
    ),
    categorySlug: 'plumbing',
    image: 'assets/images/plumbing-service.png',
    timing: 'Today',
    featured: true,
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'el1',
      'Electrical safety check',
      'Electrical',
      599,
      4.7,
      50,
      0xe237,
      categoryId: 'CAT-EL',
      description: 'Inspect MCB, earthing and load safety points.',
      exactBasePrice: 599,
      pricingType: 'FIXED',
      taxRate: 18,
    ),
    categorySlug: 'electrical',
    image: 'assets/images/categories/electrical.png',
    timing: 'Tomorrow',
    featured: true,
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'cl1',
      'Home cleaning',
      'Cleaning',
      1299,
      4.9,
      120,
      0xe16c,
      categoryId: 'CAT-03',
      description: 'Deep room, kitchen and bathroom sanitization.',
      exactBasePrice: 1299,
      pricingType: 'RANGE',
      maxPriceAmount: 2499,
      taxRate: 18,
    ),
    categorySlug: 'cleaning',
    image: 'assets/images/cleaning-service.png',
    timing: 'This week',
    featured: true,
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'ap1',
      'Appliance inspection',
      'Appliance Repair',
      399,
      4.6,
      45,
      0xe1b1,
      categoryId: 'CAT-02',
      description: 'Diagnostic inspection for washing machine, fridge, or microwave.',
      exactBasePrice: 399,
      pricingType: 'RANGE',
      maxPriceAmount: 899,
      taxRate: 18,
    ),
    categorySlug: 'appliance-repair',
    image: 'assets/images/categories/appliance_repair.png',
    timing: 'Tomorrow',
    featured: true,
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'ap2',
      'Washing machine repair',
      'Appliance Repair',
      699,
      4.7,
      75,
      0xe1b1,
      categoryId: 'CAT-02',
      description: 'Diagnose spin, drain and motor issues.',
      exactBasePrice: 699,
      pricingType: 'RANGE',
      maxPriceAmount: 1499,
      taxRate: 18,
    ),
    categorySlug: 'appliance-repair',
    image: 'assets/images/categories/appliance_repair.png',
    timing: 'Today',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'ac-install',
      'AC Installation',
      'AC & HVAC',
      1499,
      4.9,
      90,
      0xe1d3,
      categoryId: 'CAT-01',
      description: 'Split or window AC mounting and vacuum pressure check.',
      exactBasePrice: 1499,
      pricingType: 'FIXED',
      taxRate: 18,
    ),
    categorySlug: 'ac-hvac',
    image: 'assets/images/categories/ac_hvac.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'ac-repair',
      'AC Repair',
      'AC & HVAC',
      499,
      4.8,
      60,
      0xe1d3,
      categoryId: 'CAT-01',
      description: 'Cooling fault diagnosis, capacitor and airflow check.',
      exactBasePrice: 499,
      pricingType: 'RANGE',
      maxPriceAmount: 1299,
      taxRate: 18,
    ),
    categorySlug: 'ac-hvac',
    image: 'assets/images/categories/ac_hvac.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'ac-gas',
      'AC Gas Refill',
      'AC & HVAC',
      1899,
      4.8,
      75,
      0xe1d3,
      categoryId: 'CAT-01',
      description: 'Leak test, vacuum flush and refrigerant top-up.',
      exactBasePrice: 1899,
      pricingType: 'RANGE',
      maxPriceAmount: 2799,
      taxRate: 18,
    ),
    categorySlug: 'ac-hvac',
    image: 'assets/images/categories/ac_hvac.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'el-fan',
      'Fan Repair',
      'Electrical',
      299,
      4.7,
      35,
      0xe237,
      categoryId: 'CAT-EL',
      description: 'Ceiling or exhaust fan noise, capacitor and speed fix.',
      exactBasePrice: 299,
      pricingType: 'RANGE',
      maxPriceAmount: 499,
      taxRate: 18,
    ),
    categorySlug: 'electrical',
    image: 'assets/images/categories/electrical.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'el-led',
      'Light & LED Installation',
      'Electrical',
      199,
      4.8,
      30,
      0xe237,
      categoryId: 'CAT-EL',
      description: 'Install ceiling lights, battens, or panel fixtures.',
      exactBasePrice: 199,
      pricingType: 'FIXED',
      taxRate: 18,
    ),
    categorySlug: 'electrical',
    image: 'assets/images/categories/electrical.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'el-switch',
      'Switch & Socket Repair',
      'Electrical',
      249,
      4.7,
      30,
      0xe237,
      categoryId: 'CAT-EL',
      description: 'Replace faulty switches, power sockets and regulators.',
      exactBasePrice: 249,
      pricingType: 'RANGE',
      maxPriceAmount: 449,
      taxRate: 18,
    ),
    categorySlug: 'electrical',
    image: 'assets/images/categories/electrical.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'el-wiring',
      'Wiring & Rewiring',
      'Electrical',
      599,
      4.8,
      90,
      0xe237,
      categoryId: 'CAT-EL',
      description: 'Point-to-point concealed or casing rewiring.',
      exactBasePrice: 599,
      pricingType: 'RANGE',
      maxPriceAmount: 1999,
      taxRate: 18,
    ),
    categorySlug: 'electrical',
    image: 'assets/images/categories/electrical.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'el-mcb',
      'MCB & Fuse Repair',
      'Electrical',
      349,
      4.8,
      40,
      0xe237,
      categoryId: 'CAT-EL',
      description: 'Fix tripping MCBs, isolators and distribution board faults.',
      exactBasePrice: 349,
      pricingType: 'RANGE',
      maxPriceAmount: 699,
      taxRate: 18,
    ),
    categorySlug: 'electrical',
    image: 'assets/images/categories/electrical.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'el-short',
      'Short Circuit Repair',
      'Electrical',
      499,
      4.9,
      60,
      0xe237,
      categoryId: 'CAT-EL',
      description: 'Trace phase/neutral short faults and restore safe supply.',
      exactBasePrice: 499,
      pricingType: 'RANGE',
      maxPriceAmount: 1199,
      taxRate: 18,
    ),
    categorySlug: 'electrical',
    image: 'assets/images/categories/electrical.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'el-inverter',
      'Inverter Installation',
      'Electrical',
      699,
      4.8,
      60,
      0xe237,
      categoryId: 'CAT-EL',
      description: 'Single or double battery inverter wiring and load setup.',
      exactBasePrice: 699,
      pricingType: 'RANGE',
      maxPriceAmount: 1299,
      taxRate: 18,
    ),
    categorySlug: 'electrical',
    image: 'assets/images/categories/electrical.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'pl-tap',
      'Tap Repair',
      'Plumbing',
      199,
      4.8,
      30,
      0xe4ca,
      categoryId: 'CAT-PL',
      description: 'Washer, spindle or mixer tap leak repair.',
      exactBasePrice: 199,
      pricingType: 'RANGE',
      maxPriceAmount: 399,
      taxRate: 18,
    ),
    categorySlug: 'plumbing',
    image: 'assets/images/categories/plumbing.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'pl-drain',
      'Drain Cleaning',
      'Plumbing',
      349,
      4.7,
      45,
      0xe4ca,
      categoryId: 'CAT-PL',
      description: 'Clear clogged bathroom, balcony, or kitchen drains.',
      exactBasePrice: 349,
      pricingType: 'RANGE',
      maxPriceAmount: 699,
      taxRate: 18,
    ),
    categorySlug: 'plumbing',
    image: 'assets/images/categories/plumbing.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'cl-bath',
      'Bathroom Cleaning',
      'Cleaning',
      499,
      4.9,
      60,
      0xe16c,
      categoryId: 'CAT-03',
      description: 'Descale tiles, glass, fittings and deep sanitize.',
      exactBasePrice: 499,
      pricingType: 'FIXED',
      taxRate: 18,
    ),
    categorySlug: 'cleaning',
    image: 'assets/images/categories/cleaning.png',
  ),
  DemoServiceRecord(
    item: ServiceItem(
      'cl-sofa',
      'Sofa Cleaning',
      'Cleaning',
      599,
      4.8,
      60,
      0xe16c,
      categoryId: 'CAT-03',
      description: 'Vacuum and foam shampoo extraction per seat.',
      exactBasePrice: 599,
      pricingType: 'RANGE',
      maxPriceAmount: 1299,
      taxRate: 18,
    ),
    categorySlug: 'cleaning',
    image: 'assets/images/categories/cleaning.png',
  ),
];

(String pricingType, int basePrice, int? maxPrice, int minutes)
defaultDemoPricingForServiceName(String name) {
  final lower = name.toLowerCase();
  if (lower.contains('installation') || lower.contains('overhaul')) {
    return ('FIXED', 1499, null, 90);
  }
  if (lower.contains('gas')) return ('RANGE', 1899, 2799, 75);
  if (lower.contains('deep') || lower.contains('renovation')) {
    return ('RANGE', 999, 2499, 120);
  }
  if (lower.contains('wiring') || lower.contains('painting')) {
    return ('RANGE', 599, 1999, 90);
  }
  if (lower.contains('inspection') || lower.contains('safety')) {
    return ('FIXED', 499, null, 45);
  }
  if (lower.contains('cleaning') || lower.contains('control')) {
    return ('RANGE', 499, 1199, 60);
  }
  return ('RANGE', 399, 799, 45);
}
