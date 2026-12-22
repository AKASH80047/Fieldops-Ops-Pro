import 'package:field_ops_pro/app/dependency_injection.dart';
import 'package:field_ops_pro/core/support/complaints_store.dart';
import 'package:field_ops_pro/features/admin/presentation/admin_blocs.dart';
import 'package:field_ops_pro/features/admin/data/admin_repository.dart';
import 'package:field_ops_pro/features/customer/data/customer_repository.dart';
import 'package:field_ops_pro/features/customer/domain/customer_models.dart';
import 'package:field_ops_pro/features/customer/presentation/customer_pages.dart';
import 'package:field_ops_pro/features/technician/presentation/technician_blocs.dart';
import 'package:field_ops_pro/features/technician/data/technician_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    await sl.reset();
    configureDependencies();
    customerAssignedTechnicianName.value = null;
  });

  tearDown(() async {
    customerAssignedTechnicianName.value = null;
    await sl.reset();
  });

  test('End-to-end QA: Customer booking -> Admin assign -> Technician execution -> Complaints', () async {
    final customerRepo = sl<CustomerRepository>() as MockCustomerRepository;
    final adminRepo = sl<AdminRepository>() as MockAdminRepository;
    final techRepo = sl<TechnicianRepository>() as MockTechnicianRepository;

    final adminBloc = JobManagementBloc(adminRepo);
    final techBloc = TechnicianJobsBloc(techRepo);
    addTearDown(adminBloc.close);
    addTearDown(techBloc.close);

    // 1. CUSTOMER ROLE: Create a new booking in Sector 62, Noida
    final services = await customerRepo.services();
    final acService = services.first;
    final booking = await customerRepo.createBooking(
      service: acService,
      address: const CustomerAddress(
        id: 'addr-noida',
        label: 'Home',
        line1: 'Sector 62',
        city: 'Noida',
        state: 'UP',
        postalCode: '201309',
      ),
      scheduledAt: DateTime.now().add(const Duration(days: 1)),
      idempotencyKey: 'qa-key-1',
    );
    expect(booking.service, acService.name);
    expect(booking.status, 'Upcoming');

    // UI also registers the job into MockAdminRepository for Admin dispatch
    adminRepo.createDemoJob(
      'Alex Morgan',
      acService.name,
      acService.price,
      locality: 'Sector 62, Noida',
    );
    expect(customerAssignedTechnicianName.value, isNull);

    // Technician must NOT see the unassigned Pending job yet
    techBloc.add(TechnicianJobsLoaded());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      techBloc.state.visible.any(
        (j) => j.service == acService.name && j.address == 'Sector 62, Noida',
      ),
      isFalse,
    );

    // 2. ADMIN ROLE: Load jobs, see the new Pending/Unassigned job, and assign Rahul Sharma
    adminBloc.add(AdminJobsLoaded());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final createdAdminJob = adminBloc.state.all.firstWhere(
      (j) => j.service == acService.name && j.locality == 'Sector 62, Noida',
    );
    expect(createdAdminJob.technician, 'Unassigned');
    expect(createdAdminJob.status, 'Pending');

    adminBloc.add(AdminJobAssigned(createdAdminJob.id, 'T-21'));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final assignedAdminJob = adminBloc.state.all.firstWhere(
      (j) => j.id == createdAdminJob.id,
    );
    expect(assignedAdminJob.technician, 'Rahul Sharma');
    expect(assignedAdminJob.status, 'Upcoming');
    expect(customerAssignedTechnicianName.value, 'Rahul Sharma');

    // 3. TECHNICIAN ROLE: Assigned job now appears in Technician's Upcoming queue
    techBloc.add(TechnicianJobsLoaded());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final techJob = techBloc.state.visible.firstWhere(
      (j) => j.id == createdAdminJob.id,
    );
    expect(techJob.customer, 'Alex Morgan');
    expect(techJob.service, acService.name);
    expect(techJob.address, 'Sector 62, Noida');
    expect(techJob.status, 'Upcoming');

    // Technician starts and completes the job
    techBloc.add(TechnicianJobStatusChanged(techJob.id, 'In progress'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      techBloc.state.visible.firstWhere((j) => j.id == techJob.id).status,
      'In progress',
    );

    techBloc.add(TechnicianJobStatusChanged(techJob.id, 'Completed'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      techBloc.state.visible.firstWhere((j) => j.id == techJob.id).status,
      'Completed',
    );

    // 4. HELP & COMPLAINTS ACROSS ALL 3 ROLES
    final customerTicket = ComplaintsStore.instance.addTicket(
      raisedById: 'demo-customer',
      raisedByName: 'Alex Morgan',
      raisedByRole: 'customer',
      contactPhone: '+91 98765 00001',
      contactEmail: 'alex@fieldops.io',
      bookingId: createdAdminJob.id,
      category: 'Service quality issue',
      description: 'AC cooling check was incomplete.',
    );
    final techTicket = ComplaintsStore.instance.addTicket(
      raisedById: 'TECH-DEMO',
      raisedByName: 'Rahul Sharma',
      raisedByRole: 'technician',
      contactPhone: '+91 98765 43210',
      contactEmail: 'rahul@fieldops.io',
      bookingId: createdAdminJob.id,
      category: 'Customer not responding / wrong address',
      description: 'Gate pass delayed entry by 20 mins.',
    );

    expect(
      ComplaintsStore.instance.tickets.value.any(
        (t) => t.ticketId == customerTicket.ticketId && t.status == 'Open',
      ),
      isTrue,
    );
    expect(
      ComplaintsStore.instance.tickets.value.any(
        (t) => t.ticketId == techTicket.ticketId && t.status == 'Open',
      ),
      isTrue,
    );

    ComplaintsStore.instance.updateTicket(
      customerTicket.ticketId,
      status: 'Resolved',
      adminRemark: 'Re-inspection scheduled free of cost.',
    );
    final resolvedTicket = ComplaintsStore.instance.tickets.value.firstWhere(
      (t) => t.ticketId == customerTicket.ticketId,
    );
    expect(resolvedTicket.status, 'Resolved');
    expect(
      resolvedTicket.adminRemark,
      'Re-inspection scheduled free of cost.',
    );
  });
}
