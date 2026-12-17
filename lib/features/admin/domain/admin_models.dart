import 'package:equatable/equatable.dart';

class FirebaseSyncResult extends Equatable {
  const FirebaseSyncResult({required this.total, required this.syncedAt});

  final int total;
  final DateTime syncedAt;

  @override
  List<Object?> get props => [total, syncedAt];
}

class AdminDashboardSummary extends Equatable {
  const AdminDashboardSummary({
    required this.totalCustomers,
    required this.totalTechnicians,
    required this.verifiedTechnicians,
    required this.pendingTechnicianApprovals,
    required this.totalBookings,
    required this.activeJobs,
    this.unassignedJobs = 0,
    required this.completedJobs,
    required this.cancelledBookings,
    required this.totalRevenue,
    required this.pendingPayments,
    required this.pendingPayouts,
    required this.pendingComplaints,
  });
  final int totalCustomers,
      totalTechnicians,
      verifiedTechnicians,
      pendingTechnicianApprovals,
      totalBookings,
      activeJobs,
      unassignedJobs,
      completedJobs,
      cancelledBookings,
      pendingPayouts,
      pendingComplaints;
  final double totalRevenue, pendingPayments;
  @override
  List<Object?> get props => [
    totalCustomers,
    totalTechnicians,
    verifiedTechnicians,
    pendingTechnicianApprovals,
    totalBookings,
    activeJobs,
    unassignedJobs,
    completedJobs,
    cancelledBookings,
    totalRevenue,
    pendingPayments,
    pendingPayouts,
    pendingComplaints,
  ];
}

class AdminJob extends Equatable {
  const AdminJob(
    this.id,
    this.customer,
    this.service,
    this.technician,
    this.status,
    this.amount, {
    this.bookingId,
    this.bookingStatus,
    this.scheduledAt,
    this.postalCode,
    this.locality,
    this.requiredSkills = const [],
  });
  final String id, customer, service, technician, status;
  final int amount;
  final String? bookingId, bookingStatus, postalCode, locality;
  final DateTime? scheduledAt;
  final List<String> requiredSkills;
  bool get isUnassigned => technician == 'Unassigned';
  bool get canAssign =>
      const {'Pending', 'Upcoming', 'Assigned'}.contains(status);
  @override
  List<Object?> get props => [
    id,
    customer,
    service,
    technician,
    status,
    amount,
    bookingId,
    bookingStatus,
    scheduledAt,
    postalCode,
    locality,
    requiredSkills,
  ];
  AdminJob copyWith({
    String? technician,
    String? status,
    DateTime? scheduledAt,
    String? bookingStatus,
  }) => AdminJob(
    id,
    customer,
    service,
    technician ?? this.technician,
    status ?? this.status,
    amount,
    bookingId: bookingId,
    bookingStatus: bookingStatus ?? this.bookingStatus,
    scheduledAt: scheduledAt ?? this.scheduledAt,
    postalCode: postalCode,
    locality: locality,
    requiredSkills: requiredSkills,
  );
}

class StaffMember extends Equatable {
  const StaffMember(
    this.id,
    this.name,
    this.role,
    this.skill,
    this.active,
    this.rating, [
    this.verificationStatus = 'APPROVED',
    this.documents = const [],
    this.serviceAreas = const [],
  ]);
  final String id, name, role, skill, verificationStatus;
  final bool active;
  final double rating;
  final List<TechnicianDocument> documents;
  final List<String> serviceAreas;
  bool get documentsApproved =>
      documents.isNotEmpty &&
      documents.every((document) => document.isApproved);
  @override
  List<Object?> get props => [
    id,
    name,
    role,
    skill,
    active,
    rating,
    verificationStatus,
    documents,
    serviceAreas,
  ];
  StaffMember copyWith({
    bool? active,
    String? verificationStatus,
    List<TechnicianDocument>? documents,
    List<String>? serviceAreas,
  }) => StaffMember(
    id,
    name,
    role,
    skill,
    active ?? this.active,
    rating,
    verificationStatus ?? this.verificationStatus,
    documents ?? this.documents,
    serviceAreas ?? this.serviceAreas,
  );

  StaffMember toggle() => copyWith(active: !active);
}

class TechnicianDocument extends Equatable {
  const TechnicianDocument({
    required this.id,
    required this.type,
    required this.status,
    this.rejectionReason,
    this.uploadedAt,
    this.reviewedAt,
  });

  final String id, type, status;
  final String? rejectionReason;
  final DateTime? uploadedAt, reviewedAt;

  bool get isApproved => status == 'APPROVED';
  bool get isPending => status == 'PENDING';

  TechnicianDocument copyWith({
    String? status,
    String? rejectionReason,
    DateTime? reviewedAt,
  }) => TechnicianDocument(
    id: id,
    type: type,
    status: status ?? this.status,
    rejectionReason: rejectionReason,
    uploadedAt: uploadedAt,
    reviewedAt: reviewedAt ?? this.reviewedAt,
  );

  @override
  List<Object?> get props => [
    id,
    type,
    status,
    rejectionReason,
    uploadedAt,
    reviewedAt,
  ];
}

class ManagedRecord extends Equatable {
  const ManagedRecord(
    this.id,
    this.title,
    this.subtitle, {
    this.active = true,
    this.status,
    this.metadata = const {},
  });
  final String id, title, subtitle;
  final bool active;
  final String? status;
  final Map<String, dynamic> metadata;

  ManagedRecord copyWith({
    String? title,
    String? subtitle,
    bool? active,
    String? status,
    Map<String, dynamic>? metadata,
  }) => ManagedRecord(
    id,
    title ?? this.title,
    subtitle ?? this.subtitle,
    active: active ?? this.active,
    status: status ?? this.status,
    metadata: metadata ?? this.metadata,
  );

  @override
  List<Object?> get props => [id, title, subtitle, active, status, metadata];
}

class AdminCategory extends Equatable {
  const AdminCategory({
    required this.id,
    required this.name,
    this.description,
    this.displayOrder = 0,
    this.active = true,
  });

  final String id, name;
  final String? description;
  final int displayOrder;
  final bool active;

  @override
  List<Object?> get props => [id, name, description, displayOrder, active];
}

class AdminServiceArea extends Equatable {
  const AdminServiceArea({
    required this.id,
    required this.name,
    required this.postalCodes,
    this.active = true,
  });

  final String id, name;
  final List<String> postalCodes;
  final bool active;

  @override
  List<Object?> get props => [id, name, postalCodes, active];
}
