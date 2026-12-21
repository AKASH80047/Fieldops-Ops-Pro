import 'package:dio/dio.dart';
import 'package:field_ops_pro/app/dependency_injection.dart';
import 'package:field_ops_pro/core/network/api_client.dart';
import 'package:field_ops_pro/features/admin/data/admin_repository.dart';
import 'package:field_ops_pro/features/admin/domain/admin_models.dart';
import 'package:field_ops_pro/features/admin/presentation/admin_blocs.dart';
import 'package:field_ops_pro/features/admin/presentation/admin_dashboard_bloc.dart';
import 'package:field_ops_pro/features/admin/presentation/admin_pages.dart';
import 'package:field_ops_pro/app/dependency_injection.dart' show sl;
import 'package:field_ops_pro/features/customer/data/customer_repository.dart';
import 'package:field_ops_pro/features/customer/domain/customer_models.dart';
import 'package:field_ops_pro/features/customer/presentation/customer_blocs.dart';
import 'package:field_ops_pro/features/customer/presentation/real_booking_page.dart';
import 'package:field_ops_pro/features/customer/presentation/real_customer_views.dart';
import 'package:field_ops_pro/features/customer/presentation/service_categories.dart';
import 'package:field_ops_pro/features/technician/data/technician_repository.dart';
import 'package:field_ops_pro/features/technician/domain/technician_job.dart';
import 'package:field_ops_pro/features/technician/presentation/technician_blocs.dart';
import 'package:field_ops_pro/features/technician/presentation/technician_home_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _InMemoryCustomerApi implements CustomerRepository {
  final List<ServiceCategoryItem> categoryRows = const [
    ServiceCategoryItem('cat-ac', 'AC & HVAC', description: 'Cooling care'),
    ServiceCategoryItem('cat-pl', 'Plumbing', description: 'Pipes and leaks'),
  ];
  final List<ServiceItem> serviceRows = const [
    ServiceItem(
      '11111111-1111-4111-8111-111111111111',
      'AC deep service',
      'AC & HVAC',
      799,
      0,
      60,
      0xe1d3,
      categoryId: 'cat-ac',
      description: 'Foam jet coil cleaning',
      exactBasePrice: 799,
      taxRate: 18,
      supportedPostalCodes: ['560001'],
    ),
    ServiceItem(
      '22222222-2222-4222-8222-222222222222',
      'Tap repair',
      'Plumbing',
      499,
      0,
      45,
      0xe4ca,
      categoryId: 'cat-pl',
      exactBasePrice: 499,
      taxRate: 0,
    ),
  ];

  final List<CustomerAddress> addressRows = [
    const CustomerAddress(
      id: 'addr-supported',
      label: 'Home',
      line1: '12 MG Road',
      city: 'Bengaluru',
      state: 'Karnataka',
      postalCode: '560001',
    ),
    const CustomerAddress(
      id: 'addr-outside',
      label: 'Parents',
      line1: '99 Outer Ring',
      city: 'Mysuru',
      state: 'Karnataka',
      postalCode: '570001',
    ),
  ];

  final List<CustomerBooking> bookingRows = [];
  final List<String> receivedIdempotencyKeys = [];
  int createBookingCalls = 0;
  bool failNextCreateAddress = false;
  bool failNextCreateBookingWithLostResponse = false;
  Duration createBookingDelay = Duration.zero;
  ApiException? nextBookingError;
  ApiException? nextBookingsLoadError;

  @override
  Future<CustomerAccount?> account() async => const CustomerAccount(
    id: 'cust-1',
    name: 'Riya Sen',
    email: 'riya@example.com',
  );

  @override
  Future<List<ServiceCategoryItem>> categories() async => categoryRows;

  @override
  Future<PaginatedResult<ServiceCategoryItem>> categoriesPage({
    int page = 1,
    int limit = 20,
  }) async => PaginatedResult(
    items: categoryRows,
    page: page,
    limit: limit,
    total: categoryRows.length,
  );

  @override
  Future<List<ServiceItem>> services() async => serviceRows;

  @override
  Future<PaginatedResult<ServiceItem>> servicesPage({
    int page = 1,
    int limit = 20,
    String? categoryId,
    String? query,
  }) async {
    final filtered = categoryId == null
        ? serviceRows
        : serviceRows.where((s) => s.categoryId == categoryId).toList();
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
  Future<ServiceItem> serviceById(String id) async => serviceRows.firstWhere(
    (s) => s.id == id,
    orElse: () => throw const ApiException('Service not found', status: 404),
  );

  @override
  Future<List<CustomerAddress>> addresses() async => List.of(addressRows);

  @override
  Future<CustomerAddress> createAddress({
    required String label,
    required String line1,
    String? line2,
    required String city,
    required String state,
    required String postalCode,
  }) async {
    if (failNextCreateAddress) {
      failNextCreateAddress = false;
      throw const ApiException('Address validation failed', status: 422);
    }
    final created = CustomerAddress(
      id: 'addr-${addressRows.length + 1}',
      label: label,
      line1: line1,
      line2: line2,
      city: city,
      state: state,
      postalCode: postalCode,
    );
    addressRows.insert(0, created);
    return created;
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
    final idx = addressRows.indexWhere((a) => a.id == id);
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
      addressRows[idx] = updated;
    } else {
      addressRows.insert(0, updated);
    }
    return updated;
  }

  @override
  Future<void> deleteAddress(String id) async {
    addressRows.removeWhere((a) => a.id == id);
  }

  @override
  Future<List<CustomerBooking>> bookings() async {
    if (nextBookingsLoadError != null) {
      final err = nextBookingsLoadError!;
      nextBookingsLoadError = null;
      throw err;
    }
    return List.of(bookingRows);
  }

  @override
  Future<CustomerBooking> bookingById(String id) async =>
      bookingRows.firstWhere((b) => b.id == id);

  @override
  Future<CustomerBooking> createBooking({
    required ServiceItem service,
    required CustomerAddress address,
    required DateTime scheduledAt,
    String? instructions,
    required String idempotencyKey,
    String? coupon,
  }) async {
    createBookingCalls++;
    receivedIdempotencyKeys.add(idempotencyKey);
    if (createBookingDelay > Duration.zero) {
      await Future<void>.delayed(createBookingDelay);
    }
    if (nextBookingError != null) {
      final err = nextBookingError!;
      nextBookingError = null;
      throw err;
    }
    final existing = bookingRows
        .where((b) => b.idempotencyKey == idempotencyKey)
        .firstOrNull;
    if (existing != null) return existing;

    final subtotal = service.basePriceAmount;
    final tax =
        ((subtotal * service.taxRate / 100) * 100).roundToDouble() / 100;
    final total = ((subtotal + tax) * 100).roundToDouble() / 100;
    final created = CustomerBooking(
      'bk-${bookingRows.length + 1}',
      service.name,
      scheduledAt.toLocal().toString(),
      total.round(),
      'Upcoming',
      scheduledAt: scheduledAt,
      address: address,
      subtotal: subtotal.round(),
      tax: tax.round(),
      exactSubtotal: subtotal,
      exactTax: tax,
      exactTotal: total,
      idempotencyKey: idempotencyKey,
      serviceId: service.id,
      instructions: instructions,
      rawStatus: 'PENDING',
      invoiceNumber: 'INV-100${bookingRows.length + 1}',
    );
    bookingRows.insert(0, created);

    if (failNextCreateBookingWithLostResponse) {
      failNextCreateBookingWithLostResponse = false;
      throw const ApiException('Connection closed while reading response');
    }
    return created;
  }

  @override
  Future<List<SupportTicket>> tickets() async => const [];

  @override
  Future<SupportTicket> createTicket({
    required String subject,
    required String description,
    String priority = 'NORMAL',
    String? bookingId,
  }) async => SupportTicket('ticket-1', subject, 'Open');
}

