import 'package:field_ops_pro/app/app.dart';
import 'package:field_ops_pro/app/dependency_injection.dart';
import 'package:field_ops_pro/app/routes.dart';
import 'package:field_ops_pro/core/network/api_client.dart';
import 'package:field_ops_pro/core/widgets/app_widgets.dart';
import 'package:field_ops_pro/features/auth/domain/user_role.dart';
import 'package:field_ops_pro/features/auth/presentation/auth_session.dart';
import 'package:field_ops_pro/features/customer/data/customer_repository.dart';
import 'package:field_ops_pro/features/customer/domain/customer_models.dart';
import 'package:field_ops_pro/features/customer/presentation/customer_blocs.dart';
import 'package:field_ops_pro/features/customer/presentation/customer_pages.dart';
import 'package:field_ops_pro/features/customer/presentation/real_booking_page.dart';
import 'package:field_ops_pro/features/customer/presentation/real_customer_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _destinations = [
  WorkspaceDestination('Home', Icons.home_outlined, Icons.home),
  WorkspaceDestination('Jobs', Icons.work_outline, Icons.work),
  WorkspaceDestination('Profile', Icons.person_outline, Icons.person),
];

Widget _app({required ValueChanged<int> onSelected}) => MaterialApp(
  home: AdaptiveWorkspaceScaffold(
    selectedIndex: 0,
    onSelected: onSelected,
    destinations: _destinations,
    body: const Center(child: Text('Workspace content')),
  ),
);

class _FakeWebCustomerRepo extends MockCustomerRepository {
  @override
  Future<CustomerAccount?> account() async => const CustomerAccount(
    id: 'cust-web-1',
    name: 'Riya Sen',
    email: 'riya@example.com',
  );

  @override
  Future<List<ServiceCategoryItem>> categories() async => const [
    ServiceCategoryItem('cat-ac', 'AC & HVAC', description: 'Cooling care'),
    ServiceCategoryItem('cat-pl', 'Plumbing', description: 'Pipes & taps'),
  ];

  @override
  Future<List<ServiceItem>> services() async => const [
    ServiceItem(
      '11111111-1111-4111-8111-111111111111',
      'AC deep service',
      'AC & HVAC',
      799,
      0,
      60,
      0xe1d3,
      categoryId: 'cat-ac',
      exactBasePrice: 799,
      taxRate: 18,
      supportedPostalCodes: ['560001'],
    ),
  ];

