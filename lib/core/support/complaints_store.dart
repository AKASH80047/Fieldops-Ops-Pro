import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../network/rtdb_sync_service.dart';
import '../theme/app_theme.dart';

const String kSupportPhone = '+91 1800-419-2400';
const String kSupportEmail = 'support@fieldopspro.in';

const List<String> kCustomerComplaintCategories = [
  'Service quality issue',
  'Technician late/no-show',
  'Extra charges/Billing issue',
  'Technician behaviour',
  'Other',
];

const List<String> kTechnicianIssueCategories = [
  'Customer not responding / wrong address',
  'Payment / payout issue',
  'Customer behaviour issue',
  'App / booking assignment problem',
  'Other',
];

const List<String> kComplaintStatuses = ['Open', 'In Progress', 'Resolved'];

class ComplaintTicket {
  const ComplaintTicket({
    required this.ticketId,
    required this.raisedById,
    required this.raisedByName,
    required this.raisedByRole,
    required this.contactPhone,
    required this.contactEmail,
    required this.bookingId,
    required this.category,
    required this.description,
    this.attachmentUrl,
    required this.status,
    this.adminRemark,
    required this.createdAt,
    required this.slaDeadline,
  });

  final String ticketId;
  final String raisedById;
  final String raisedByName;
  final String raisedByRole; // 'customer' | 'technician'
  final String contactPhone;
  final String contactEmail;
  final String bookingId;
  final String category;
  final String description;
  final String? attachmentUrl;
  final String status; // 'Open' | 'In Progress' | 'Resolved'
  final String? adminRemark;
  final DateTime createdAt;
  final DateTime slaDeadline;

  Duration get slaRemaining => slaDeadline.difference(DateTime.now());
  bool get isUrgentSla =>
      status != 'Resolved' && slaRemaining.inMinutes < 240; // < 4 hours

  ComplaintTicket copyWith({
    String? status,
    String? adminRemark,
  }) => ComplaintTicket(
    ticketId: ticketId,
    raisedById: raisedById,
    raisedByName: raisedByName,
    raisedByRole: raisedByRole,
    contactPhone: contactPhone,
    contactEmail: contactEmail,
    bookingId: bookingId,
    category: category,
    description: description,
    attachmentUrl: attachmentUrl,
    status: status ?? this.status,
    adminRemark: adminRemark ?? this.adminRemark,
    createdAt: createdAt,
    slaDeadline: slaDeadline,
  );

  Map<String, dynamic> toJson() => {
    'ticketId': ticketId,
    'raisedById': raisedById,
    'raisedByName': raisedByName,
    'raisedByRole': raisedByRole,
    'contactPhone': contactPhone,
    'contactEmail': contactEmail,
    'bookingId': bookingId,
    'category': category,
    'description': description,
    'attachmentUrl': attachmentUrl,
    'status': status,
    'adminRemark': adminRemark,
    'createdAt': createdAt.toIso8601String(),
    'slaDeadline': slaDeadline.toIso8601String(),
  };

  factory ComplaintTicket.fromJson(Map<String, dynamic> json) =>
      ComplaintTicket(
        ticketId: '${json['ticketId'] ?? ''}',
        raisedById: '${json['raisedById'] ?? ''}',
        raisedByName: '${json['raisedByName'] ?? ''}',
        raisedByRole: '${json['raisedByRole'] ?? 'customer'}',
        contactPhone: '${json['contactPhone'] ?? kSupportPhone}',
        contactEmail: '${json['contactEmail'] ?? kSupportEmail}',
        bookingId: '${json['bookingId'] ?? 'General'}',
        category: '${json['category'] ?? 'Other'}',
        description: '${json['description'] ?? ''}',
        attachmentUrl: json['attachmentUrl'] as String?,
        status: '${json['status'] ?? 'Open'}',
        adminRemark: json['adminRemark'] as String?,
        createdAt:
            DateTime.tryParse('${json['createdAt'] ?? ''}') ?? DateTime.now(),
        slaDeadline:
            DateTime.tryParse('${json['slaDeadline'] ?? ''}') ??
            DateTime.now().add(const Duration(hours: 24)),
      );
}

class ComplaintsStore {
  ComplaintsStore._();
  static final ComplaintsStore instance = ComplaintsStore._();
  static const _storage = FlutterSecureStorage();
  static const _storageKey = 'complaints_tickets_v1';

  final ValueNotifier<List<ComplaintTicket>> tickets = ValueNotifier([
    ComplaintTicket(
      ticketId: 'TKT-1042',
      raisedById: 'demo-customer',
      raisedByName: 'Alex Morgan',
      raisedByRole: 'customer',
      contactPhone: '+91 98100 11223',
      contactEmail: 'alex@fieldops.io',
      bookingId: 'FO-1842',
      category: 'Technician late/no-show',
      description: 'Technician arrived 45 minutes past the scheduled slot.',
      status: 'Open',
      createdAt: DateTime.now().subtract(const Duration(hours: 21)),
      slaDeadline: DateTime.now().add(const Duration(hours: 3)),
    ),
    ComplaintTicket(
      ticketId: 'TKT-1039',
      raisedById: 'demo-tech',
      raisedByName: 'Rahul Sharma',
      raisedByRole: 'technician',
      contactPhone: '+91 98765 43210',
      contactEmail: 'rahul.tech@fieldops.io',
      bookingId: 'FO-1844',
      category: 'Customer not responding / wrong address',
      description:
          'Customer phone is unreachable at the pin location; need alternate contact.',
      status: 'In Progress',
      adminRemark: 'Support team is calling the customer to confirm gate entry.',
      createdAt: DateTime.now().subtract(const Duration(hours: 6)),
      slaDeadline: DateTime.now().add(const Duration(hours: 18)),
    ),
    ComplaintTicket(
      ticketId: 'TKT-1028',
      raisedById: 'demo-customer',
      raisedByName: 'Alex Morgan',
      raisedByRole: 'customer',
      contactPhone: '+91 98100 11223',
      contactEmail: 'alex@fieldops.io',
      bookingId: 'FO-1831',
      category: 'Extra charges/Billing issue',
      description: 'Spare part charge appeared twice on receipt.',
      status: 'Resolved',
      adminRemark: 'Duplicate line item refunded to original payment mode.',
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
      slaDeadline: DateTime.now().subtract(const Duration(days: 1)),
    ),
  ]);

