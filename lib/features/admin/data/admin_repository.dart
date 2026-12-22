import 'dart:async';

import '../domain/admin_models.dart';
import '../../../app/dependency_injection.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/rtdb_sync_service.dart';
import '../../customer/domain/customer_models.dart' show formatInr;
import '../../customer/domain/demo_catalog_store.dart';
import '../../customer/presentation/customer_pages.dart'
    show customerAssignedTechnicianName;
import '../../technician/data/technician_repository.dart';
import '../../technician/domain/technician_job.dart';

String _servicePriceSummary({
  required String pricingType,
  required num basePrice,
  num? maxPrice,
  num taxRate = 0,
  int durationMinutes = 0,
  String? categoryName,
}) {
  final isRange =
      pricingType.toUpperCase() == 'RANGE' &&
      maxPrice != null &&
      maxPrice >= basePrice;
  final pricePart = isRange
      ? '${formatInr(basePrice)} – ${formatInr(maxPrice)}'
      : formatInr(basePrice);
  return [
    if (categoryName != null && categoryName.trim().isNotEmpty) categoryName,
    pricePart,
    if (taxRate > 0) '${formatInr(taxRate).replaceFirst('₹', '')}% tax',
    '$durationMinutes min',
  ].join(' · ');
}

abstract class AdminRepository {
  Future<AdminDashboardSummary> dashboard();
  Future<FirebaseSyncResult> syncFirebase();
  Future<List<AdminJob>> jobs();
  Future<List<StaffMember>> staff();
  Future<List<ManagedRecord>> records(String kind);
  Future<List<AdminCategory>> serviceCategories();
  Future<List<AdminServiceArea>> serviceAreas();
  Future<AdminJob> assign(String id, String technician);
  Future<List<ManagedRecord>> add(String kind, String title, String subtitle);
  Future<void> saveCategory({
    String? id,
    required String name,
    String? description,
    int displayOrder = 0,
    bool active = true,
  });
  Future<void> saveService({
    String? id,
    required String categoryId,
    required String name,
    required String description,
    String pricingType = 'FIXED',
    required double basePrice,
    double? maxPrice,
    required int durationMinutes,
    double taxRate = 0,
    List<String> requiredSkills = const [],
    List<String> serviceAreaIds = const [],
    bool active = true,
  });
  Future<void> saveServiceArea({
    String? id,
    required String name,
    required List<String> postalCodes,
    bool active = true,
  });
  Future<void> updateTechnicianProfile(
    String technicianId, {
    required List<String> skills,
    List<String>? serviceAreaIds,
  });
  Future<void> updateJobStatus(
    String jobId, {
    required String status,
    required String reason,
  });
  Future<void> rescheduleBooking(
    String bookingId, {
    required DateTime scheduledAt,
    required String reason,
  });
  Future<void> reviewTechnician(String id, String status, {String? reason});
  Future<void> reviewTechnicianDocument(
    String technicianId,
    String documentId,
    String status, {
    String? reason,
  });
  Future<void> performRecordAction(
    String kind,
    String id,
    String action, {
    Map<String, dynamic> data = const {},
  });
}

class MockAdminRepository implements AdminRepository {
  MockAdminRepository() {
    DemoCatalogStore.instance.resetToDefaults();
  }

  @override
  Future<AdminDashboardSummary> dashboard() async {
    final payments = store['payments'] ?? const <ManagedRecord>[];
    final payouts = store['payouts'] ?? const <ManagedRecord>[];
    final complaints = store['complaints'] ?? const <ManagedRecord>[];
    return AdminDashboardSummary(
      totalCustomers: (store['customers'] ?? const []).length,
      totalTechnicians: staffData.length,
      verifiedTechnicians: staffData
          .where((staff) => staff.verificationStatus == 'APPROVED')
          .length,
      pendingTechnicianApprovals: staffData
          .where((staff) => staff.verificationStatus != 'APPROVED')
          .length,
      totalBookings: jobData.length,
      activeJobs: jobData
          .where(
            (job) => job.status == 'In progress' || job.status == 'Upcoming',
          )
          .length,
      unassignedJobs: jobData
          .where((job) => job.technician == 'Unassigned')
          .length,
      completedJobs: jobData.where((job) => job.status == 'Completed').length,
      cancelledBookings: jobData
          .where((job) => job.status == 'Cancelled')
          .length,
      totalRevenue: payments
          .where((payment) => payment.status == 'Paid')
          .fold(0, (sum, payment) => sum + _recordAmount(payment)),
      pendingPayments: payments
          .where((payment) => payment.status != 'Paid')
          .fold(0, (sum, payment) => sum + _recordAmount(payment)),
      pendingPayouts: payouts.where((payout) => payout.status != 'Paid').length,
      pendingComplaints: complaints
          .where((complaint) => complaint.status != 'Resolved')
          .length,
    );
  }

