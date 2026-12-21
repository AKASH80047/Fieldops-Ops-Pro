import '../../../core/network/api_client.dart';
import '../domain/customer_models.dart';
import '../domain/demo_catalog_store.dart';

abstract class CustomerRepository {
  Future<CustomerAccount?> account();
  Future<PaginatedResult<ServiceCategoryItem>> categoriesPage({
    int page = 1,
    int limit = 20,
  });
  Future<List<ServiceCategoryItem>> categories();
  Future<PaginatedResult<ServiceItem>> servicesPage({
    int page = 1,
    int limit = 20,
    String? categoryId,
    String? query,
  });
  Future<List<ServiceItem>> services();
  Future<ServiceItem> serviceById(String id);
  Future<List<CustomerBooking>> bookings();
  Future<CustomerBooking> bookingById(String id);
  Future<List<CustomerAddress>> addresses();
  Future<CustomerAddress> createAddress({
    required String label,
    required String line1,
    String? line2,
    required String city,
    required String state,
    required String postalCode,
  });
  Future<CustomerAddress> updateAddress(
    String id, {
    required String label,
    required String line1,
    String? line2,
    required String city,
    required String state,
    required String postalCode,
  });
  Future<void> deleteAddress(String id);
  Future<CustomerBooking> createBooking({
    required ServiceItem service,
    required CustomerAddress address,
    required DateTime scheduledAt,
    String? instructions,
    required String idempotencyKey,
    String? coupon,
  });
  Future<List<SupportTicket>> tickets();
  Future<SupportTicket> createTicket({
    required String subject,
    required String description,
    String priority = 'NORMAL',
    String? bookingId,
  });
}

class MockCustomerRepository implements CustomerRepository {
  final _services = const [
    ServiceItem(
      'ac1',
      'AC deep service',
      'AC Repair',
      799,
      4.9,
      60,
      0xe1d3,
      categoryId: 'ac',
      description: 'Foam jet coil clean, drain flush and cooling check.',
    ),
    ServiceItem(
      'pl1',
      'Leak & tap repair',
      'Plumbing',
      499,
      4.8,
      45,
      0xe800,
      categoryId: 'plumbing',
      description: 'Fix dripping taps, mixers and minor pipe leaks.',
    ),
    ServiceItem(
      'el1',
      'Electrical safety check',
      'Electrical',
      599,
      4.7,
      50,
      0xe1a3,
      categoryId: 'electrical',
      description: 'Inspect MCB, earthing and load safety points.',
    ),
    ServiceItem(
      'cl1',
      'Premium home cleaning',
      'Cleaning',
      1299,
      4.9,
      120,
      0xe3b7,
      categoryId: 'cleaning',
      description: 'Deep room, kitchen and bathroom sanitization.',
    ),
    ServiceItem(
      'ap1',
      'Washing machine repair',
      'Appliance Repair',
      699,
      4.6,
      75,
      0xe1b1,
      categoryId: 'appliances',
      description: 'Diagnose spin, drain and motor issues.',
      pricingType: 'RANGE',
      maxPriceAmount: 1499,
    ),
  ];
  final _createdBookings = <CustomerBooking>[];
  final _tickets = <SupportTicket>[
    const SupportTicket('T-1024', 'Invoice correction', 'Open'),
    const SupportTicket('T-981', 'Technician feedback', 'Resolved'),
  ];
  final _addresses = <CustomerAddress>[
    const CustomerAddress(
      id: 'demo-address',
      label: 'Home',
      line1: 'Connaught Place',
      city: 'New Delhi',
      state: 'Delhi',
      postalCode: '110001',
    ),
  ];

  @override
  Future<CustomerAccount?> account() async => const CustomerAccount(
    id: 'demo-customer',
    name: 'Alex Morgan',
    email: 'alex@fieldops.io',
  );

