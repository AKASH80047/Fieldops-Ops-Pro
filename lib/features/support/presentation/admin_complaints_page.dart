import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/support/complaints_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';

/// Admin "Help & Complaints" resolution panel with role/status filters,
/// 24-hour SLA countdown, and View / Resolve modal.
class AdminHelpComplaintsPage extends StatefulWidget {
  const AdminHelpComplaintsPage({super.key});

  @override
  State<AdminHelpComplaintsPage> createState() =>
      _AdminHelpComplaintsPageState();
}

class _AdminHelpComplaintsPageState extends State<AdminHelpComplaintsPage> {
  String _roleFilter = 'All'; // All | Customer Complaints | Technician Help Desk
  String _statusFilter = 'All'; // All | Open | In Progress | Resolved

  @override
  Widget build(BuildContext context) => AppShell(
    title: 'Help & Complaints',
    backLocation: '/admin',
    child: ValueListenableBuilder<List<ComplaintTicket>>(
      valueListenable: ComplaintsStore.instance.tickets,
      builder: (context, allTickets, _) {
        final filtered = allTickets.where((t) {
          final roleOk = switch (_roleFilter) {
            'Customer Complaints' => t.raisedByRole == 'customer',
            'Technician Help Desk' => t.raisedByRole == 'technician',
            _ => true,
          };
          final statusOk = _statusFilter == 'All' || t.status == _statusFilter;
          return roleOk && statusOk;
        }).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final tab in const [
                    'All',
                    'Customer Complaints',
                    'Technician Help Desk',
                  ]) ...[
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(tab),
                        selected: _roleFilter == tab,
                        onSelected: (_) => setState(() => _roleFilter = tab),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final st in const [
                    'All',
                    'Open',
                    'In Progress',
                    'Resolved',
                  ]) ...[
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(st),
                        selected: _statusFilter == st,
                        onSelected: (_) => setState(() => _statusFilter = st),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              const Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(Icons.check_circle_outline),
                  title: Text('No matching tickets'),
                  subtitle: Text('Try changing the role or status filter.'),
                ),
              )
            else
              for (final ticket in filtered) ...[
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(
                      color: ticket.isUrgentSla
                          ? AppColors.error
                          : AppColors.border,
                      width: ticket.isUrgentSla ? 1.5 : 1,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              ticket.ticketId,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusPill(
                              ticket.raisedByRole == 'customer'
                                  ? 'Customer'
                                  : 'Technician',
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const Spacer(),
                            StatusPill(
                              ticket.status,
                              color: complaintStatusColor(ticket.status),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${ticket.raisedByName} · ${ticket.category}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 15,
                              color: ticket.isUrgentSla
                                  ? AppColors.error
                                  : AppColors.muted,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'SLA: ${formatSlaCountdown(ticket)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: ticket.isUrgentSla
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: ticket.isUrgentSla
                                    ? AppColors.error
                                    : AppColors.muted,
                              ),
                            ),
                            const Spacer(),
                            FilledButton.tonal(
                              onPressed: () =>
                                  _openResolveModal(context, ticket),
                              child: const Text('View / Resolve'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
          ],
        );
      },
    ),
  );

  Future<void> _openResolveModal(
    BuildContext context,
    ComplaintTicket ticket,
  ) async {
    var status = ticket.status;
    final remarkController = TextEditingController(
      text: ticket.adminRemark ?? '',
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            20 + MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${ticket.ticketId} · ${ticket.category}',
                        style: Theme.of(sheet).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheet),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                Text(
                  'Raised by ${ticket.raisedByName} (${ticket.raisedByRole}) · Booking ${ticket.bookingId}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 10),
                Text(
                  ticket.description,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.ink,
                    height: 1.4,
                  ),
                ),
                if (ticket.attachmentUrl != null) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(ticket.attachmentUrl!),
                      height: 140,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Text(
                        'Attached image unavailable on this device',
                        style: TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => launchSupportAction(
                          sheet,
                          scheme: 'tel',
                          value: ticket.contactPhone,
                          label: 'Phone',
                        ),
                        icon: const Icon(Icons.call_outlined, size: 18),
                        label: const Text('Call'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => launchSupportAction(
                          sheet,
                          scheme: 'mailto',
                          value: ticket.contactEmail,
                          label: 'Email',
                        ),
                        icon: const Icon(Icons.mail_outline, size: 18),
                        label: const Text('Email'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Update Status'),
                  items: kComplaintStatuses
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheetState(() => status = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: remarkController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Admin Remark / Resolution Note',
                    hintText: 'Add resolution notes visible to user…',
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          ComplaintsStore.instance.updateTicket(
                            ticket.ticketId,
                            status: status,
                            adminRemark: remarkController.text,
                          );
                          Navigator.pop(sheet);
                        },
                        child: const Text('Save'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          ComplaintsStore.instance.updateTicket(
                            ticket.ticketId,
                            status: 'Resolved',
                            adminRemark: remarkController.text,
                          );
                          Navigator.pop(sheet);
                        },
                        child: const Text('Mark as Resolved'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    remarkController.dispose();
  }
}