  @override
  Future<FirebaseSyncResult> syncFirebase() async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final total = store.values.fold<int>(
      jobData.length + staffData.length,
      (sum, records) => sum + records.length,
    );
    return FirebaseSyncResult(total: total, syncedAt: DateTime.now());
  }

  final jobData = <AdminJob>[
    AdminJob(
      'FO-1842',
      'Alex Morgan',
      'AC maintenance',
      'Unassigned',
      'Pending',
      799,
      bookingId: 'B-1842',
      bookingStatus: 'PENDING',
      scheduledAt: DateTime.now().add(const Duration(days: 1, hours: 2)),
      postalCode: '110001',
      locality: 'Central Delhi',
    ),
    AdminJob(
      'FO-1844',
      'Priya Singh',
      'Leak repair',
      'Rahul Sharma',
      'In progress',
      599,
      bookingId: 'B-1844',
      bookingStatus: 'IN_PROGRESS',
      scheduledAt: DateTime.now().add(const Duration(days: 1, hours: 5)),
      postalCode: '110001',
      locality: 'Central Delhi',
    ),
    AdminJob(
      'FO-1831',
      'Rohan Mehta',
      'Electrical inspection',
      'Sameer Khan',
      'Completed',
      899,
      bookingId: 'B-1831',
      bookingStatus: 'COMPLETED',
    ),
  ];
  final staffData = <StaffMember>[
    const StaffMember(
      'T-21',
      'Rahul Sharma',
      'Technician',
      'AC & Appliances',
      true,
      4.9,
    ),
    const StaffMember(
      'T-22',
      'Sameer Khan',
      'Technician',
      'Electrical',
      true,
      4.8,
    ),
    const StaffMember(
      'M-03',
      'Neha Kapoor',
      'Manager',
      'Operations',
      true,
      4.9,
    ),
    StaffMember(
      'T-24',
      'Arjun Verma',
      'Technician',
      'Plumbing & Repairs',
      false,
      0,
      'PENDING_VERIFICATION',
      [
        TechnicianDocument(
          id: 'DOC-201',
          type: 'Government ID',
          status: 'PENDING',
          uploadedAt: DateTime(2026, 11, 17, 10, 30),
        ),
        TechnicianDocument(
          id: 'DOC-202',
          type: 'Trade certificate',
          status: 'PENDING',
          uploadedAt: DateTime(2026, 11, 17, 10, 34),
        ),
      ],
      const ['Central Delhi'],
    ),
  ];
  final store = <String, List<ManagedRecord>>{
    'customers': [
      const ManagedRecord('C-101', 'Alex Morgan', '12 bookings · ₹18,420'),
      const ManagedRecord('C-102', 'Priya Singh', '8 bookings · ₹9,820'),
    ],
    'services': [
      const ManagedRecord(
        'S-01',
        'AC deep service',
        'Home maintenance · ₹799 · 60 min',
        status: 'Active',
        metadata: {
          'categoryId': 'CAT-01',
          'categoryName': 'Home maintenance',
          'name': 'AC deep service',
          'description': 'Foam jet coil cleaning and cooling check.',
          'pricingType': 'FIXED',
          'basePrice': 799.0,
          'durationMinutes': 60,
          'taxRate': 18.0,
          'requiredSkills': ['AC & Appliances'],
          'serviceAreaIds': ['AREA-01'],
          'active': true,
        },
      ),
      const ManagedRecord(
        'S-02',
        'Leak repair',
        'Home maintenance · ₹499 – ₹899 · 45 min',
        status: 'Active',
        metadata: {
          'categoryId': 'CAT-01',
          'categoryName': 'Home maintenance',
          'name': 'Leak repair',
          'description': 'Tap, valve, or hidden pipe inspection & repair.',
          'pricingType': 'RANGE',
          'basePrice': 499.0,
          'maxPrice': 899.0,
          'durationMinutes': 45,
          'taxRate': 18.0,
          'requiredSkills': ['Plumbing & Repairs'],
          'serviceAreaIds': <String>[],
          'active': true,
        },
      ),
    ],
    'service-categories': [
      const ManagedRecord(
        'CAT-01',
        'Home maintenance',
        '2 services',
        status: 'Active',
        metadata: {
          'name': 'Home maintenance',
          'description': 'Cooling, plumbing and electrical visits',
          'displayOrder': 0,
          'active': true,
        },
      ),
      const ManagedRecord(
        'CAT-EL',
        'Electrical',
        'Electrical safety and wiring repairs',
        status: 'Active',
        metadata: {
          'name': 'Electrical',
          'description': 'Safe installations and electrical repairs',
          'displayOrder': 1,
          'active': true,
        },
      ),
      const ManagedRecord(
        'CAT-PL',
        'Plumbing',
        'Leaks, fittings and water-system services',
        status: 'Active',
        metadata: {
          'name': 'Plumbing',
          'description': 'Leaks, fittings and water-system services',
          'displayOrder': 2,
          'active': true,
        },
      ),
      const ManagedRecord(
        'CAT-02',
        'Appliances',
        '0 services',
        status: 'Active',
        metadata: {
          'name': 'Appliances',
          'description': 'Kitchen and laundry repair',
          'displayOrder': 3,
          'active': true,
        },
      ),
      const ManagedRecord(
        'CAT-03',
        'Cleaning',
        '0 services',
        status: 'Active',
        metadata: {
          'name': 'Cleaning',
          'description': 'Full home deep sanitization',
          'displayOrder': 4,
          'active': true,
        },
      ),
    ],
    'service-areas': [
      const ManagedRecord(
        'AREA-01',
        'Central Delhi',
        'PINs: 110001, 110002',
        status: 'Active',
        metadata: {
          'name': 'Central Delhi',
          'postalCodes': ['110001', '110002'],
          'active': true,
        },
      ),
    ],
    'invoices': [
      const ManagedRecord('INV-2041', 'Invoice #2041', '₹1,299 · Paid'),
      const ManagedRecord('INV-2042', 'Invoice #2042', '₹799 · Pending'),
    ],
    'payments': [
      const ManagedRecord(
        'PAY-301',
        'Invoice #2041',
        '₹1,299 · UPI',
        status: 'Paid',
      ),
      const ManagedRecord(
        'PAY-302',
        'Invoice #2042',
        '₹799 · Cash',
        active: false,
        status: 'Pending',
      ),
    ],
    'cash-collections': [
      const ManagedRecord(
        'CC-101',
        'Cash receipt · Rahul Sharma',
        'Invoice INV-2042 · ₹799',
        active: false,
        status: 'Submitted',
      ),
    ],
    'refunds': [
      const ManagedRecord(
        'RF-101',
        'Refund · Invoice INV-2041',
        '₹299 · Customer request',
        active: false,
        status: 'Requested',
      ),
    ],
    'payouts': [
      const ManagedRecord(
        'PO-101',
        'Rahul Sharma',
        '₹639 · Week ending 18 Nov',
        active: false,
        status: 'Requested',
      ),
      const ManagedRecord(
        'PO-102',
        'Sameer Khan',
        '₹720 · Week ending 11 Nov',
        status: 'Paid',
      ),
    ],
    'complaints': [
      const ManagedRecord(
        'CMP-101',
        'Technician arrived late',
        'Priya Singh · High priority',
        active: false,
        status: 'Open',
      ),
      const ManagedRecord(
        'CMP-102',
        'Service quality feedback',
        'Alex Morgan · Normal priority',
        status: 'Resolved',
      ),
    ],
    'settlements': [
      const ManagedRecord(
        'ST-101',
        'Rahul Sharma',
        'Net ₹639 · Job FO-1842',
        active: false,
        status: 'Pending',
      ),
    ],
    'team': [
      const ManagedRecord('U-01', 'Maya Patel', 'Super Admin'),
      const ManagedRecord('U-02', 'Neha Kapoor', 'Manager'),
    ],
  };
  @override
  Future<List<AdminJob>> jobs() async {
    final remote = await RtdbSyncService.instance.getMap('jobs');
    if (remote != null) {
      for (final entry in remote.entries) {
        if (entry.value is! Map) continue;
        final map = Map<String, dynamic>.from(entry.value as Map);
        final id = '${map['id'] ?? entry.key}';
        final idx = jobData.indexWhere((x) => x.id == id);
        final amountRaw = map['amount'];
        final amount = amountRaw is num
            ? amountRaw.round()
            : int.tryParse('$amountRaw') ?? 799;
        if (idx >= 0) {
          jobData[idx] = jobData[idx].copyWith(
            technician: '${map['technician'] ?? jobData[idx].technician}',
            status: '${map['status'] ?? jobData[idx].status}',
          );
        } else if (map['customer'] != null && map['service'] != null) {
          jobData.insert(
            0,
            AdminJob(
              id,
              '${map['customer']}',
              '${map['service']}',
              '${map['technician'] ?? 'Unassigned'}',
              '${map['status'] ?? 'Pending'}',
              amount,
              locality: map['locality'] as String?,
              scheduledAt: DateTime.tryParse('${map['scheduledAt'] ?? ''}'),
            ),
          );
        }
      }
    }
    return List.of(jobData);
  }
  @override
  Future<List<StaffMember>> staff() async => List.of(staffData);
  @override
  Future<List<ManagedRecord>> records(String kind) async =>
      List.of(store[kind] ?? []);
  @override
  Future<AdminJob> assign(String id, String technician) async {
    final i = jobData.indexWhere((x) => x.id == id);
    if (i < 0) throw StateError('Job not found');
    if (!jobData[i].canAssign) {
      throw const ApiException(
        'Only pending or upcoming jobs can be assigned.',
      );
    }
    final selected = staffData
        .where((item) => item.id == technician)
        .firstOrNull;
    final assignedName = selected?.name ?? technician;
    jobData[i] = jobData[i].copyWith(
      technician: assignedName,
      status: 'Upcoming',
    );
    customerAssignedTechnicianName.value = assignedName;
    unawaited(
      RtdbSyncService.instance.patch('jobs/$id', {
        'technician': assignedName,
        'status': 'Upcoming',
        'updatedAt': DateTime.now().toIso8601String(),
      }),
    );
    if (sl.isRegistered<TechnicianRepository>()) {
      final techRepo = sl<TechnicianRepository>();
      if (techRepo is MockTechnicianRepository) {
        final assignedJob = jobData[i];
        final existingIdx = techRepo.items.indexWhere(
          (item) => item.id == assignedJob.id,
        );
        final techJob = TechnicianJob(
          assignedJob.id,
          assignedJob.customer,
          assignedJob.service,
          assignedJob.locality ?? 'Service address',
          'Tomorrow · 10:00 AM',
          'Upcoming',
          'Normal',
        );
        if (existingIdx >= 0) {
          techRepo.items[existingIdx] = techJob;
        } else {
          techRepo.items.insert(0, techJob);
        }
      }
    }
    return jobData[i];
  }

  void createDemoJob(
    String customer,
    String service,
    int amount, {
    String? locality,
    DateTime? scheduledAt,
  }) {
    final id = 'DEMO-${jobData.length + 1}';
    final when = scheduledAt ?? DateTime.now().add(const Duration(days: 1));
    jobData.insert(
      0,
      AdminJob(
        id,
        customer,
        service,
        'Unassigned',
        'Pending',
        amount,
        locality: locality,
        scheduledAt: when,
      ),
    );
    unawaited(
      RtdbSyncService.instance.put('jobs/$id', {
        'id': id,
        'customer': customer,
        'service': service,
        'technician': 'Unassigned',
        'status': 'Pending',
        'amount': amount,
        'locality': locality,
        'scheduledAt': when.toIso8601String(),
        'createdAt': DateTime.now().toIso8601String(),
      }),
    );
  }

  @override
  Future<List<ManagedRecord>> add(
    String kind,
    String title,
    String subtitle,
  ) async {
    store
        .putIfAbsent(kind, () => [])
        .add(
          ManagedRecord(
            '${kind[0].toUpperCase()}-${100 + store[kind]!.length}',
            title,
            subtitle,
          ),
        );
    return List.of(store[kind]!);
  }

  @override
  Future<List<AdminCategory>> serviceCategories() async =>
      (store['service-categories'] ?? const <ManagedRecord>[])
          .map(
            (r) => AdminCategory(
              id: r.id,
              name: r.title,
              description: r.metadata['description'] as String?,
              displayOrder: (r.metadata['displayOrder'] as num? ?? 0).toInt(),
              active: r.active,
            ),
          )
          .toList();

  @override
  Future<List<AdminServiceArea>> serviceAreas() async =>
      (store['service-areas'] ?? const <ManagedRecord>[])
          .map(
            (r) => AdminServiceArea(
              id: r.id,
              name: r.title,
              postalCodes:
                  (r.metadata['postalCodes'] as List<dynamic>? ?? const [])
                      .map((e) => '$e')
                      .toList(),
              active: r.active,
            ),
          )
          .toList();

  @override
  Future<void> saveCategory({
    String? id,
    required String name,
    String? description,
    int displayOrder = 0,
    bool active = true,
  }) async {
    final list = store.putIfAbsent('service-categories', () => []);
    final targetId = id ?? 'CAT-${10 + list.length}';
    final subtitle = description != null && description.trim().isNotEmpty
        ? description.trim()
        : (active ? 'Active category' : 'Disabled category');
    final record = ManagedRecord(
      targetId,
      name.trim(),
      subtitle,
      active: active,
      status: active ? 'Active' : 'Disabled',
      metadata: {
        'name': name.trim(),
        'description': description?.trim(),
        'displayOrder': displayOrder,
        'active': active,
      },
    );
    final idx = list.indexWhere((r) => r.id == id);
    if (idx >= 0) {
      list[idx] = record;
    } else {
      list.add(record);
    }
    DemoCatalogStore.instance.syncCategory(
      id: targetId,
      name: name,
      description: description,
      displayOrder: displayOrder,
      active: active,
    );
  }

  @override
  Future<void> saveService({
    String? id,
    required String categoryId,
    required String name,
    required String description,
    String pricingType = 'FIXED',
    required double basePrice,
    double? maxPrice,
    required int durationMinutes,
    double taxRate = 0,
    List<String> requiredSkills = const [],
    List<String> serviceAreaIds = const [],
    bool active = true,
  }) async {
    final categories = await serviceCategories();
    final categoryName = categories
        .where((c) => c.id == categoryId)
        .firstOrNull
        ?.name;
    final list = store.putIfAbsent('services', () => []);
    final targetId = id ?? 'S-${10 + list.length}';
    final normalizedType = pricingType.toUpperCase() == 'RANGE'
        ? 'RANGE'
        : 'FIXED';
    final resolvedMax = normalizedType == 'RANGE' ? maxPrice : null;
    final record = ManagedRecord(
      targetId,
      name.trim(),
      _servicePriceSummary(
        categoryName: categoryName,
        pricingType: normalizedType,
        basePrice: basePrice,
        maxPrice: resolvedMax,
        taxRate: taxRate,
        durationMinutes: durationMinutes,
      ),
      active: active,
      status: active ? 'Active' : 'Disabled',
      metadata: {
        'categoryId': categoryId,
        'categoryName': categoryName ?? 'Uncategorised',
        'name': name.trim(),
        'description': description.trim(),
        'pricingType': normalizedType,
        'basePrice': basePrice,
        'maxPrice': ?resolvedMax,
        'durationMinutes': durationMinutes,
        'taxRate': taxRate,
        'requiredSkills': requiredSkills,
        'serviceAreaIds': serviceAreaIds,
        'active': active,
      },
    );
    final idx = list.indexWhere((r) => r.id == id);
    if (idx >= 0) {
      list[idx] = record;
    } else {
      list.add(record);
    }
    DemoCatalogStore.instance.syncService(
      id: targetId,
      categoryId: categoryId,
      categoryName: categoryName ?? 'Home Maintenance',
      name: name,
      description: description,
      pricingType: normalizedType,
      basePrice: basePrice,
      maxPrice: resolvedMax,
      durationMinutes: durationMinutes,
      taxRate: taxRate,
      active: active,
    );
  }

  @override
  Future<void> saveServiceArea({
    String? id,
    required String name,
    required List<String> postalCodes,
    bool active = true,
  }) async {
    final list = store.putIfAbsent('service-areas', () => []);
    final targetId = id ?? 'AREA-${10 + list.length}';
    final cleanPins = postalCodes
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    final record = ManagedRecord(
      targetId,
      name.trim(),
      'PINs: ${cleanPins.join(', ')}',
      active: active,
      status: active ? 'Active' : 'Disabled',
      metadata: {
        'name': name.trim(),
        'postalCodes': cleanPins,
        'active': active,
      },
    );
    final idx = list.indexWhere((r) => r.id == id);
    if (idx >= 0) {
      list[idx] = record;
    } else {
      list.add(record);
    }
  }

  @override
  Future<void> updateTechnicianProfile(
    String technicianId, {
    required List<String> skills,
    List<String>? serviceAreaIds,
  }) async {
    final idx = staffData.indexWhere((s) => s.id == technicianId);
    if (idx < 0) throw StateError('Technician not found');
    final current = staffData[idx];
    final areas = await serviceAreas();
    final areaNames = serviceAreaIds == null
        ? current.serviceAreas
        : areas
              .where((a) => serviceAreaIds.contains(a.id))
              .map((a) => a.name)
              .toList();
    staffData[idx] = StaffMember(
      current.id,
      current.name,
      current.role,
      skills.isEmpty ? current.skill : skills.join(', '),
      current.active,
      current.rating,
      current.verificationStatus,
      current.documents,
      areaNames,
    );
  }

  @override
  Future<void> updateJobStatus(
    String jobId, {
    required String status,
    required String reason,
  }) async {
    final i = jobData.indexWhere((x) => x.id == jobId);
    if (i < 0) throw StateError('Job not found');
    final nextStatus = status.toUpperCase() == 'CANCELLED'
        ? 'Cancelled'
        : 'Pending';
    jobData[i] = jobData[i].copyWith(
      technician: nextStatus == 'Pending'
          ? 'Unassigned'
          : jobData[i].technician,
      status: nextStatus,
      bookingStatus: status.toUpperCase(),
    );
  }

  @override
  Future<void> rescheduleBooking(
    String bookingId, {
    required DateTime scheduledAt,
    required String reason,
  }) async {
    final i = jobData.indexWhere(
      (x) => x.bookingId == bookingId || x.id == bookingId,
    );
    if (i >= 0) {
      jobData[i] = jobData[i].copyWith(scheduledAt: scheduledAt);
    }
  }

  @override
  Future<void> reviewTechnician(
    String id,
    String status, {
    String? reason,
  }) async {
    final index = staffData.indexWhere((staff) => staff.id == id);
    if (index < 0) throw StateError('Technician not found');
    final staff = staffData[index];
    staffData[index] = staff.copyWith(
      active: status == 'APPROVED',
      verificationStatus: status,
    );
  }

  @override
  Future<void> reviewTechnicianDocument(
    String technicianId,
    String documentId,
    String status, {
    String? reason,
  }) async {
    final staffIndex = staffData.indexWhere(
      (staff) => staff.id == technicianId,
    );
    if (staffIndex < 0) throw StateError('Technician not found');
    final staff = staffData[staffIndex];
    final documentIndex = staff.documents.indexWhere(
      (document) => document.id == documentId,
    );
    if (documentIndex < 0) throw StateError('Document not found');
    final documents = List<TechnicianDocument>.of(staff.documents);
    documents[documentIndex] = documents[documentIndex].copyWith(
      status: status,
      rejectionReason: status == 'REJECTED' ? reason : null,
      reviewedAt: DateTime.now(),
    );
    staffData[staffIndex] = staff.copyWith(documents: documents);
  }

  @override
  Future<void> performRecordAction(
    String kind,
    String id,
    String action, {
    Map<String, dynamic> data = const {},
  }) async {
    final records = store[kind];
    if (records == null) return;
    final index = records.indexWhere((record) => record.id == id);
    if (index < 0) return;
    final record = records[index];
    final status = switch ((kind, action)) {
      ('refunds', 'process') => 'Succeeded',
      ('settlements', 'available') => 'Available',
      ('settlements', 'hold') => 'Held',
      ('settlements', 'reverse') => 'Reversed',
      ('cash-collections', 'verify') => 'Verified',
      (_, 'suspend') => 'Suspended',
      (_, 'activate') || (_, 'enable') => 'Active',
      (_, 'disable') => 'Disabled',
      (_, 'start') => 'In progress',
      (_, 'resolve') => 'Resolved',
      (_, 'reopen') => 'Reopened',
      (_, 'approve') => 'Approved',
      (_, 'process') => 'Processing',
      (_, 'mark-paid') => 'Paid',
      (_, 'fail') => 'Failed',
      (_, 'reject') => 'Rejected',
      _ => record.status,
    };
    records[index] = record.copyWith(
      active: const {
        'activate',
        'enable',
        'resolve',
        'mark-paid',
        'verify',
        'available',
      }.contains(action),
      status: status,
    );
    if (kind == 'services' && (action == 'enable' || action == 'disable')) {
      DemoCatalogStore.instance.setServiceActive(id, action == 'enable');
    } else if (kind == 'service-categories' &&
        (action == 'enable' || action == 'disable')) {
      DemoCatalogStore.instance.setCategoryActive(id, action == 'enable');
    }
  }

  double _recordAmount(ManagedRecord record) {
    final match = RegExp(
      r'₹([0-9,]+(?:\.[0-9]+)?)',
    ).firstMatch(record.subtitle);
    return double.tryParse((match?.group(1) ?? '0').replaceAll(',', '')) ?? 0;
  }
}