  @override
  Future<List<ServiceCategoryItem>> categories() async {
    final synced = DemoCatalogStore.instance.activeCategories;
    if (synced.isNotEmpty) {
      return synced
          .map(
            (c) => ServiceCategoryItem(
              c.id,
              c.name,
              description: c.description,
              displayOrder: c.displayOrder,
            ),
          )
          .toList();
    }
    return const [
      ServiceCategoryItem('ac', 'AC Repair', displayOrder: 0),
      ServiceCategoryItem('plumbing', 'Plumbing', displayOrder: 1),
      ServiceCategoryItem('electrical', 'Electrical', displayOrder: 2),
      ServiceCategoryItem('cleaning', 'Cleaning', displayOrder: 3),
      ServiceCategoryItem('appliances', 'Appliance Repair', displayOrder: 4),
    ];
  }

  @override
  Future<PaginatedResult<ServiceCategoryItem>> categoriesPage({
    int page = 1,
    int limit = 20,
  }) async {
    final all = await categories();
    final start = ((page - 1) * limit).clamp(0, all.length);
    final end = (start + limit).clamp(0, all.length);
    return PaginatedResult(
      items: all.sublist(start, end),
      page: page,
      limit: limit,
      total: all.length,
    );
  }

  @override
  Future<List<ServiceItem>> services() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final synced = DemoCatalogStore.instance.activeServices;
    if (synced.isNotEmpty) {
      return synced.map((record) => record.item).toList();
    }
    return _services;
  }

  @override
  Future<PaginatedResult<ServiceItem>> servicesPage({
    int page = 1,
    int limit = 20,
    String? categoryId,
    String? query,
  }) async {
    final all = await services();
    final q = (query ?? '').trim().toLowerCase();
    final filtered = all
        .where(
          (item) =>
              (categoryId == null ||
                  item.categoryId == categoryId ||
                  item.category == categoryId) &&
              (q.isEmpty ||
                  item.name.toLowerCase().contains(q) ||
                  (item.description ?? '').toLowerCase().contains(q)),
        )
        .toList();
    final start = ((page - 1) * limit).clamp(0, filtered.length);
    final end = (start + limit).clamp(0, filtered.length);
    return PaginatedResult(
      items: filtered.sublist(start, end),
      page: page,
      limit: limit,
      total: filtered.length,
    );
  }

  @override
  Future<ServiceItem> serviceById(String id) async {
    final all = DemoCatalogStore.instance.activeServices
        .map((record) => record.item)
        .toList();
    final pool = all.isNotEmpty ? all : _services;
    return pool.firstWhere(
      (item) => item.id == id || item.name == id,
      orElse: () => throw const ApiException('Service not found', status: 404),
    );
  }

  @override
  Future<List<CustomerBooking>> bookings() async => [
    ..._createdBookings,
    CustomerBooking(
      'FO-1842',
      'AC deep service',
      'Tomorrow · 10:00 AM',
      799,
      'In progress',
      serviceId: 'ac1',
      rawStatus: 'IN_PROGRESS',
    ),
    CustomerBooking(
      'FO-1774',
      'Premium home cleaning',
      '09 Nov 2026',
      1299,
      'Completed',
      serviceId: 'cl1',
      rawStatus: 'COMPLETED',
    ),
    CustomerBooking(
      'FO-1701',
      'Leak & tap repair',
      '21 Oct 2026',
      499,
      'Cancelled',
      serviceId: 'pl1',
      rawStatus: 'CANCELLED',
    ),
  ];

  @override
  Future<CustomerBooking> bookingById(String id) async {
    final all = await bookings();
    return all.firstWhere(
      (item) => item.id == id,
      orElse: () => throw const ApiException('Booking not found', status: 404),
    );
  }

  @override
  Future<List<CustomerAddress>> addresses() async => List.of(_addresses);

  @override
  Future<CustomerAddress> createAddress({
    required String label,
    required String line1,
    String? line2,
    required String city,
    required String state,
    required String postalCode,
  }) async {
    final address = CustomerAddress(
      id: 'demo-address-${_addresses.length + 1}',
      label: label,
      line1: line1,
      line2: line2,
      city: city,
      state: state,
      postalCode: postalCode,
    );
    _addresses.add(address);
    return address;
  }

  @override
  Future<CustomerAddress> updateAddress(
    String id, {
    required String label,
    required String line1,
    String? line2,
    required String city,
    required String state,
    required String postalCode,
  }) async {
    final idx = _addresses.indexWhere((a) => a.id == id);
    final updated = CustomerAddress(
      id: id,
      label: label,
      line1: line1,
      line2: line2,
      city: city,
      state: state,
      postalCode: postalCode,
    );
    if (idx >= 0) {
      _addresses[idx] = updated;
    } else {
      _addresses.add(updated);
    }
    return updated;
  }

  @override
  Future<void> deleteAddress(String id) async {
    _addresses.removeWhere((a) => a.id == id);
  }

  @override
  Future<CustomerBooking> createBooking({
    required ServiceItem service,
    required CustomerAddress address,
    required DateTime scheduledAt,
    String? instructions,
    required String idempotencyKey,
    String? coupon,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final existing = _createdBookings
        .where((x) => x.idempotencyKey == idempotencyKey)
        .firstOrNull;
    if (existing != null) return existing;
    final booking = CustomerBooking(
      'FO-${1908 + _createdBookings.length}',
      service.name,
      scheduledAt.toLocal().toString(),
      coupon == 'FIELD20' ? (service.price * .8).round() : service.price,
      'Upcoming',
      scheduledAt: scheduledAt,
      address: address,
      idempotencyKey: idempotencyKey,
      serviceId: service.id,
      instructions: instructions,
      rawStatus: 'PENDING',
    );
    _createdBookings.insert(0, booking);
    return booking;
  }

  @override
  Future<List<SupportTicket>> tickets() async => List.of(_tickets);

  @override
  Future<SupportTicket> createTicket({
    required String subject,
    required String description,
    String priority = 'NORMAL',
    String? bookingId,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final ticket = SupportTicket(
      'T-${1025 + _tickets.length}',
      subject,
      'Open',
    );
    _tickets.insert(0, ticket);
    return ticket;
  }
}

class ApiCustomerRepository implements CustomerRepository {
  ApiCustomerRepository(this.api);
  final ApiClient api;

  @override
  Future<CustomerAccount?> account() async {
    final response = await api.get<Map<String, dynamic>>('/auth/me');
    final data = response.data?['data'] as Map<String, dynamic>?;
    if (data == null) return null;
    return CustomerAccount(
      id: '${data['id'] ?? ''}',
      name: '${data['name'] ?? 'Customer'}',
      email: '${data['email'] ?? ''}',
      phone: data['phone'] as String?,
    );
  }

  @override
  Future<PaginatedResult<ServiceCategoryItem>> categoriesPage({
    int page = 1,
    int limit = 20,
  }) async {
    final response = await api.get<Map<String, dynamic>>(
      '/service-categories',
      query: {'page': page, 'limit': limit},
    );
    final body = response.data ?? const {};
    final rows = body['data'] as List<dynamic>? ?? const [];
    final items = rows
        .whereType<Map<String, dynamic>>()
        .map(
          (x) => ServiceCategoryItem(
            '${x['id']}',
            '${x['name']}',
            description: x['description'] as String?,
            displayOrder: (x['displayOrder'] as num? ?? 0).toInt(),
            imageObjectKey: x['imageObjectKey'] as String?,
          ),
        )
        .toList();
    final meta = body['meta'] as Map<String, dynamic>?;
    return PaginatedResult(
      items: items,
      page: (meta?['page'] as num? ?? page).toInt(),
      limit: (meta?['limit'] as num? ?? limit).toInt(),
      total: (meta?['total'] as num? ?? items.length).toInt(),
    );
  }

  @override
  Future<List<ServiceCategoryItem>> categories() async {
    final result = <ServiceCategoryItem>[];
    final seenIds = <String>{};
    var page = 1;
    while (true) {
      final pageResult = await categoriesPage(page: page, limit: 100);
      var added = 0;
      for (final item in pageResult.items) {
        if (seenIds.add(item.id)) {
          result.add(item);
          added++;
        }
      }
      if (result.length >= pageResult.total ||
          pageResult.items.isEmpty ||
          added == 0) {
        break;
      }
      page++;
    }
    return result;
  }

  @override
  Future<PaginatedResult<ServiceItem>> servicesPage({
    int page = 1,
    int limit = 20,
    String? categoryId,
    String? query,
  }) async {
    final params = <String, dynamic>{
      'page': page,
      'limit': limit,
      if (categoryId != null && categoryId.isNotEmpty) 'categoryId': categoryId,
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
    };
    final response = await api.get<Map<String, dynamic>>(
      '/services',
      query: params,
    );
    final body = response.data ?? const {};
    final rows = body['data'] as List<dynamic>? ?? const [];
    final items = rows.whereType<Map<String, dynamic>>().map(_service).toList();
    final meta = body['meta'] as Map<String, dynamic>?;
    return PaginatedResult(
      items: items,
      page: (meta?['page'] as num? ?? page).toInt(),
      limit: (meta?['limit'] as num? ?? limit).toInt(),
      total: (meta?['total'] as num? ?? items.length).toInt(),
    );
  }

  @override
  Future<List<ServiceItem>> services() async {
    final result = <ServiceItem>[];
    final seenIds = <String>{};
    var page = 1;
    while (true) {
      final pageResult = await servicesPage(page: page, limit: 100);
      var added = 0;
      for (final item in pageResult.items) {
        if (seenIds.add(item.id)) {
          result.add(item);
          added++;
        }
      }
      if (result.length >= pageResult.total ||
          pageResult.items.isEmpty ||
          added == 0) {
        break;
      }
      page++;
    }
    return result;
  }

  @override
  Future<ServiceItem> serviceById(String id) async {
    final response = await api.get<Map<String, dynamic>>('/services/$id');
    final data = response.data?['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw const ApiException('Service not found', status: 404);
    }
    return _service(data);
  }

  @override
  Future<List<CustomerAddress>> addresses() async => _rows(
    await api.get<Map<String, dynamic>>('/customer/addresses'),
  ).map(_address).toList();

  @override
  Future<CustomerAddress> createAddress({
    required String label,
    required String line1,
    String? line2,
    required String city,
    required String state,
    required String postalCode,
  }) async {
    final response = await api.post<Map<String, dynamic>>(
      '/customer/addresses',
      data: {
        'label': label.trim(),
        'line1': line1.trim(),
        if (line2 != null && line2.trim().isNotEmpty) 'line2': line2.trim(),
        'city': city.trim(),
        'state': state.trim(),
        'postalCode': postalCode.trim(),
      },
    );
    return _address(response.data!['data'] as Map<String, dynamic>);
  }

  @override
  Future<CustomerAddress> updateAddress(
    String id, {
    required String label,
    required String line1,
    String? line2,
    required String city,
    required String state,
    required String postalCode,
  }) async {
    final response = await api.patch<Map<String, dynamic>>(
      '/customer/addresses/$id',
      data: {
        'label': label.trim(),
        'line1': line1.trim(),
        'line2': (line2 ?? '').trim().isEmpty ? null : line2!.trim(),
        'city': city.trim(),
        'state': state.trim(),
        'postalCode': postalCode.trim(),
      },
    );
    return _address(response.data!['data'] as Map<String, dynamic>);
  }

  @override
  Future<void> deleteAddress(String id) async {
    await api.delete<void>('/customer/addresses/$id');
  }

  @override
  Future<List<CustomerBooking>> bookings() async => _rows(
    await api.get<Map<String, dynamic>>('/bookings'),
  ).map(_booking).toList();

  @override
  Future<CustomerBooking> bookingById(String id) async {
    final response = await api.get<Map<String, dynamic>>('/bookings/$id');
    final data = response.data?['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw const ApiException('Booking not found', status: 404);
    }
    return _booking(data);
  }

  @override
  Future<CustomerBooking> createBooking({
    required ServiceItem service,
    required CustomerAddress address,
    required DateTime scheduledAt,
    String? instructions,
    required String idempotencyKey,
    String? coupon,
  }) async {
    try {
      final response = await api.post<Map<String, dynamic>>(
        '/bookings',
        data: {
          'serviceId': service.id,
          'addressId': address.id,
          'scheduledAt': scheduledAt.toUtc().toIso8601String(),
          if (instructions?.trim().isNotEmpty == true)
            'instructions': instructions!.trim(),
        },
        options: idempotencyOptions(idempotencyKey),
      );
      return _booking(response.data!['data'] as Map<String, dynamic>);
    } on ApiException catch (error) {
      if (error.status != null && error.status! < 500) rethrow;
      try {
        final saved = (await bookings())
            .where((x) => x.idempotencyKey == idempotencyKey)
            .firstOrNull;
        if (saved != null) return saved;
      } catch (_) {
        // Keep the original request failure when recovery lookup also fails.
      }
      rethrow;
    }
  }

  @override
  Future<List<SupportTicket>> tickets() async {
    final response = await api.get<Map<String, dynamic>>(
      '/customer/support-tickets',
    );
    return _rows(response)
        .map(
          (row) => SupportTicket(
            '${row['id']}',
            '${row['subject'] ?? 'Complaint'}',
            _ticketStatus('${row['status'] ?? 'OPEN'}'),
          ),
        )
        .toList();
  }

  @override
  Future<SupportTicket> createTicket({
    required String subject,
    required String description,
    String priority = 'NORMAL',
    String? bookingId,
  }) async {
    final response = await api.post<Map<String, dynamic>>(
      '/customer/support-tickets',
      data: {
        'subject': subject,
        'description': description,
        'priority': priority,
        'bookingId': ?bookingId,
      },
    );
    final row = response.data?['data'] as Map<String, dynamic>?;
    if (row == null) throw const ApiException('Invalid complaint response');
    return SupportTicket(
      '${row['id']}',
      '${row['subject'] ?? subject}',
      _ticketStatus('${row['status'] ?? 'OPEN'}'),
    );
  }

  static String _ticketStatus(String value) => value
      .toLowerCase()
      .replaceAll('_', ' ')
      .split(' ')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');

  static List<Map<String, dynamic>> _rows(dynamic response) =>
      ((response.data as Map<String, dynamic>?)?['data'] as List<dynamic>? ??
              const [])
          .whereType<Map<String, dynamic>>()
          .toList();

  static double _decimal(dynamic value) => double.tryParse('$value') ?? 0;

  static int _money(dynamic value) => _decimal(value).round();

  static ServiceItem _service(Map<String, dynamic> x) {
    final category = x['category'] as Map<String, dynamic>? ?? const {};
    final categoryName = '${category['name'] ?? ''}';
    final coverage = x['coverage'] as List<dynamic>?;
    List<String>? supportedPostalCodes;
    if (coverage != null && coverage.isNotEmpty) {
      final pins = <String>{};
      for (final item in coverage.whereType<Map<String, dynamic>>()) {
        if (item['active'] == false) continue;
        final area = item['serviceArea'] as Map<String, dynamic>?;
        if (area == null || area['active'] == false) continue;
        final areaPins = area['postalCodes'] as List<dynamic>? ?? const [];
        for (final pin in areaPins) {
          final text = '$pin'.trim();
          if (text.isNotEmpty) pins.add(text);
        }
      }
      supportedPostalCodes = pins.toList();
    }
    final exactBase = _decimal(x['basePrice']);
    final taxRate = _decimal(x['taxRate']);
    final pricingType = '${x['pricingType'] ?? 'FIXED'}'.toUpperCase();
    final maxPrice = x['maxPrice'] == null ? null : _decimal(x['maxPrice']);
    return ServiceItem(
      '${x['id']}',
      '${x['name']}',
      categoryName,
      exactBase.round(),
      0,
      (x['durationMinutes'] as num? ?? 0).toInt(),
      _iconForService('${x['name']}', categoryName),
      categoryId: x['categoryId'] as String? ?? category['id'] as String?,
      description: x['description'] as String?,
      exactBasePrice: exactBase,
      pricingType: pricingType,
      maxPriceAmount: maxPrice,
      taxRate: taxRate,
      supportedPostalCodes: supportedPostalCodes,
    );
  }

  static int _iconForService(String name, String category) {
    final text = '$name $category'.toLowerCase();
    if (text.contains('ac') || text.contains('hvac')) return 0xe1d3;
    if (text.contains('plumb') || text.contains('leak')) return 0xe4ca;
    if (text.contains('electric')) return 0xe237;
    if (text.contains('clean')) return 0xe16c;
    if (text.contains('cook') || text.contains('chef')) return 0xe532;
    return 0xe315;
  }

  static CustomerAddress _address(Map<String, dynamic> x) => CustomerAddress(
    id: '${x['id']}',
    label: '${x['label']}',
    line1: '${x['line1']}',
    line2: x['line2'] as String?,
    city: '${x['city']}',
    state: '${x['state']}',
    postalCode: '${x['postalCode']}',
  );

  static CustomerBooking _booking(Map<String, dynamic> x) {
    final service = x['service'] as Map<String, dynamic>? ?? const {};
    final invoice = x['invoice'] as Map<String, dynamic>?;
    final address = x['address'] as Map<String, dynamic>?;
    final job = x['job'] as Map<String, dynamic>?;
    final assignments = job?['assignments'] as List<dynamic>? ?? const [];
    final activeAssignment = assignments
        .whereType<Map<String, dynamic>>()
        .where((item) => item['unassignedAt'] == null)
        .firstOrNull;
    final technician = activeAssignment?['technician'] as Map<String, dynamic>?;
    final technicianUser = technician?['user'] as Map<String, dynamic>?;
    final scheduled = DateTime.tryParse('${x['scheduledAt']}');
    final createdAt = DateTime.tryParse('${x['createdAt'] ?? ''}');
    final exactTotal = _decimal(
      invoice?['total'] ?? x['finalPrice'] ?? x['estimatedPrice'],
    );
    final exactSubtotal = invoice == null
        ? null
        : _decimal(invoice['subtotal']);
    final exactTax = invoice == null ? null : _decimal(invoice['tax']);
    final rawStatus = '${x['status'] ?? ''}';
    return CustomerBooking(
      '${x['id']}',
      '${service['name'] ?? 'Service'}',
      scheduled?.toLocal().toString() ?? '',
      exactTotal.round(),
      _status(rawStatus),
      scheduledAt: scheduled,
      address: address == null ? null : _address(address),
      subtotal: invoice == null ? null : _money(invoice['subtotal']),
      tax: invoice == null ? null : _money(invoice['tax']),
      idempotencyKey: x['idempotencyKey'] as String?,
      serviceId: x['serviceId'] as String? ?? service['id'] as String?,
      instructions: x['instructions'] as String?,
      rawStatus: rawStatus,
      jobStatus: job?['status'] as String?,
      technicianName: technicianUser?['name'] as String?,
      exactTotal: exactTotal,
      exactSubtotal: exactSubtotal,
      exactTax: exactTax,
      invoiceNumber: invoice?['number'] as String?,
      createdAt: createdAt,
    );
  }

  static String _status(String value) => switch (value.toUpperCase()) {
    'COMPLETED' => 'Completed',
    'CANCELLED' => 'Cancelled',
    'IN_PROGRESS' => 'In progress',
    'PENDING' || 'CONFIRMED' || 'ASSIGNED' => 'Upcoming',
    _ =>
      value
          .toLowerCase()
          .split('_')
          .map((x) => x.isEmpty ? x : '${x[0].toUpperCase()}${x.substring(1)}')
          .join(' '),
  };
}
