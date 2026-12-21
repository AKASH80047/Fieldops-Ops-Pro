import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/support/complaints_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';

/// Shared Help & Support / Help Desk screen for Customer and Technician.
class RoleHelpSupportPage extends StatefulWidget {
  const RoleHelpSupportPage({
    super.key,
    required this.role,
    this.initialBookingId,
    this.bookingOptions = const ['FO-1842', 'FO-1844', 'FO-1831'],
    this.userId = 'demo-user',
    this.userName = 'Alex Morgan',
    this.userPhone = '+91 98100 11223',
    this.userEmail = 'alex@fieldops.io',
    this.backLocation = '/customer',
  });

  final String role; // 'customer' | 'technician'
  final String? initialBookingId;
  final List<String> bookingOptions;
  final String userId;
  final String userName;
  final String userPhone;
  final String userEmail;
  final String backLocation;

  @override
  State<RoleHelpSupportPage> createState() => _RoleHelpSupportPageState();
}

class _RoleHelpSupportPageState extends State<RoleHelpSupportPage> {
  final _formKey = GlobalKey<FormState>();
  final _descController = TextEditingController();
  late String _bookingId;
  late String _category;
  String? _attachmentPath;

  bool get _isCustomer => widget.role == 'customer';
  List<String> get _categories => _isCustomer
      ? kCustomerComplaintCategories
      : kTechnicianIssueCategories;

  @override
  void initState() {
    super.initState();
    _bookingId =
        widget.initialBookingId ??
        (widget.bookingOptions.isNotEmpty
            ? widget.bookingOptions.first
            : 'General');
    _category = _categories.first;
  }

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 75,
      );
      if (file != null && mounted) {
        setState(() => _attachmentPath = file.path);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open gallery on this device')),
      );
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final ticket = ComplaintsStore.instance.addTicket(
      raisedById: widget.userId,
      raisedByName: widget.userName,
      raisedByRole: widget.role,
      contactPhone: widget.userPhone,
      contactEmail: widget.userEmail,
      bookingId: _bookingId,
      category: _category,
      description: _descController.text,
      attachmentUrl: _attachmentPath,
    );
    _descController.clear();
    setState(() => _attachmentPath = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Ticket ${ticket.ticketId} submitted. Our team will respond within 24 hours.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _isCustomer ? 'Help & Support' : 'Technician Help Desk';
    final formTitle = _isCustomer ? 'Raise a Complaint' : 'Submit Issue';
    final listTitle = _isCustomer ? 'My Complaints' : 'My Tickets';

    return AppShell(
      title: title,
      backLocation: widget.backLocation,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          SupportContactCard(
            assuranceText: _isCustomer
                ? 'All complaints will be resolved within 24 hours.'
                : '24-hour response guarantee for all technician support issues.',
          ),
          const SizedBox(height: 16),
          SectionTitle(formTitle),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: widget.bookingOptions.contains(_bookingId)
                          ? _bookingId
                          : 'General',
                      decoration: const InputDecoration(
                        labelText: 'Booking ID',
                        prefixIcon: Icon(Icons.confirmation_number_outlined),
                      ),
                      items: [
                        ...widget.bookingOptions,
                        if (!widget.bookingOptions.contains('General'))
                          'General',
                      ]
                          .map(
                            (id) => DropdownMenuItem(value: id, child: Text(id)),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) setState(() => _bookingId = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Issue Category',
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                      items: _categories
                          .map(
                            (cat) => DropdownMenuItem(
                              value: cat,
                              child: Text(cat, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) setState(() => _category = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _descController,
                      minLines: 3,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'Description *',
                        hintText: 'Describe the issue clearly…',
                        alignLabelWithHint: true,
                      ),
                      validator: (v) => (v == null || v.trim().length < 8)
                          ? 'Please enter at least 8 characters'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: _pickPhoto,
                          icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                          label: Text(
                            _attachmentPath == null
                                ? 'Upload photo (optional)'
                                : 'Photo attached',
                          ),
                        ),
                        if (_attachmentPath != null) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Remove photo',
                            onPressed: () =>
                                setState(() => _attachmentPath = null),
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      label: _isCustomer ? 'Submit complaint' : 'Submit issue',
                      icon: Icons.send_rounded,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          SectionTitle(listTitle),
          const SizedBox(height: 8),
          ValueListenableBuilder<List<ComplaintTicket>>(
            valueListenable: ComplaintsStore.instance.tickets,
            builder: (context, allTickets, _) {
              final mine = allTickets
                  .where((t) => t.raisedByRole == widget.role)
                  .toList();
              if (mine.isEmpty) {
                return const Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(Icons.inbox_outlined),
                    title: Text('No tickets yet'),
                    subtitle: Text('Submitted tickets will appear here.'),
                  ),
                );
              }
              return Column(
                children: [
                  for (final ticket in mine) ...[
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '${ticket.ticketId} · ${ticket.bookingId}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const Spacer(),
                                StatusPill(
                                  ticket.status,
                                  color: complaintStatusColor(ticket.status),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ticket.category,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Theme.of(context).colorScheme.primary,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ticket.description,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 13,
                              ),
                            ),
                            if (ticket.adminRemark != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Admin remark: ${ticket.adminRemark}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