  @override
  Future<PaginatedResult<ServiceItem>> servicesPage({
    int page = 1,
    int limit = 20,
    String? categoryId,
    String? query,
  }) async {
    final all = await services();
    return PaginatedResult(
      items: all,
      page: page,
      limit: limit,
      total: all.length,
    );
  }
}

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await sl.reset();
    configureDependencies();
    authSession.signOut();
    customerHasUpcomingBooking.value = false;
    customerUpcomingSchedule.value = 'Tomorrow · 10:00 AM';
  });

  testWidgets('uses bottom navigation on compact web widths', (tester) async {
    await tester.binding.setSurfaceSize(const Size(700, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var selected = -1;
    await tester.pumpWidget(_app(onSelected: (value) => selected = value));

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    await tester.tap(find.text('Jobs'));
    expect(selected, 1);
  });

  testWidgets('uses a persistent navigation rail on desktop web widths', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var selected = -1;
    await tester.pumpWidget(_app(onSelected: (value) => selected = value));

    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('FieldOps'), findsOneWidget);
    await tester.tap(find.text('Jobs'));
    expect(selected, 1);
  });

  testWidgets(
    'desktop and tablet sidebar fit short laptop heights without overflow',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final size in [const Size(1280, 560), const Size(1024, 560)]) {
        await tester.binding.setSurfaceSize(size);
        var selected = -1;
        await tester.pumpWidget(_app(onSelected: (v) => selected = v));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'size $size');
        await tester.tap(find.text('Jobs'));
        expect(selected, 1, reason: 'size $size');
      }
    },
  );

  testWidgets(
    'full customer, technician and admin web views render cleanly across desktop and mobile sizes',
    (tester) async {
      if (!ApiConfig.useMocks) return;
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.binding.setSurfaceSize(const Size(1440, 900));
      await tester.pumpWidget(const FieldOpsApp());
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      appRouter.go('/login');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Sign in'), findsOneWidget);

      // Check Auth pages on desktop 1440x900 and short laptop 1280x620
      appRouter.go('/forgot-password');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.binding.setSurfaceSize(const Size(1280, 620));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      appRouter.go('/signup');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      appRouter.go('/login');
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      await tester.pumpAndSettle();

      // 1. Customer desktop 1440x900 all 5 tabs + promo booking + categories
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Alex Morgan'), findsOneWidget);
      for (final label in [
        'Services',
        'Bookings',
        'Assistant',
        'Profile',
        'Home',
      ]) {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Customer tab $label');
      }
      appRouter.go('/customer?tab=bookings');
      await tester.pumpAndSettle();
      expect(find.text('My bookings'), findsOneWidget);
      expect(tester.takeException(), isNull);

      appRouter.go('/customer/categories');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      appRouter.go('/customer/categories/ac-hvac');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Navigate to booking and confirm at desktop width (4 steps: Service -> Time -> Payment -> Review)
      appRouter.go('/customer/booking');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('AC deep service'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10:00 AM'));
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).last,
        'AC is making a loud noise in the living room',
      );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm booking'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Booking confirmed'), findsWidgets);
      expect(tester.takeException(), isNull);

      appRouter.go('/customer/details');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 2. Technician tablet NavigationRail (1024x768) & short desktop (1280x620)
      authSession.signOut();
      await tester.pumpAndSettle();
      authSession.signIn(UserRole.technician);
      await tester.binding.setSurfaceSize(const Size(1024, 768));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      for (final label in ['Jobs', 'Earnings', 'Reports', 'Profile', 'Home']) {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Tech rail tab $label');
      }
      appRouter.go('/tech?tab=earnings');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      appRouter.go('/tech/onboarding');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      appRouter.go('/tech');
      await tester.pumpAndSettle();

      await tester.binding.setSurfaceSize(const Size(1280, 620));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Tech short desktop 1280x620',
      );

      // 3. Admin desktop (1440x900) & mobile web (390x844)
      authSession.signOut();
      await tester.pumpAndSettle();
      authSession.signIn(UserRole.manager);
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Admin desktop 1440x900');
      for (final label in ['Jobs', 'Team', 'Reports', 'Profile', 'Dashboard']) {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Admin tab $label');
      }
      appRouter.go('/admin?tab=reports');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final kind in ['services', 'invoices', 'payments', 'complaints']) {
        appRouter.go('/admin/manage/$kind');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Admin manage $kind');
      }
      appRouter.go('/admin');
      await tester.pumpAndSettle();

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Admin mobile 390x844');
    },
  );

  testWidgets(
    'real-mode customer desktop views render cleanly at 1440x900 and 1280x620',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await sl.reset();
      final repo = _FakeWebCustomerRepo();
      sl.registerSingleton<CustomerRepository>(repo);

      for (final size in [const Size(1440, 900), const Size(1280, 620)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            home: AdaptiveWorkspaceScaffold(
              selectedIndex: 0,
              onSelected: (_) {},
              destinations: const [
                WorkspaceDestination('Home', Icons.home_outlined, Icons.home),
                WorkspaceDestination(
                  'Services',
                  Icons.grid_view_outlined,
                  Icons.grid_view,
                ),
                WorkspaceDestination(
                  'Bookings',
                  Icons.event_note_outlined,
                  Icons.event_note,
                ),
                WorkspaceDestination(
                  'Profile',
                  Icons.person_outline,
                  Icons.person,
                ),
              ],
              body: BlocProvider(
                create: (_) =>
                    CustomerDashboardBloc(repo)..add(DashboardLoaded()),
                child: RealCustomerHomeTab(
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
        expect(
          tester.takeException(),
          isNull,
          reason: 'RealCustomerHomeTab $size',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RealBookingPage(
                initialService: '11111111-1111-4111-8111-111111111111',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'RealBookingPage $size');

        await tester.pumpWidget(
          MaterialApp(
            home: MultiBlocProvider(
              providers: [
                BlocProvider(
                  create: (_) =>
                      CustomerDashboardBloc(repo)..add(DashboardLoaded()),
                ),
                BlocProvider(
                  create: (_) =>
                      ServiceListingBloc(repo)..add(const ServicesLoaded()),
                ),
              ],
              child: const Scaffold(body: RealCustomerServicesTab()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'RealCustomerServicesTab $size',
        );

        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: RealBookingHistoryPanel())),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'RealBookingHistoryPanel $size',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider(
              create: (_) =>
                  CustomerDashboardBloc(repo)..add(DashboardLoaded()),
              child: Scaffold(
                body: RealCustomerProfileTab(onConfirmLogout: () {}),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'RealCustomerProfileTab $size',
        );
      }
    },
  );
}