class ApiAdminRepository implements AdminRepository {
  ApiAdminRepository(this.api);
  final ApiClient api;

  @override
  Future<AdminDashboardSummary> dashboard() async {
    final response = await api.get<Map<String, dynamic>>('/admin/dashboard');
    final data = response.data?['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw const ApiException('Invalid admin dashboard response');
    }
    int count(String key) => (data[key] as num?)?.toInt() ?? 0;
    double amount(String key) => double.tryParse('${data[key] ?? 0}') ?? 0;
    return AdminDashboardSummary(
      totalCustomers: count('totalCustomers'),
      totalTechnicians: count('totalTechnicians'),
      verifiedTechnicians: count('verifiedTechnicians'),
      pendingTechnicianApprovals: count('pendingTechnicianApprovals'),
      totalBookings: count('totalBookings'),
      activeJobs: count('activeJobs'),
      unassignedJobs: count('unassignedJobs'),
      completedJobs: count('completedJobs'),
      cancelledBookings: count('cancelledBookings'),
      totalRevenue: amount('totalRevenue'),
      pendingPayments: amount('pendingPayments'),
      pendingPayouts: count('pendingPayouts'),
      pendingComplaints: count('pendingComplaints'),
    );
  }

  @override
  Future<FirebaseSyncResult> syncFirebase() async {
    final response = await api.post<Map<String, dynamic>>(
      '/admin/firebase-sync',
    );
    final data = response.data?['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw const ApiException('Invalid Firebase sync response');
    }
    return FirebaseSyncResult(
      total: (data['total'] as num?)?.toInt() ?? 0,
      syncedAt:
          DateTime.tryParse('${data['syncedAt'] ?? ''}') ?? DateTime.now(),
    );
  }