  int get openCount =>
      tickets.value.where((t) => t.status == 'Open').length;

  Future<void> restore() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        final loaded = decoded
            .whereType<Map<String, dynamic>>()
            .map(ComplaintTicket.fromJson)
            .toList();
        if (loaded.isNotEmpty) tickets.value = loaded;
      }
    } catch (_) {
      // Keep default seed tickets if storage is unavailable (e.g. widget tests).
    }
    final remote = await RtdbSyncService.instance.getMap('complaints');
    if (remote != null && remote.isNotEmpty) {
      final loaded = remote.values
          .whereType<Map>()
          .map((e) => ComplaintTicket.fromJson(Map<String, dynamic>.from(e)))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (loaded.isNotEmpty) tickets.value = loaded;
    }
  }

  Future<void> _persist() async {
    try {
      await _storage.write(
        key: _storageKey,
        value: jsonEncode([for (final t in tickets.value) t.toJson()]),
      );
    } catch (_) {
      // Ignore storage failures in test environments without platform channels.
    }
  }

  ComplaintTicket addTicket({
    required String raisedById,
    required String raisedByName,
    required String raisedByRole,
    required String contactPhone,
    required String contactEmail,
    required String bookingId,
    required String category,
    required String description,
    String? attachmentUrl,
  }) {
    final now = DateTime.now();
    final nextNum = 1043 + tickets.value.length;
    final ticket = ComplaintTicket(
      ticketId: 'TKT-$nextNum',
      raisedById: raisedById,
      raisedByName: raisedByName,
      raisedByRole: raisedByRole,
      contactPhone: contactPhone,
      contactEmail: contactEmail,
      bookingId: bookingId.trim().isEmpty ? 'General' : bookingId.trim(),
      category: category,
      description: description.trim(),
      attachmentUrl: attachmentUrl,
      status: 'Open',
      createdAt: now,
      slaDeadline: now.add(const Duration(hours: 24)),
    );
    tickets.value = [ticket, ...tickets.value];
    unawaited(_persist());
    unawaited(
      RtdbSyncService.instance.put(
        'complaints/${ticket.ticketId}',
        ticket.toJson(),
      ),
    );
    return ticket;
  }

  void updateTicket(
    String ticketId, {
    required String status,
    required String adminRemark,
  }) {
    final cleanRemark =
        adminRemark.trim().isEmpty ? null : adminRemark.trim();
    tickets.value = [
      for (final t in tickets.value)
        if (t.ticketId == ticketId)
          t.copyWith(status: status, adminRemark: cleanRemark)
        else
          t,
    ];
    unawaited(_persist());
    unawaited(
      RtdbSyncService.instance.patch('complaints/$ticketId', {
        'status': status,
        'adminRemark': cleanRemark,
      }),
    );
  }
}

Future<void> launchSupportAction(
  BuildContext context, {
  required String scheme,
  required String value,
  required String label,
}) async {
  await Clipboard.setData(ClipboardData(text: value));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('$label copied ($scheme:$value)'),
    ),
  );
}

String formatSlaCountdown(ComplaintTicket ticket) {
  if (ticket.status == 'Resolved') return 'Resolved';
  final rem = ticket.slaRemaining;
  if (rem.isNegative) return 'SLA Breached';
  final hours = rem.inHours;
  final mins = rem.inMinutes.remainder(60);
  return '${hours}h ${mins}m left';
}

Color complaintStatusColor(String status) => switch (status) {
  'Resolved' => AppColors.success,
  'In Progress' => AppColors.warning,
  _ => AppColors.error,
};

class SupportContactCard extends StatelessWidget {
  const SupportContactCard({
    super.key,
    this.assuranceText = 'All complaints will be resolved within 24 hours.',
  });

  final String assuranceText;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_outlined,
                        size: 15,
                        color: AppColors.success,
                      ),
                      SizedBox(width: 6),
                      Text(
                        '24-Hour SLA Guarantee',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              assuranceText,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 10),
            _SupportContactTile(
              icon: Icons.call_outlined,
              label: 'Helpline Phone',
              value: kSupportPhone,
              actionLabel: 'Call',
              color: primary,
              onTap: () => launchSupportAction(
                context,
                scheme: 'tel',
                value: kSupportPhone,
                label: 'Helpline',
              ),
            ),
            const SizedBox(height: 8),
            _SupportContactTile(
              icon: Icons.mail_outline_rounded,
              label: 'Support Email',
              value: kSupportEmail,
              actionLabel: 'Email',
              color: primary,
              onTap: () => launchSupportAction(
                context,
                scheme: 'mailto',
                value: kSupportEmail,
                label: 'Support email',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportContactTile extends StatelessWidget {
  const _SupportContactTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.actionLabel,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String actionLabel;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color.withValues(alpha: .06),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: color.withValues(alpha: .18)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: color.withValues(alpha: .28)),
              ),
              child: Text(
                actionLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