class _StubAdminRepo extends MockAdminRepository {
  @override
  Future<List<AdminJob>> jobs() async => [
    AdminJob(
      'job-unassigned-1',
      'Riya Sen',
      'AC deep service',
      'Unassigned',
      'Pending',
      943,
      bookingId: 'bk-1',
      postalCode: '560001',
      locality: 'Bengaluru, Karnataka',
      scheduledAt: DateTime.now().add(const Duration(days: 1)),
      requiredSkills: const ['AC Technician'],
    ),
  ];

  @override
  Future<List<StaffMember>> staff() async => const [];
}

Widget _wrapRouter(Widget child) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => child),
      GoRoute(
        path: '/customer',
        builder: (_, state) => Scaffold(
          body: Text('CustomerHome:${state.uri.queryParameters['tab'] ?? '0'}'),
        ),
      ),
      GoRoute(
        path: '/customer/booking',
        builder: (_, state) => Scaffold(
          body: Text(
            'BookingRoute:${state.uri.queryParameters['serviceId'] ?? ''}',
          ),
        ),
      ),
      GoRoute(
        path: '/customer/details',
        builder: (_, state) =>
            RealBookingDetailsView(booking: state.extra as CustomerBooking?),
      ),
    ],
  );
  return MaterialApp.router(routerConfig: router);
}

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({
      TokenStore.accessKey: 'access-token',
      TokenStore.refreshKey: 'refresh-token',
    });
    await sl.reset();
    customerBookingsVersion.value = 0;
    customerSelectedAddressId.value = null;
  });

  test(
    'ApiCustomerRepository paginates catalog, parses validation errors, recovers lost booking response, and formats local times',
    () async {
      const storage = FlutterSecureStorage();
      final tokens = TokenStore(storage);
      final dio = Dio();
      final api = ApiClient(dio, tokens);
      final repo = ApiCustomerRepository(api);

      var createPosts = 0;
      String? sentIdempotencyKey;
      String? sentScheduledAt;
      var bookingSavedOnServer = false;

      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/service-categories') {
              final page = options.queryParameters['page'] ?? 1;
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'data': page == 1
                        ? [
                            {'id': 'c1', 'name': 'AC & HVAC'},
                            {'id': 'c2', 'name': 'Plumbing'},
                          ]
                        : [
                            {'id': 'c3', 'name': 'Electrical'},
                          ],
                    'meta': {'page': page, 'limit': 100, 'total': 3},
                  },
                ),
              );
            }
            if (options.path == '/services') {
              final page = options.queryParameters['page'] ?? 1;
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'data': page == 1
                        ? [
                            {
                              'id': 'svc-1',
                              'categoryId': 'c1',
                              'name': 'AC deep service',
                              'basePrice': '799.00',
                              'taxRate': '18.00',
                              'durationMinutes': 60,
                              'category': {'id': 'c1', 'name': 'AC & HVAC'},
                              'coverage': [
                                {
                                  'active': true,
                                  'serviceArea': {
                                    'active': true,
                                    'postalCodes': ['560001'],
                                  },
                                },
                              ],
                            },
                          ]
                        : [
                            {
                              'id': 'svc-2',
                              'categoryId': 'c2',
                              'name': 'Tap repair',
                              'basePrice': '499.00',
                              'taxRate': '0.00',
                              'durationMinutes': 45,
                              'category': {'id': 'c2', 'name': 'Plumbing'},
                              'coverage': [],
                            },
                          ],
                    'meta': {'page': page, 'limit': 100, 'total': 2},
                  },
                ),
              );
            }
            if (options.path == '/customer/addresses' &&
                options.method == 'POST') {
              return handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: Response(
                    requestOptions: options,
                    statusCode: 422,
                    data: {
                      'error': {
                        'code': 'VALIDATION_ERROR',
                        'message': 'Invalid request',
                        'details': {
                          'fieldErrors': {
                            'postalCode': ['Postal code must be 6 digits'],
                          },
                        },
                      },
                    },
                  ),
                ),
              );
            }
            if (options.path == '/bookings' && options.method == 'POST') {
              createPosts++;
              sentIdempotencyKey =
                  options.headers['Idempotency-Key'] as String?;
              final body = options.data as Map<String, dynamic>;
              sentScheduledAt = body['scheduledAt'] as String?;
              bookingSavedOnServer = true;
              // Simulate lost HTTP response on first submit
              return handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.receiveTimeout,
                ),
              );
            }
            if (options.path == '/bookings' && options.method == 'GET') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'data': bookingSavedOnServer
                        ? [
                            {
                              'id': 'bk-server-1',
                              'serviceId': 'svc-1',
                              'status': 'PENDING',
                              'scheduledAt': sentScheduledAt,
                              'idempotencyKey': sentIdempotencyKey,
                              'estimatedPrice': '942.82',
                              'service': {
                                'id': 'svc-1',
                                'name': 'AC deep service',
                              },
                              'invoice': {
                                'number': 'INV-9001',
                                'subtotal': '799.00',
                                'tax': '143.82',
                                'total': '942.82',
                              },
                            },
                          ]
                        : [],
                  },
                ),
              );
            }
            return handler.next(options);
          },
        ),
      );

      final categories = await repo.categories();
      expect(categories.map((c) => c.id), ['c1', 'c2', 'c3']);

      final services = await repo.services();
      expect(services, hasLength(2));
      expect(services.first.supportedPostalCodes, ['560001']);
      expect(services.first.supportsPostalCode('560001'), isTrue);
      expect(services.first.supportsPostalCode('999999'), isFalse);
      expect(services.last.supportedPostalCodes, isNull);

      await expectLater(
        repo.createAddress(
          label: 'Home',
          line1: '12 Main St',
          city: 'Bengaluru',
          state: 'KA',
          postalCode: 'bad',
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('Postal code must be 6 digits'),
          ),
        ),
      );

      final localTime = DateTime(2026, 12, 20, 10, 30);
      final recovered = await repo.createBooking(
        service: services.first,
        address: const CustomerAddress(
          id: 'addr-1',
          label: 'Home',
          line1: '12 MG Road',
          city: 'Bengaluru',
          state: 'KA',
          postalCode: '560001',
        ),
        scheduledAt: localTime,
        idempotencyKey: 'booking-recover-key-001',
      );
      expect(createPosts, 1);
      expect(sentScheduledAt, endsWith('Z'));
      expect(recovered.id, 'bk-server-1');
      expect(recovered.totalAmount, closeTo(942.82, 0.001));
      expect(recovered.taxAmount, closeTo(143.82, 0.001));
      expect(recovered.scheduledAt?.toLocal(), localTime);
    },
  );

  test(
    'ApiTechnicianRepository displays scheduled times in local timezone',
    () async {
      const storage = FlutterSecureStorage();
      final tokens = TokenStore(storage);
      final dio = Dio();
      final api = ApiClient(dio, tokens);
      final repo = ApiTechnicianRepository(api);
      final localTarget = DateTime(2026, 12, 25, 14, 15);
      final utcString = localTarget.toUtc().toIso8601String();

      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'data': [
                  {
                    'id': 'job-1',
                    'scheduledAt': utcString,
                    'estimatedPrice': 942.82,
                    'service': {
                      'name': 'AC deep service',
                      'category': 'AC & HVAC',
                    },
                    'area': {'city': 'Bengaluru', 'postalCode': '560001'},
                  },
                ],
              },
            ),
          ),
        ),
      );

      final opps = await repo.opportunities();
      expect(opps, hasLength(1));
      final expectedClock =
          '${localTarget.hour.toString().padLeft(2, '0')}:${localTarget.minute.toString().padLeft(2, '0')}';
      expect(opps.first.scheduledAt, contains(expectedClock));
    },
  );

  testWidgets(
    'RealBookingPage handles out-of-area PIN, lost response retry without duplicates, and preserves entered details',
    (tester) async {
      final repo = _InMemoryCustomerApi();
      sl.registerSingleton<CustomerRepository>(repo);

      await tester.pumpWidget(
        _wrapRouter(
          const RealBookingPage(
            initialService: '11111111-1111-4111-8111-111111111111',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Opens directly at Step 1 (Address) using real service ID
      expect(find.text('Service address'), findsOneWidget);
      expect(find.textContaining('FIELD20'), findsNothing);

      // Selecting out-of-area PIN surfaces clear unsupported message and disables Continue
      await tester.tap(find.text('Parents'));
      await tester.pumpAndSettle();
      expect(find.textContaining('not available at PIN 570001'), findsWidgets);

      // Select covered PIN and continue to schedule
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Appointment time'), findsOneWidget);
      // Does not claim slot is guaranteed
      expect(find.textContaining('guaranteed'), findsNothing);
      // Select first quick local time slot and enter instructions
      await tester.tap(find.byType(ChoiceChip).first);
      await tester.enterText(find.byType(TextField), 'Gate code 4412');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Review booking shows server pricing & tax breakdown and no coupons
      expect(find.text('Review booking'), findsOneWidget);
      expect(find.text('Service price: ₹799'), findsOneWidget);
      expect(find.textContaining('143.82'), findsOneWidget);
      expect(find.textContaining('942.82'), findsOneWidget);
      expect(find.text('Gate code 4412'), findsOneWidget);

      // Simulate response loss where server created booking but phone did not receive response
      repo.failNextCreateBookingWithLostResponse = true;
      await tester.tap(find.text('Confirm booking'));
      await tester.pumpAndSettle();

      // Error surfaced while preserving entered details; user retries with same idempotency key
      expect(find.textContaining('Connection closed'), findsOneWidget);
      expect(find.text('Gate code 4412'), findsOneWidget);

      await tester.tap(find.text('Confirm booking'));
      await tester.pumpAndSettle();

      expect(find.text('Your booking is confirmed'), findsOneWidget);
      expect(find.text('Booking ID: bk-1'), findsOneWidget);
      expect(find.text('AC deep service'), findsOneWidget);
      expect(find.textContaining('Total: ₹942.82'), findsOneWidget);
      // Retry sent exact same idempotency key and created only 1 booking
      expect(repo.createBookingCalls, 2);
      expect(repo.receivedIdempotencyKeys.toSet(), hasLength(1));
      expect(repo.bookingRows, hasLength(1));
    },
  );

  testWidgets(
    'RealBookingPage handles server 422 SERVICE_AREA_UNAVAILABLE and preserves details on Add Address error',
    (tester) async {
      final repo = _InMemoryCustomerApi();
      sl.registerSingleton<CustomerRepository>(repo);

      // Tap repair has no client-side coverage list so server enforces PIN
      await tester.pumpWidget(
        _wrapRouter(
          const RealBookingPage(
            initialService: '22222222-2222-4222-8222-222222222222',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Add address dialog preserves fields on recoverable server error
      repo.failNextCreateAddress = true;
      await tester.tap(find.text('Add new address'));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(fields.at(1), '42 Brigade Road');
      await tester.enterText(fields.at(3), 'Bengaluru');
      await tester.enterText(fields.at(4), 'Karnataka');
      await tester.enterText(fields.at(5), '560025');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Address validation failed'), findsOneWidget);
      expect(find.text('42 Brigade Road'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('560025'), findsWidgets);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ChoiceChip).first);
      await tester.enterText(find.byType(TextField), 'Call on arrival');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      repo.nextBookingError = const ApiException(
        'This service is not available at the selected address',
        code: 'SERVICE_AREA_UNAVAILABLE',
        status: 422,
      );
      await tester.tap(find.text('Confirm booking'));
      await tester.pumpAndSettle();
      expect(find.textContaining('PIN 560025'), findsWidgets);
      expect(find.text('Change address'), findsOneWidget);
      expect(find.text('Call on arrival'), findsOneWidget);
    },
  );

  testWidgets(
    'RealBookingHistoryPanel shows empty, retry, session-expired, and persisted booking after restart',
    (tester) async {
      final repo = _InMemoryCustomerApi();
      sl.registerSingleton<CustomerRepository>(repo);

      // 1) Empty state
      await tester.pumpWidget(
        _wrapRouter(const Scaffold(body: RealBookingHistoryPanel())),
      );
      await tester.pumpAndSettle();
      expect(find.text('No bookings yet.'), findsOneWidget);

      // 2) Session expired 401 state
      repo.nextBookingsLoadError = const ApiException(
        'Session expired',
        status: 401,
      );
      customerBookingsVersion.value++;
      await tester.pumpAndSettle();
      expect(
        find.text('Your session expired. Please sign in again.'),
        findsOneWidget,
      );
      expect(find.text('Sign in again'), findsOneWidget);

      // 3) Server saves booking -> persists across widget recreation (app restart)
      await repo.createBooking(
        service: repo.serviceRows.first,
        address: repo.addressRows.first,
        scheduledAt: DateTime(2026, 12, 22, 11, 0),
        idempotencyKey: 'booking-restart-key-1',
      );
      await tester.pumpWidget(
        _wrapRouter(
          const Scaffold(
            body: RealBookingHistoryPanel(key: ValueKey('restarted-history')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('AC deep service'), findsOneWidget);
      expect(find.textContaining('bk-1'), findsOneWidget);
      expect(find.textContaining('₹942.82'), findsOneWidget);

      // Tap booking opens BookingDetailsPage with server invoice breakdown
      await tester.tap(find.text('AC deep service'));
      await tester.pumpAndSettle();
      expect(find.text('Booking details'), findsOneWidget);
      expect(find.text('Booking ID: bk-1'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('₹799'), 200);
      expect(find.text('₹799'), findsOneWidget);
      expect(find.text('₹143.82'), findsOneWidget);
      expect(find.text('₹942.82'), findsOneWidget);
    },
  );

  testWidgets(
    'AdminHome and AdminJobsTab identify unassigned bookings clearly',
    (tester) async {
      sl.registerSingleton<AdminRepository>(_StubAdminRepo());

      await tester.pumpWidget(
        MaterialApp(
          home: MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) =>
                    AdminDashboardBloc(sl<AdminRepository>())..load(),
              ),
              BlocProvider(
                create: (_) =>
                    JobManagementBloc(sl<AdminRepository>())
                      ..add(AdminJobsLoaded()),
              ),
            ],
            child: const Scaffold(body: AdminHome()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Pending assignments'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Pending assignments'), findsOneWidget);
      expect(find.text('1 unassigned'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('AC deep service'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('AC deep service'), findsOneWidget);
      expect(find.textContaining('Technician: Unassigned'), findsOneWidget);
      expect(find.textContaining('PIN 560001'), findsOneWidget);
    },
  );

  testWidgets(
    'RealBookingPage prevents duplicate submission on double-tap and handles past appointment 422',
    (tester) async {
      final repo = _InMemoryCustomerApi();
      sl.registerSingleton<CustomerRepository>(repo);

      await tester.pumpWidget(
        _wrapRouter(
          const RealBookingPage(
            initialService: '11111111-1111-4111-8111-111111111111',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ChoiceChip).first);
      await tester.enterText(find.byType(TextField), 'Double tap test');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Server rejects past appointment -> preserves address & instructions and offers Change time
      repo.nextBookingError = const ApiException(
        'Booking time must be in the future',
        code: 'INVALID_SCHEDULE',
        status: 422,
      );
      await tester.tap(find.text('Confirm booking'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Booking time must be in the future'),
        findsOneWidget,
      );
      expect(find.text('Change time'), findsOneWidget);
      expect(find.text('Double tap test'), findsOneWidget);

      // Double-tap Confirm booking rapidly while in flight -> only 1 createBooking call fires
      repo.createBookingDelay = const Duration(milliseconds: 40);
      await tester.tap(find.text('Confirm booking'));
      await tester.tap(find.text('Confirm booking'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('Your booking is confirmed'), findsOneWidget);
      expect(repo.createBookingCalls, 2); // 1 rejected 422 + 1 confirmed
      expect(repo.bookingRows, hasLength(1));
    },
  );

  testWidgets(
    'RealCustomerHomeTab renders API catalog without demo promises and opens service by real ID',
    (tester) async {
      final repo = _InMemoryCustomerApi();
      sl.registerSingleton<CustomerRepository>(repo);

      await tester.pumpWidget(
        _wrapRouter(
          BlocProvider(
            create: (_) => CustomerDashboardBloc(repo)..add(DashboardLoaded()),
            child: Scaffold(
              body: RealCustomerHomeTab(
                onShowServices: () {},
                onShowBookings: () {},
                onShowAssistant: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Riya Sen'), findsOneWidget);
      expect(find.text('Alex Morgan'), findsNothing);
      expect(find.textContaining('FIELD20'), findsNothing);
      expect(find.textContaining('20% off'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('AC deep service'),
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.ensureVisible(find.text('AC deep service'));
      await tester.pumpAndSettle();
      expect(find.text('AC deep service'), findsOneWidget);

      await tester.tap(find.text('AC deep service'));
      await tester.pumpAndSettle();
      expect(
        find.text('BookingRoute:11111111-1111-4111-8111-111111111111'),
        findsOneWidget,
      );
    },
  );

  test('ServiceListingBloc paginates services page by page', () async {
    final repo = _InMemoryCustomerApi();
    final bloc = ServiceListingBloc(repo);

    final firstPage = bloc.stream.firstWhere(
      (s) => !s.loading && s.all.length == 1,
    );
    bloc.add(const ServicesLoaded(limit: 1));
    final state1 = await firstPage;
    expect(state1.hasMore, isTrue);

    final secondPage = bloc.stream.firstWhere(
      (s) => !s.loadingMore && s.all.length == 2,
    );
    bloc.add(ServicesNextPageLoaded());
    final state2 = await secondPage;
    expect(state2.hasMore, isFalse);
    await bloc.close();
  });

  testWidgets('CategoryDetailsPage opens real service ID in real mode', (
    tester,
  ) async {
    if (ApiConfig.useMocks) return;
    final repo = _InMemoryCustomerApi();
    sl.registerSingleton<CustomerRepository>(repo);

    await tester.pumpWidget(
      _wrapRouter(
        CategoryDetailsPage(
          slug: 'cat-ac',
          initialCategory: repo.categoryRows.first,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('AC deep service'), findsOneWidget);
    await tester.tap(find.text('AC deep service'));
    await tester.pumpAndSettle();
    expect(
      find.text('BookingRoute:11111111-1111-4111-8111-111111111111'),
      findsOneWidget,
    );
  });

  testWidgets(
    'NearbyOpportunities lets eligible technician claim job and find it after reload',
    (tester) async {
      final techRepo = _StubTechnicianRepo();
      sl.registerSingleton<TechnicianRepository>(techRepo);

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) =>
                TechnicianJobsBloc(techRepo)..add(TechnicianJobsLoaded()),
            child: Scaffold(
              body: SingleChildScrollView(
                child: NearbyOpportunities(resolveLocation: () async => null),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AC deep service'), findsOneWidget);
      expect(find.textContaining('PIN 560001'), findsOneWidget);
      expect(find.text('20 Dec 2026 · 10:30 AM'), findsOneWidget);

      await tester.tap(find.text('Accept job'));
      await tester.pumpAndSettle();
      expect(techRepo.claimedIds, ['job-opp-1']);

      // Simulate technician reopening app: jobs() still returns claimed job.
      expect(
        (await techRepo.jobs()).map((j) => j.id).toList(),
        contains('job-opp-1'),
      );
    },
  );

  test(
    'ServiceItem supports range pricing labels and budget overlap filtering',
    () {
      const rangeService = ServiceItem(
        'srv-range',
        'Leak inspection & repair',
        'Plumbing',
        499,
        4.8,
        45,
        0xe4ca,
        exactBasePrice: 499,
        pricingType: 'RANGE',
        maxPriceAmount: 899,
        taxRate: 18,
      );
      expect(rangeService.isRangePricing, isTrue);
      expect(rangeService.priceLabel, '₹499 – ₹899');
      expect(rangeService.matchesBudgetFilter('Under ₹500'), isTrue);
      expect(rangeService.matchesBudgetFilter('₹500–₹1000'), isTrue);
      expect(rangeService.matchesBudgetFilter('₹1000+'), isFalse);
      expect(rangeService.matchesBudgetFilter('Price range'), isTrue);
      expect(rangeService.matchesBudgetFilter('Fixed price'), isFalse);
    },
  );

  test(
    'ApiCustomerRepository parses RANGE pricing and ApiAdminRepository creates/updates services, categories and PIN areas',
    () async {
      const storage = FlutterSecureStorage();
      final tokens = TokenStore(storage);
      final dio = Dio();
      final api = ApiClient(dio, tokens);
      final customerRepo = ApiCustomerRepository(api);
      final adminRepo = ApiAdminRepository(api);
      Map<String, dynamic>? lastAdminServicePayload;
      String? lastMethod;

      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/services') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'data': [
                      {
                        'id': 'srv-range-1',
                        'name': 'Pipe repair',
                        'pricingType': 'RANGE',
                        'basePrice': '499.00',
                        'maxPrice': '899.00',
                        'taxRate': '18.00',
                        'durationMinutes': 45,
                        'category': {'id': 'cat-pl', 'name': 'Plumbing'},
                      },
                    ],
                    'meta': {'page': 1, 'limit': 20, 'total': 1},
                  },
                ),
              );
            }
            if (options.path == '/admin/services' && options.method == 'GET') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'data': [
                      {
                        'id': 'srv-range-1',
                        'name': 'Pipe repair',
                        'description': 'Inspect tap and pipe leaks thoroughly',
                        'pricingType': 'RANGE',
                        'basePrice': '499.00',
                        'maxPrice': '899.00',
                        'taxRate': '18.00',
                        'durationMinutes': 45,
                        'active': true,
                        'category': {'id': 'cat-pl', 'name': 'Plumbing'},
                        'requiredSkills': ['Plumber'],
                        'coverage': [
                          {'serviceAreaId': 'area-1'},
                        ],
                      },
                    ],
                  },
                ),
              );
            }
            if (options.path.startsWith('/admin/services')) {
              lastMethod = options.method;
              lastAdminServicePayload = Map<String, dynamic>.from(
                options.data as Map<String, dynamic>,
              );
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: options.method == 'POST' ? 201 : 200,
                  data: {
                    'data': {'id': 'srv-range-1'},
                  },
                ),
              );
            }
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'data': const []},
              ),
            );
          },
        ),
      );

      final customerServices = await customerRepo.services();
      expect(customerServices.first.isRangePricing, isTrue);
      expect(customerServices.first.priceLabel, '₹499 – ₹899');

      final adminRecords = await adminRepo.records('services');
      expect(
        adminRecords.first.subtitle,
        'Plumbing · ₹499 – ₹899 · 18% tax · 45 min',
      );

      await adminRepo.saveService(
        categoryId: 'cat-pl',
        name: 'Pipe repair',
        description: 'Inspect tap and pipe leaks thoroughly',
        pricingType: 'RANGE',
        basePrice: 499,
        maxPrice: 899,
        durationMinutes: 45,
        taxRate: 18,
        requiredSkills: const ['Plumber'],
        serviceAreaIds: const ['area-1'],
      );
      expect(lastMethod, 'POST');
      expect(lastAdminServicePayload?['pricingType'], 'RANGE');
      expect(lastAdminServicePayload?['maxPrice'], 899);

      await adminRepo.saveService(
        id: 'srv-range-1',
        categoryId: 'cat-pl',
        name: 'Pipe repair',
        description: 'Inspect tap and pipe leaks thoroughly',
        pricingType: 'FIXED',
        basePrice: 699,
        durationMinutes: 45,
        taxRate: 18,
      );
      expect(lastMethod, 'PATCH');
      expect(lastAdminServicePayload?['pricingType'], 'FIXED');
      expect(lastAdminServicePayload?['maxPrice'], isNull);
    },
  );

  testWidgets(
    'AdminManagementPage lets admin configure fixed and range service pricing and PIN areas',
    (tester) async {
      final adminRepo = MockAdminRepository();
      sl.registerSingleton<AdminRepository>(adminRepo);

      await tester.pumpWidget(
        _wrapRouter(const AdminManagementPage('services')),
      );
      await tester.pumpAndSettle();
      expect(find.text('AC deep service'), findsOneWidget);
      expect(find.textContaining('₹499 – ₹899'), findsOneWidget);

      await tester.tap(find.byTooltip('Add'));
      await tester.pumpAndSettle();
      expect(find.text('Add service & pricing'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Service name'),
        'Compressor overhaul',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Scope & description'),
        'Full compressor diagnostic, valve replacement and pressure check.',
      );
      await tester.tap(find.text('Price range'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Min price (₹)'),
        '1200',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Max price (₹)'),
        '2500',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Customer view: ₹1200 – ₹2500 + 18% tax · 60 min'),
        findsOneWidget,
      );

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Compressor overhaul'), findsOneWidget);
      expect(find.textContaining('₹1200 – ₹2500'), findsWidgets);

      // Tap service -> Edit price & details
      await tester.tap(find.text('Compressor overhaul'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit price & details'));
      await tester.pumpAndSettle();
      expect(find.text('Edit service & pricing'), findsOneWidget);
      await tester.ensureVisible(find.text('Fixed price'));
      await tester.tap(find.text('Fixed price'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Price (₹)'),
        '1500',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Home maintenance · ₹1500'), findsOneWidget);
    },
  );

  testWidgets(
    'AdminManagementPage and AdminTeamTab control categories, PIN areas, and technician skills',
    (tester) async {
      final adminRepo = MockAdminRepository();
      sl.registerSingleton<AdminRepository>(adminRepo);

      await tester.pumpWidget(
        _wrapRouter(const AdminManagementPage('service-categories')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add'));
      await tester.pumpAndSettle();
      expect(find.text('Add service category'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Category name'),
        'Smart home',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Smart home'), findsOneWidget);

      await tester.pumpWidget(
        _wrapRouter(const AdminManagementPage('service-areas')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add'));
      await tester.pumpAndSettle();
      expect(find.text('Add service area'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Zone or city name'),
        'South Delhi',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'PIN codes (comma-separated)'),
        '110016, 110017',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('South Delhi'), findsOneWidget);

      await tester.pumpWidget(
        _wrapRouter(
          BlocProvider(
            create: (_) => TechnicianManagementBloc(adminRepo),
            child: const Scaffold(body: AdminTeamTab()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rahul Sharma'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit skills & service areas'));
      await tester.pumpAndSettle();
      expect(find.text('Configure Rahul Sharma'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Skills (comma-separated)'),
        'AC Technician, Electrical',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('AC Technician, Electrical'), findsOneWidget);
    },
  );

  testWidgets(
    'Customer can edit saved address and Admin can cancel job from details',
    (tester) async {
      final repo = _InMemoryCustomerApi();
      sl.registerSingleton<CustomerRepository>(repo);

      await tester.pumpWidget(
        _wrapRouter(
          RealBookingPage(initialServiceItem: repo.serviceRows.first),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit address').first);
      await tester.pumpAndSettle();
      expect(find.text('Edit service address'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, '6-digit PIN code'),
        '560001',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('PIN 560001'), findsWidgets);

      await sl.reset();
      final adminRepo = MockAdminRepository();
      sl.registerSingleton<AdminRepository>(adminRepo);
      await tester.pumpWidget(
        _wrapRouter(
          MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) =>
                    JobManagementBloc(adminRepo)..add(AdminJobsLoaded()),
              ),
              BlocProvider(
                create: (_) => AdminDashboardBloc(adminRepo)..load(),
              ),
            ],
            child: const Scaffold(body: AdminJobsTab()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Details').first);
      await tester.pumpAndSettle();
      expect(find.text('Reschedule'), findsOneWidget);
      await tester.tap(find.text('Cancel job'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Reason (at least 5 characters)'),
        'Customer postponed visit',
      );
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.text('Cancelled'), findsWidgets);
    },
  );

  test(
    'MockAdminRepository service pricing changes sync live to DemoCatalogStore and MockCustomerRepository',
    () async {
      final adminRepo = MockAdminRepository();
      final customerRepo = MockCustomerRepository();
      await adminRepo.saveService(
        categoryId: 'CAT-EL',
        name: 'Smart switch retrofit',
        description: 'Install smart modular switchboard',
        pricingType: 'RANGE',
        basePrice: 899,
        maxPrice: 1799,
        durationMinutes: 60,
        taxRate: 18,
      );
      final services = await customerRepo.services();
      final match = services
          .where((s) => s.name == 'Smart switch retrofit')
          .first;
      expect(match.priceLabel, '₹899 – ₹1799');
    },
  );
}

class _StubTechnicianRepo extends MockTechnicianRepository {
  final List<String> claimedIds = [];
  bool claimed = false;

  @override
  Future<List<TechnicianOpportunity>> opportunities({
    double? latitude,
    double? longitude,
  }) async => claimed
      ? const []
      : const [
          TechnicianOpportunity(
            id: 'job-opp-1',
            service: 'AC deep service',
            category: 'AC & HVAC',
            locality: 'Bengaluru · PIN 560001',
            scheduledAt: '20 Dec 2026 · 10:30 AM',
            estimatedPrice: 942.82,
          ),
        ];

  @override
  Future<void> claimOpportunity(String id) async {
    claimedIds.add(id);
    claimed = true;
  }

  @override
  Future<List<TechnicianJob>> jobs() async => claimed
      ? const [
          TechnicianJob(
            'job-opp-1',
            'Riya Sen',
            'AC deep service',
            '12 MG Road, Bengaluru · PIN 560001',
            '20 Dec 2026 · 10:30 AM',
            'Pending',
            'Normal',
          ),
        ]
      : const [];
}