  @override
  Future<List<AdminJob>> jobs() async {
    final response = await api.get<Map<String, dynamic>>('/admin/jobs');
    final rows = response.data?['data'] as List<dynamic>? ?? const [];
    return rows.whereType<Map<String, dynamic>>().map((row) {
      final booking = row['booking'] as Map<String, dynamic>? ?? const {};
      final customer = booking['customer'] as Map<String, dynamic>? ?? const {};
      final user = customer['user'] as Map<String, dynamic>? ?? const {};
      final service = booking['service'] as Map<String, dynamic>? ?? const {};
      final address = booking['address'] as Map<String, dynamic>? ?? const {};
      final assignments = row['assignments'] as List<dynamic>? ?? const [];
      final assignment = assignments
          .whereType<Map<String, dynamic>>()
          .where((item) => item['unassignedAt'] == null)
          .firstOrNull;
      final tech = assignment?['technician'] as Map<String, dynamic>?;
      final techUser = tech?['user'] as Map<String, dynamic>?;
      final locality = [address['city'], address['state']]
          .where((value) => value != null && '$value'.trim().isNotEmpty)
          .join(', ');
      final requiredSkills =
          (service['requiredSkills'] as List<dynamic>? ?? const [])
              .map((skill) => '$skill'.trim())
              .where((skill) => skill.isNotEmpty)
              .toList();
      return AdminJob(
        '${row['id']}',
        '${user['name'] ?? 'Customer'}',
        '${service['name'] ?? 'Service'}',
        '${techUser?['name'] ?? 'Unassigned'}',
        _status('${row['status']}'),
        double.tryParse(
              '${booking['finalPrice'] ?? booking['estimatedPrice'] ?? 0}',
            )?.round() ??
            0,
        bookingId: booking['id'] as String?,
        bookingStatus: booking['status'] as String?,
        scheduledAt: DateTime.tryParse('${booking['scheduledAt'] ?? ''}'),
        postalCode: address['postalCode'] as String?,
        locality: locality.isEmpty ? null : locality,
        requiredSkills: requiredSkills,
      );
    }).toList();
  }

  @override
  Future<List<StaffMember>> staff() async {
    final response = await api.get<Map<String, dynamic>>('/admin/technicians');
    final rows = response.data?['data'] as List<dynamic>? ?? const [];
    return rows.whereType<Map<String, dynamic>>().map((row) {
      final user = row['user'] as Map<String, dynamic>? ?? const {};
      final skills = row['skills'] as List<dynamic>? ?? const [];
      final documents = (row['documents'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(
            (document) => TechnicianDocument(
              id: '${document['id']}',
              type: '${document['type'] ?? 'Document'}',
              status: '${document['status'] ?? 'PENDING'}',
              rejectionReason: document['rejectionReason'] as String?,
              uploadedAt: DateTime.tryParse('${document['uploadedAt'] ?? ''}'),
              reviewedAt: DateTime.tryParse('${document['reviewedAt'] ?? ''}'),
            ),
          )
          .toList();
      final serviceAreas = (row['serviceAreas'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((assignment) => _map(assignment['serviceArea']))
          .map((area) => '${area['name'] ?? ''}'.trim())
          .where((name) => name.isNotEmpty)
          .toList();
      return StaffMember(
        '${row['id']}',
        '${user['name'] ?? 'Technician'}',
        'Technician',
        skills.isEmpty ? 'Skills not set' : skills.join(', '),
        row['available'] == true,
        double.tryParse('${row['rating'] ?? 0}') ?? 0,
        '${row['verificationStatus'] ?? 'DRAFT'}',
        documents,
        serviceAreas,
      );
    }).toList();
  }

  @override
  Future<List<ManagedRecord>> records(String kind) async {
    if (kind == 'customers') {
      final response = await api.get<Map<String, dynamic>>('/admin/customers');
      final rows = response.data?['data'] as List<dynamic>? ?? const [];
      return rows.whereType<Map<String, dynamic>>().map((row) {
        final user = row['user'] as Map<String, dynamic>? ?? const {};
        final counts = row['_count'] as Map<String, dynamic>? ?? const {};
        return ManagedRecord(
          '${row['id']}',
          '${user['name'] ?? 'Customer'}',
          '${user['email'] ?? ''} · ${counts['bookings'] ?? 0} bookings · ${user['status'] ?? 'ACTIVE'}',
          active: user['status'] == 'ACTIVE',
          status: _label('${user['status'] ?? 'ACTIVE'}'),
        );
      }).toList();
    }
    if (kind == 'service-categories') {
      final response = await api.get<Map<String, dynamic>>(
        '/admin/service-categories',
        query: {'limit': 100},
      );
      return _rows(response.data).map((row) {
        final counts = _map(row['_count']);
        final services = row['services'] as List<dynamic>?;
        final serviceCount =
            (counts['services'] as num?)?.toInt() ?? services?.length ?? 0;
        final desc = '${row['description'] ?? ''}'.trim();
        return ManagedRecord(
          '${row['id']}',
          '${row['name'] ?? 'Service category'}',
          desc.isNotEmpty
              ? '$desc · $serviceCount ${serviceCount == 1 ? 'service' : 'services'}'
              : '$serviceCount ${serviceCount == 1 ? 'service' : 'services'}',
          active: row['active'] == true,
          status: row['active'] == true ? 'Active' : 'Disabled',
          metadata: {
            'name': '${row['name'] ?? ''}',
            'description': desc,
            'displayOrder': (row['displayOrder'] as num? ?? 0).toInt(),
            'active': row['active'] == true,
          },
        );
      }).toList();
    }
    if (kind == 'services') {
      final response = await api.get<Map<String, dynamic>>(
        '/admin/services',
        query: {'limit': 100},
      );
      return _rows(response.data).map((row) {
        final category = _map(row['category']);
        final categoryName = '${category['name'] ?? 'Uncategorised'}';
        final pricingType = '${row['pricingType'] ?? 'FIXED'}'.toUpperCase();
        final basePrice = double.tryParse('${row['basePrice'] ?? 0}') ?? 0;
        final maxPrice = row['maxPrice'] == null
            ? null
            : double.tryParse('${row['maxPrice']}');
        final taxRate = double.tryParse('${row['taxRate'] ?? 0}') ?? 0;
        final durationMinutes = (row['durationMinutes'] as num? ?? 0).toInt();
        final coverage = row['coverage'] as List<dynamic>? ?? const [];
        final areaIds = coverage
            .whereType<Map<String, dynamic>>()
            .map(
              (c) =>
                  '${c['serviceAreaId'] ?? _map(c['serviceArea'])['id'] ?? ''}',
            )
            .where((id) => id.isNotEmpty)
            .toList();
        return ManagedRecord(
          '${row['id']}',
          '${row['name'] ?? 'Service'}',
          _servicePriceSummary(
            categoryName: categoryName,
            pricingType: pricingType,
            basePrice: basePrice,
            maxPrice: maxPrice,
            taxRate: taxRate,
            durationMinutes: durationMinutes,
          ),
          active: row['active'] == true,
          status: row['active'] == true ? 'Active' : 'Disabled',
          metadata: {
            'categoryId': '${row['categoryId'] ?? category['id'] ?? ''}',
            'categoryName': categoryName,
            'name': '${row['name'] ?? ''}',
            'description': '${row['description'] ?? ''}',
            'pricingType': pricingType,
            'basePrice': basePrice,
            'maxPrice': ?maxPrice,
            'durationMinutes': durationMinutes,
            'taxRate': taxRate,
            'requiredSkills':
                (row['requiredSkills'] as List<dynamic>? ?? const [])
                    .map((s) => '$s')
                    .toList(),
            'serviceAreaIds': areaIds,
            'active': row['active'] == true,
          },
        );
      }).toList();
    }
    if (kind == 'service-areas') {
      final response = await api.get<Map<String, dynamic>>(
        '/admin/service-areas',
      );
      return _rows(response.data).map((row) {
        final postalCodes = (row['postalCodes'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList();
        return ManagedRecord(
          '${row['id']}',
          '${row['name'] ?? 'Service area'}',
          postalCodes.isEmpty
              ? 'No PIN codes'
              : 'PINs: ${postalCodes.join(', ')}',
          active: row['active'] == true,
          status: row['active'] == true ? 'Active' : 'Disabled',
          metadata: {
            'name': '${row['name'] ?? ''}',
            'postalCodes': postalCodes,
            'active': row['active'] == true,
          },
        );
      }).toList();
    }
    if (kind == 'invoices') {
      final response = await api.get<Map<String, dynamic>>('/invoices');
      final rows = response.data?['data'] as List<dynamic>? ?? const [];
      return rows
          .whereType<Map<String, dynamic>>()
          .map(
            (row) => ManagedRecord(
              '${row['id']}',
              'Invoice ${row['number'] ?? ''}',
              '₹${row['total'] ?? 0} · ${row['status'] ?? 'Pending'}',
              active: row['status'] == 'PAID',
              status: _label('${row['status'] ?? 'PENDING'}'),
            ),
          )
          .toList();
    }
    if (kind == 'payments') {
      final response = await api.get<Map<String, dynamic>>('/admin/payments');
      return _rows(response.data).map((row) {
        final invoice = _map(row['invoice']);
        final status = '${row['status'] ?? 'PENDING'}';
        final invoiceNumber = '${invoice['number'] ?? ''}'.trim();
        final provider = '${row['provider'] ?? 'Payment'}';
        return ManagedRecord(
          '${row['id']}',
          invoiceNumber.isEmpty
              ? 'Payment ${_shortId(row['id'])}'
              : 'Invoice $invoiceNumber',
          '₹${row['amount'] ?? 0} · $provider',
          active: status == 'PAID',
          status: _label(status),
        );
      }).toList();
    }
    if (kind == 'payouts') {
      final response = await api.get<Map<String, dynamic>>('/admin/payouts');
      return _rows(response.data).map((row) {
        final technician = _map(row['technician']);
        final user = _map(technician['user']);
        final status = '${row['status'] ?? 'REQUESTED'}';
        final reference = '${row['reference'] ?? ''}'.trim();
        return ManagedRecord(
          '${row['id']}',
          '${user['name'] ?? 'Technician payout'}',
          '₹${row['amount'] ?? 0}${reference.isEmpty ? '' : ' · Ref $reference'}',
          active: status == 'PAID',
          status: _label(status),
        );
      }).toList();
    }
    if (kind == 'complaints') {
      final response = await api.get<Map<String, dynamic>>('/admin/complaints');
      return _rows(response.data).map((row) {
        final customer = _map(row['customer']);
        final user = _map(customer['user']);
        final status = '${row['status'] ?? 'OPEN'}';
        final priority = _label('${row['priority'] ?? 'NORMAL'}');
        return ManagedRecord(
          '${row['id']}',
          '${row['subject'] ?? 'Support complaint'}',
          '${user['name'] ?? 'Customer'} · $priority priority',
          active: status == 'RESOLVED',
          status: _label(status),
        );
      }).toList();
    }
    if (kind == 'cash-collections') {
      final response = await api.get<Map<String, dynamic>>(
        '/admin/cash-collections',
      );
      return _rows(response.data).map((row) {
        final technician = _map(row['technician']);
        final user = _map(technician['user']);
        final payment = _map(row['payment']);
        final invoice = _map(payment['invoice']);
        final status = '${row['status'] ?? 'SUBMITTED'}';
        final invoiceNumber = '${invoice['number'] ?? ''}'.trim();
        return ManagedRecord(
          '${row['id']}',
          'Cash receipt · ${user['name'] ?? 'Technician'}',
          '${invoiceNumber.isEmpty ? 'Invoice' : 'Invoice $invoiceNumber'} · ₹${row['amount'] ?? payment['amount'] ?? 0}',
          active: status == 'VERIFIED',
          status: _label(status),
        );
      }).toList();
    }
    if (kind == 'refunds') {
      final response = await api.get<Map<String, dynamic>>('/admin/refunds');
      return _rows(response.data).map((row) {
        final payment = _map(row['payment']);
        final invoice = _map(payment['invoice']);
        final status = '${row['status'] ?? 'REQUESTED'}';
        final invoiceNumber = '${invoice['number'] ?? ''}'.trim();
        final reason = '${row['reason'] ?? ''}'.trim();
        return ManagedRecord(
          '${row['id']}',
          invoiceNumber.isEmpty
              ? 'Refund ${_shortId(row['id'])}'
              : 'Refund · Invoice $invoiceNumber',
          '₹${row['amount'] ?? 0}${reason.isEmpty ? '' : ' · $reason'}',
          active: status == 'SUCCEEDED',
          status: _label(status),
        );
      }).toList();
    }
    if (kind == 'settlements') {
      final response = await api.get<Map<String, dynamic>>(
        '/admin/settlements',
      );
      return _rows(response.data).map((row) {
        final technician = _map(row['technician']);
        final user = _map(technician['user']);
        final status = '${row['status'] ?? 'PENDING'}';
        return ManagedRecord(
          '${row['id']}',
          '${user['name'] ?? 'Technician settlement'}',
          'Net ₹${row['netAmount'] ?? 0} · Gross ₹${row['grossAmount'] ?? 0}',
          active: status == 'AVAILABLE' || status == 'PAID',
          status: _label(status),
        );
      }).toList();
    }
    if (kind == 'team') {
      return (await staff())
          .map(
            (member) => ManagedRecord(
              member.id,
              member.name,
              '${member.role} · ${_verification(member.verificationStatus)}',
              active: member.verificationStatus == 'APPROVED',
            ),
          )
          .toList();
    }
    return const [];
  }

  @override
  Future<AdminJob> assign(String id, String technician) =>
      _assign(id, technician);

  Future<AdminJob> _assign(String id, String technicianId) async {
    await api.post<Map<String, dynamic>>(
      '/admin/jobs/$id/assign-technician',
      data: {'technicianId': technicianId},
    );
    final refreshed = await jobs();
    return refreshed.firstWhere(
      (job) => job.id == id,
      orElse: () => throw const ApiException('Assigned job was not found'),
    );
  }

  @override
  Future<List<AdminCategory>> serviceCategories() async {
    final response = await api.get<Map<String, dynamic>>(
      '/admin/service-categories',
      query: {'limit': 100},
    );
    return _rows(response.data)
        .map(
          (row) => AdminCategory(
            id: '${row['id']}',
            name: '${row['name'] ?? 'Category'}',
            description: row['description'] as String?,
            displayOrder: (row['displayOrder'] as num? ?? 0).toInt(),
            active: row['active'] == true,
          ),
        )
        .toList();
  }

  @override
  Future<List<AdminServiceArea>> serviceAreas() async {
    final response = await api.get<Map<String, dynamic>>(
      '/admin/service-areas',
    );
    return _rows(response.data)
        .map(
          (row) => AdminServiceArea(
            id: '${row['id']}',
            name: '${row['name'] ?? 'Service area'}',
            postalCodes: (row['postalCodes'] as List<dynamic>? ?? const [])
                .map((e) => '$e')
                .toList(),
            active: row['active'] == true,
          ),
        )
        .toList();
  }

  @override
  Future<void> saveCategory({
    String? id,
    required String name,
    String? description,
    int displayOrder = 0,
    bool active = true,
  }) async {
    final cleanDesc = description?.trim();
    final payload = <String, dynamic>{
      'name': name.trim(),
      'description': cleanDesc == null || cleanDesc.isEmpty ? null : cleanDesc,
      'displayOrder': displayOrder,
      'active': active,
    };
    if (id == null) {
      await api.post<Map<String, dynamic>>(
        '/admin/service-categories',
        data: payload,
      );
    } else {
      await api.patch<Map<String, dynamic>>(
        '/admin/service-categories/$id',
        data: payload,
      );
    }
  }

  @override
  Future<void> saveService({
    String? id,
    required String categoryId,
    required String name,
    required String description,
    String pricingType = 'FIXED',
    required double basePrice,
    double? maxPrice,
    required int durationMinutes,
    double taxRate = 0,
    List<String> requiredSkills = const [],
    List<String> serviceAreaIds = const [],
    bool active = true,
  }) async {
    final normalizedType = pricingType.toUpperCase() == 'RANGE'
        ? 'RANGE'
        : 'FIXED';
    final payload = <String, dynamic>{
      'categoryId': categoryId,
      'name': name.trim(),
      'description': description.trim(),
      'pricingType': normalizedType,
      'basePrice': basePrice,
      'maxPrice': normalizedType == 'RANGE' ? maxPrice : null,
      'durationMinutes': durationMinutes,
      'taxRate': taxRate,
      'requiredSkills': requiredSkills
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      'serviceAreaIds': serviceAreaIds.toSet().toList(),
      'active': active,
    };
    if (id == null) {
      await api.post<Map<String, dynamic>>('/admin/services', data: payload);
    } else {
      await api.patch<Map<String, dynamic>>(
        '/admin/services/$id',
        data: payload,
      );
    }
  }

  @override
  Future<void> saveServiceArea({
    String? id,
    required String name,
    required List<String> postalCodes,
    bool active = true,
  }) async {
    final payload = <String, dynamic>{
      'name': name.trim(),
      'postalCodes': postalCodes
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList(),
      'active': active,
    };
    if (id == null) {
      await api.post<Map<String, dynamic>>(
        '/admin/service-areas',
        data: payload,
      );
    } else {
      await api.patch<Map<String, dynamic>>(
        '/admin/service-areas/$id',
        data: payload,
      );
    }
  }

  @override
  Future<void> updateTechnicianProfile(
    String technicianId, {
    required List<String> skills,
    List<String>? serviceAreaIds,
  }) async {
    await api.patch<Map<String, dynamic>>(
      '/admin/technicians/$technicianId/profile',
      data: {
        'skills': skills
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        if (serviceAreaIds != null)
          'serviceAreaIds': serviceAreaIds.toSet().toList(),
      },
    );
  }

  @override
  Future<void> updateJobStatus(
    String jobId, {
    required String status,
    required String reason,
  }) async {
    await api.patch<Map<String, dynamic>>(
      '/admin/jobs/$jobId/status',
      data: {'status': status.toUpperCase(), 'reason': reason.trim()},
    );
  }

  @override
  Future<void> rescheduleBooking(
    String bookingId, {
    required DateTime scheduledAt,
    required String reason,
  }) async {
    await api.patch<Map<String, dynamic>>(
      '/admin/bookings/$bookingId/reschedule',
      data: {
        'scheduledAt': scheduledAt.toUtc().toIso8601String(),
        'reason': reason.trim(),
      },
    );
  }

  @override
  Future<List<ManagedRecord>> add(String kind, String title, String subtitle) =>
      throw const ApiException('This admin operation is not configured');

  @override
  Future<void> reviewTechnician(
    String id,
    String status, {
    String? reason,
  }) async {
    final data = <String, dynamic>{'status': status};
    if (reason != null) {
      data['reason'] = reason;
    }
    await api.patch<Map<String, dynamic>>(
      '/admin/technicians/$id/verification',
      data: data,
    );
  }

  @override
  Future<void> reviewTechnicianDocument(
    String technicianId,
    String documentId,
    String status, {
    String? reason,
  }) async {
    final data = <String, dynamic>{'status': status};
    if (reason != null) data['reason'] = reason;
    await api.patch<Map<String, dynamic>>(
      '/admin/technicians/$technicianId/documents/$documentId',
      data: data,
    );
  }

  @override
  Future<void> performRecordAction(
    String kind,
    String id,
    String action, {
    Map<String, dynamic> data = const {},
  }) async {
    if (kind == 'customers') {
      final status = action == 'activate' ? 'ACTIVE' : 'SUSPENDED';
      await api.patch<Map<String, dynamic>>(
        '/admin/customers/$id/status',
        data: {'status': status, ...data},
      );
      return;
    }
    if (kind == 'service-categories' ||
        kind == 'services' ||
        kind == 'service-areas') {
      await api.patch<Map<String, dynamic>>(
        '/admin/$kind/$id',
        data: {'active': action == 'enable'},
      );
      return;
    }
    if (kind == 'complaints') {
      await api.post<Map<String, dynamic>>(
        '/admin/complaints/$id/$action',
        data: data,
      );
      return;
    }
    if (kind == 'payouts') {
      await api.post<Map<String, dynamic>>(
        '/admin/payouts/$id/$action',
        data: data,
      );
      return;
    }
    if (kind == 'cash-collections') {
      await api.post<Map<String, dynamic>>(
        '/admin/cash-collections/$id/$action',
        data: data,
      );
      return;
    }
    if (kind == 'refunds') {
      await api.post<Map<String, dynamic>>(
        '/admin/refunds/$id/$action',
        data: data,
      );
      return;
    }
    if (kind == 'settlements') {
      final status = switch (action) {
        'available' => 'AVAILABLE',
        'hold' => 'HELD',
        'reverse' => 'REVERSED',
        _ => throw const ApiException('Unsupported settlement action'),
      };
      await api.patch<Map<String, dynamic>>(
        '/admin/settlements/$id',
        data: {'status': status, ...data},
      );
      return;
    }
    throw const ApiException('This record does not support Admin actions');
  }

  String _status(String value) => switch (value.toUpperCase()) {
    'PENDING' => 'Pending',
    'IN_PROGRESS' => 'In progress',
    'COMPLETED' => 'Completed',
    'CANCELLED' => 'Cancelled',
    'ACCEPTED' => 'Accepted',
    'EN_ROUTE' => 'En route',
    'PAUSED' => 'Paused',
    'ASSIGNED' => 'Assigned',
    _ => 'Unknown',
  };

  String _verification(String value) => value
      .toLowerCase()
      .replaceAll('_', ' ')
      .split(' ')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');

  Iterable<Map<String, dynamic>> _rows(Map<String, dynamic>? response) {
    final value = response?['data'];
    final rows = value is List<dynamic>
        ? value
        : value is Map<String, dynamic>
        ? (value['items'] as List<dynamic>? ?? const [])
        : const <dynamic>[];
    return rows.whereType<Map<String, dynamic>>();
  }

  Map<String, dynamic> _map(Object? value) =>
      value is Map<String, dynamic> ? value : const {};

  String _label(String value) => value
      .toLowerCase()
      .replaceAll('_', ' ')
      .split(' ')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');

  String _shortId(Object? value) {
    final id = '$value';
    return id.length <= 8 ? id : id.substring(0, 8).toUpperCase();
  }
}
