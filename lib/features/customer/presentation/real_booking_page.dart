import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/dependency_injection.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/presentation/auth_session.dart';
import '../data/customer_repository.dart';
import '../domain/customer_models.dart';
import 'customer_blocs.dart';

final customerBookingsVersion = ValueNotifier<int>(0);
final customerSelectedAddressId = ValueNotifier<String?>(null);

String formatBookingLocalTime(DateTime value) {
  final d = value.toLocal();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour12 = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
  final minute = d.minute.toString().padLeft(2, '0');
  final period = d.hour >= 12 ? 'PM' : 'AM';
  return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year} · $hour12:$minute $period';
}

Future<CustomerAddress?> showAddAddressDialog(
  BuildContext context,
  CustomerRepository repo, {
  CustomerAddress? initial,
}) => showDialog<CustomerAddress>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _AddAddressDialog(repo: repo, initial: initial),
);

class _AddAddressDialog extends StatefulWidget {
  const _AddAddressDialog({required this.repo, this.initial});

  final CustomerRepository repo;
  final CustomerAddress? initial;

  @override
  State<_AddAddressDialog> createState() => _AddAddressDialogState();
}

class _AddAddressDialogState extends State<_AddAddressDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelController;
  late final TextEditingController _line1Controller;
  late final TextEditingController _line2Controller;
  late final TextEditingController _cityController;
  late final TextEditingController _stateController;
  late final TextEditingController _postalCodeController;
  var _saving = false;
  var _sessionExpired = false;
  String? _dialogError;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _labelController = TextEditingController(text: initial?.label ?? 'Home');
    _line1Controller = TextEditingController(text: initial?.line1 ?? '');
    _line2Controller = TextEditingController(text: initial?.line2 ?? '');
    _cityController = TextEditingController(text: initial?.city ?? '');
    _stateController = TextEditingController(text: initial?.state ?? '');
    _postalCodeController = TextEditingController(
      text: initial?.postalCode ?? '',
    );
  }

  @override
  void dispose() {
    _labelController.dispose();
    _line1Controller.dispose();
    _line2Controller.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _postalCodeController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _dialogError = null;
      _sessionExpired = false;
    });
    try {
      final line2 = _line2Controller.text.trim().isEmpty
          ? null
          : _line2Controller.text.trim();
      final value = widget.initial == null
          ? await widget.repo.createAddress(
              label: _labelController.text.trim(),
              line1: _line1Controller.text.trim(),
              line2: line2,
              city: _cityController.text.trim(),
              state: _stateController.text.trim(),
              postalCode: _postalCodeController.text.trim(),
            )
          : await widget.repo.updateAddress(
              widget.initial!.id,
              label: _labelController.text.trim(),
              line1: _line1Controller.text.trim(),
              line2: line2,
              city: _cityController.text.trim(),
              state: _stateController.text.trim(),
              postalCode: _postalCodeController.text.trim(),
            );
      if (mounted) Navigator.pop(context, value);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _sessionExpired = e.status == 401;
        _dialogError = e.status == 401
            ? 'Your session expired. Sign in again to save this address.'
            : e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _dialogError =
            'Could not save address. Check your connection and retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.initial == null ? 'Add service address' : 'Edit service address',
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_dialogError != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEEEE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _dialogError!,
                        style: const TextStyle(
                          color: AppColors.error,
                          fontSize: 13,
                        ),
                      ),
                      if (_sessionExpired)
                        TextButton(
                          onPressed: () {
                            Navigator.pop(context);
                            authSession.signOut();
                          },
                          child: const Text('Sign in again'),
                        ),
                    ],
                  ),
                ),
              ],
              Wrap(
                spacing: 6,
                children: ['Home', 'Work', 'Other']
                    .map(
                      (preset) => ChoiceChip(
                        label: Text(preset),
                        selected: _labelController.text.trim() == preset,
                        onSelected: _saving
                            ? null
                            : (_) => setState(
                                () => _labelController.text = preset,
                              ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _labelController,
                enabled: !_saving,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: 'Label',
                  hintText: 'Home',
                  counterText: '',
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Enter an address label.'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _line1Controller,
                enabled: !_saving,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'House / street address',
                  counterText: '',
                ),
                validator: (value) => (value ?? '').trim().length < 3
                    ? 'Enter at least 3 characters.'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _line2Controller,
                enabled: !_saving,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Apartment / landmark (optional)',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _cityController,
                enabled: !_saving,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'City',
                  counterText: '',
                ),
                validator: (value) => (value ?? '').trim().length < 2
                    ? 'Enter a valid city.'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _stateController,
                enabled: !_saving,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'State',
                  counterText: '',
                ),
                validator: (value) => (value ?? '').trim().length < 2
                    ? 'Enter a valid state.'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _postalCodeController,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: '6-digit PIN code',
                  hintText: '560001',
                ),
                validator: (value) =>
                    RegExp(r'^\d{6}$').hasMatch((value ?? '').trim())
                    ? null
                    : 'Enter a valid 6-digit PIN code.',
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

class RealBookingPage extends StatefulWidget {
  const RealBookingPage({
    super.key,
    this.initialService,
    this.initialServiceItem,
  });

  final String? initialService;
  final ServiceItem? initialServiceItem;

  @override
  State<RealBookingPage> createState() => _RealBookingPageState();
}

class RealBookingHistoryPanel extends StatefulWidget {
  const RealBookingHistoryPanel({super.key});
  @override
  State<RealBookingHistoryPanel> createState() =>
      _RealBookingHistoryPanelState();
}

class _RealBookingHistoryPanelState extends State<RealBookingHistoryPanel> {
  late final BookingHistoryBloc _bloc;

  @override
  void initState() {
    super.initState();
    _bloc = BookingHistoryBloc(sl<CustomerRepository>())..add(HistoryLoaded());
    customerBookingsVersion.addListener(_onBookingsChanged);
  }

  void _onBookingsChanged() {
    if (mounted) _bloc.add(HistoryLoaded());
  }

  @override
  void dispose() {
    customerBookingsVersion.removeListener(_onBookingsChanged);
    _bloc.close();
    super.dispose();
  }

  Future<void> _refresh() async {
    final nextState = _bloc.stream.firstWhere((state) => !state.loading);
    _bloc.add(HistoryLoaded());
    await nextState;
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _bloc,
    child: BlocBuilder<BookingHistoryBloc, HistoryState>(
      builder: (context, state) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'My bookings',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh bookings',
                    onPressed: state.loading
                        ? null
                        : () => _bloc.add(HistoryLoaded()),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children:
                      [
                            'All',
                            'Upcoming',
                            'In progress',
                            'Completed',
                            'Cancelled',
                          ]
                          .map(
                            (x) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(x),
                                selected: state.filter == x,
                                onSelected: (_) =>
                                    _bloc.add(HistoryFiltered(x)),
                              ),
                            ),
                          )
                          .toList(),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: _buildBody(context, state),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buildBody(BuildContext context, HistoryState state) {
    if (state.loading && state.all.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.all.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          Icon(
            state.sessionExpired
                ? Icons.lock_clock_outlined
                : Icons.cloud_off_outlined,
            size: 46,
            color: AppColors.muted,
          ),
          const SizedBox(height: 12),
          Text(
            state.error!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          if (state.sessionExpired)
            Center(
              child: FilledButton(
                onPressed: authSession.signOut,
                child: const Text('Sign in again'),
              ),
            )
          else
            Center(
              child: FilledButton.icon(
                onPressed: () => _bloc.add(HistoryLoaded()),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ),
        ],
      );
    }

    final rows = state.visible;
    if (rows.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          const Icon(
            Icons.event_available_outlined,
            size: 48,
            color: AppColors.primary,
          ),
          const SizedBox(height: 12),
          Text(
            state.filter == 'All'
                ? 'No bookings yet.'
                : 'No ${state.filter.toLowerCase()} bookings.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'Your confirmed service visits will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton.icon(
              onPressed: () => context.push('/customer/booking'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Book a service'),
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: rows.length + (state.error != null ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (state.error != null && index == 0) {
          return Card(
            color: const Color(0xFFFFEEEE),
            child: ListTile(
              title: Text(
                state.error!,
                style: const TextStyle(color: AppColors.error),
              ),
              trailing: TextButton(
                onPressed: state.sessionExpired
                    ? authSession.signOut
                    : () => _bloc.add(HistoryLoaded()),
                child: Text(state.sessionExpired ? 'Sign in' : 'Retry'),
              ),
            ),
          );
        }
        final item = rows[state.error != null ? index - 1 : index];
        final statusColor = switch (item.status) {
          'Completed' => AppColors.success,
          'Cancelled' => AppColors.error,
          'In progress' => AppColors.secondary,
          _ => AppColors.primary,
        };
        final whenText = item.scheduledAt == null
            ? item.date
            : formatBookingLocalTime(item.scheduledAt!);
        return Card(
          child: ListTile(
            onTap: () => context.push('/customer/details', extra: item),
            leading: CircleAvatar(
              backgroundColor: AppColors.softPrimary,
              child: const Icon(
                Icons.home_repair_service_outlined,
                color: AppColors.primary,
              ),
            ),
            title: Text(
              item.service,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              '$whenText\n'
              'ID: ${item.id} · ${formatInr(item.totalAmount)}'
              '${item.address != null ? ' · PIN ${item.address!.postalCode}' : ''}',
            ),
            isThreeLine: true,
            trailing: StatusPill(item.displayStatus, color: statusColor),
          ),
        );
      },
    );
  }
}

class _RealBookingPageState extends State<RealBookingPage> {
  final repo = sl<CustomerRepository>();
  final instructions = TextEditingController();
  final _random = Random.secure();

  bool loading = true;
  bool sessionExpired = false;
  String? loadError;
  String? error;
  String? errorCode;
  bool errorSessionExpired = false;

  List<ServiceCategoryItem> _categories = const [];
  List<ServiceItem> _services = const [];
  List<CustomerAddress> _addresses = const [];

  ServiceItem? service;
  CustomerAddress? address;
  DateTime? scheduledAt;
  String problemLocation = 'Home';
  CustomerBooking? confirmed;
  String? requestKey;
  bool submitting = false;
  int step = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      loadError = null;
      sessionExpired = false;
    });
    try {
      final categoriesFuture = repo.categories();
      final servicesFuture = repo.services();
      final addressesFuture = repo.addresses();

      final categories = await categoriesFuture;
      final services = await servicesFuture;
      final addresses = await addressesFuture;

      ServiceItem? initialMatch = widget.initialServiceItem;
      String? initialNotice;
      final initial = widget.initialService?.trim();
      if (initialMatch == null && initial != null && initial.isNotEmpty) {
        initialMatch = services
            .where((x) => x.id == initial || x.name == initial)
            .firstOrNull;
        if (initialMatch == null && _looksLikeUuid(initial)) {
          try {
            initialMatch = await repo.serviceById(initial);
          } on ApiException catch (e) {
            if (e.status == 401) rethrow;
            initialNotice =
                'The selected service is unavailable. Please choose a service.';
          }
        } else if (initialMatch == null) {
          initialNotice =
              'Choose the available service that best matches "$initial".';
        }
      }

      if (!mounted) return;
      setState(() {
        _categories = categories;
        _services = services;
        _addresses = addresses;
        if (initialMatch != null) {
          service = initialMatch;
          if (!_services.any((x) => x.id == initialMatch!.id)) {
            _services = [initialMatch, ..._services];
          }
          step = 1;
        }
        if (initialNotice != null) {
          error = initialNotice;
        }
        final preferredAddressId = customerSelectedAddressId.value;
        if (preferredAddressId != null) {
          address = addresses
              .where((x) => x.id == preferredAddressId)
              .firstOrNull;
        }
        address ??= addresses.length == 1 ? addresses.first : null;
        loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        sessionExpired = e.status == 401;
        loadError = e.status == 401
            ? 'Your session expired. Please sign in again.'
            : e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'Could not load booking details.';
      });
    }
  }

  static bool _looksLikeUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(value);

  String _newIdempotencyKey() {
    final randomPart = List.generate(
      12,
      (_) => _random.nextInt(16).toRadixString(16),
    ).join();
    return 'booking-${DateTime.now().microsecondsSinceEpoch}-$randomPart';
  }

  @override
  void dispose() {
    instructions.dispose();
    super.dispose();
  }

  void _handleBack() {
    if (confirmed != null) {
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/customer?tab=bookings');
      }
      return;
    }
    if (submitting) return;
    if (step > 0) {
      setState(() {
        step--;
        error = null;
        errorCode = null;
        errorSessionExpired = false;
      });
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/customer');
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: confirmed != null || (step == 0 && !submitting),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _handleBack();
    },
    child: AppShell(
      title: confirmed == null ? 'Book a service' : 'Booking confirmed',
      backLocation: '/customer',
      onBack: _handleBack,
      child: confirmed != null
          ? _confirmation()
          : loading
          ? const Center(child: CircularProgressIndicator())
          : loadError != null
          ? _loadError()
          : Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'STEP ${step + 1} OF 4',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: .8,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${(step + 1) * 25}%',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: (step + 1) / 4,
                      minHeight: 7,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    [
                      'Choose a service',
                      'Service address',
                      'Appointment time',
                      'Review booking',
                    ][step],
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      'Select the service that best matches your problem.',
                      'Choose where our verified professional should visit.',
                      'Pick a convenient time and describe the issue clearly.',
                      'Check pricing and visit details before confirmation.',
                    ][step],
                    style: const TextStyle(
                      color: AppColors.muted,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (error != null) _errorCard(),
                  Expanded(
                    child: switch (step) {
                      0 => _servicesStep(),
                      1 => _addressesStep(),
                      2 => _scheduleStep(),
                      _ => _reviewStep(),
                    },
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    label: step == 3
                        ? (submitting ? 'Confirming…' : 'Confirm booking')
                        : 'Continue',
                    loading: submitting,
                    onPressed: submitting || !_canContinue ? null : _continue,
                  ),
                ],
              ),
            ),
    ),
  );

  Widget _servicesStep() {
    if (_services.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No services are currently available.'),
            const SizedBox(height: 12),
            TextButton(onPressed: _load, child: const Text('Refresh')),
          ],
        ),
      );
    }

    final categorizedIds = _categories.map((c) => c.id).toSet();
    final categorizedNames = _categories.map((c) => c.name).toSet();
    final uncategorized = _services
        .where(
          (item) =>
              (item.categoryId == null ||
                  !categorizedIds.contains(item.categoryId)) &&
              !categorizedNames.contains(item.category),
        )
        .toList();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final category in _categories) ...[
            if (_services.any(
              (x) =>
                  x.categoryId == category.id ||
                  (x.categoryId == null && x.category == category.name),
            ))
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text(
                  category.name,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            for (final item in _services.where(
              (x) =>
                  x.categoryId == category.id ||
                  (x.categoryId == null && x.category == category.name),
            ))
              _serviceCard(item),
          ],
          if (uncategorized.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.only(top: 8, bottom: 4),
              child: Text(
                'Other services',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            for (final item in uncategorized) _serviceCard(item),
          ],
        ],
      ),
    );
  }

  Widget _serviceCard(ServiceItem item) {
    final selected = service?.id == item.id;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: selected ? AppColors.softPrimary : Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
          width: selected ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => setState(() {
          service = item;
          requestKey = null;
          error = null;
          errorCode = null;
        }),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : AppColors.softPrimary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  _serviceIcon(item.name),
                  color: selected ? Colors.white : AppColors.primary,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_off_rounded,
                          color: selected ? AppColors.primary : AppColors.muted,
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      children: [
                        _metaChip(item.priceLabel, Icons.payments_outlined),
                        _metaChip(
                          '${item.minutes} min',
                          Icons.schedule_rounded,
                        ),
                        _metaChip(
                          item.isRangePricing ? 'Price range' : 'Fixed price',
                          Icons.sell_outlined,
                        ),
                      ],
                    ),
                    if (item.description != null &&
                        item.description!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        item.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.muted,
                          height: 1.35,
                        ),
                      ),
                    ],
                    if (item.taxRate > 0) ...[
                      const SizedBox(height: 5),
                      Text(
                        '+ ${item.taxRate}% tax calculated at review',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaChip(String label, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .85),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.muted),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  IconData _serviceIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('ac')) return Icons.ac_unit_rounded;
    if (lower.contains('leak') || lower.contains('plumb')) {
      return Icons.plumbing_rounded;
    }
    if (lower.contains('electric')) return Icons.electrical_services_rounded;
    if (lower.contains('clean')) return Icons.cleaning_services_rounded;
    if (lower.contains('washing')) return Icons.local_laundry_service_rounded;
    return Icons.home_repair_service_rounded;
  }

  Widget _addressesStep() {
    final selectedUnsupported =
        address != null &&
        service != null &&
        !service!.supportsPostalCode(address!.postalCode);
    return ListView(
      children: [
        if (_addresses.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('Add a service address with your 6-digit PIN code.'),
          ),
        if (selectedUnsupported)
          Card(
            color: const Color(0xFFFFF4E5),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                '${service!.name} is not available at PIN ${address!.postalCode}. Choose or add an address in a covered PIN code.',
                style: const TextStyle(color: AppColors.ink),
              ),
            ),
          ),
        for (final item in _addresses) ...[
          () {
            final supported =
                service?.supportsPostalCode(item.postalCode) ?? true;
            return Card(
              child: ListTile(
                onTap: () => setState(() {
                  address = item;
                  customerSelectedAddressId.value = item.id;
                  requestKey = null;
                  error = null;
                  errorCode = null;
                }),
                leading: Icon(
                  address?.id == item.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: supported ? AppColors.primary : AppColors.error,
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.label,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    StatusPill(
                      'PIN ${item.postalCode}',
                      color: supported ? AppColors.primary : AppColors.error,
                    ),
                    IconButton(
                      tooltip: 'Edit address',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _editAddress(item),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                  ],
                ),
                subtitle: Text(
                  supported
                      ? item.formatted
                      : '${item.formatted}\nNot covered for ${service!.name}',
                ),
                isThreeLine: !supported,
              ),
            );
          }(),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _editAddress(null),
          icon: const Icon(Icons.add_location_alt_outlined),
          label: const Text('Add new address'),
        ),
      ],
    );
  }

  Widget _scheduleStep() {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final quickSlots = [
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 8, 0),
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9, 0),
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 10, 0),
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 11, 30),
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 14, 0),
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 17, 0),
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 19, 0),
    ];
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.event_outlined,
                color: AppColors.primary,
              ),
              title: Text(
                scheduledAt == null
                    ? 'Select date and time'
                    : formatBookingLocalTime(scheduledAt!),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: const Text(
                'Requested local appointment time. Confirmation follows once a technician accepts or is assigned.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickSchedule,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Quick options (local time)',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: quickSlots
                .map(
                  (slot) => ChoiceChip(
                    label: Text(formatBookingLocalTime(slot)),
                    selected: scheduledAt == slot,
                    onSelected: (_) => setState(() {
                      scheduledAt = slot;
                      requestKey = null;
                      error = null;
                      errorCode = null;
                    }),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 14),
          const Text(
            'Where is the problem?',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['Home', 'Office', 'Other place']
                .map(
                  (location) => ChoiceChip(
                    label: Text(location),
                    selected: problemLocation == location,
                    onSelected: (_) => setState(() {
                      problemLocation = location;
                      requestKey = null;
                    }),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: instructions,
            maxLength: 2000,
            maxLines: 4,
            minLines: 3,
            onChanged: (_) => setState(() => requestKey = null),
            decoration: const InputDecoration(
              labelText: 'Describe the problem *',
              hintText: 'What happened, where it is, and when it started',
              helperText: 'Add at least 10 characters for a better diagnosis.',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _reviewStep() {
    final selectedService = service!;
    return ListView(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  selectedService.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Estimated duration: ${selectedService.minutes} min',
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.schedule_outlined,
                      size: 18,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${formatBookingLocalTime(scheduledAt!)} (local time)',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(address!.formatted)),
                  ],
                ),
                if (instructions.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.notes_outlined,
                        size: 18,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Problem location: $problemLocation'),
                            const SizedBox(height: 3),
                            Text(instructions.text.trim()),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                const Divider(height: 28),
                Text(
                  selectedService.isRangePricing
                      ? 'Price range: ${selectedService.priceLabel}\nStarting estimate: ${formatInr(selectedService.basePriceAmount)}'
                      : 'Service price: ${formatInr(selectedService.basePriceAmount)}',
                ),
                if (selectedService.taxRate > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Tax (${selectedService.taxRate}%): ${formatInr(selectedService.estimatedTaxAmount)}',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Estimated total: ${formatInr(selectedService.estimatedTotalAmount)}',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ],
                const SizedBox(height: 6),
                const Text(
                  'Final subtotal, tax and total are confirmed by the server. Availability is confirmed after technician acceptance or assignment.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  bool get _canContinue => switch (step) {
    0 => service != null,
    1 =>
      address != null &&
          service != null &&
          service!.supportsPostalCode(address!.postalCode),
    2 =>
      scheduledAt != null &&
          scheduledAt!.isAfter(DateTime.now()) &&
          instructions.text.trim().length >= 10,
    _ => true,
  };

  Future<void> _continue() async {
    if (submitting) return;
    setState(() {
      error = null;
      errorCode = null;
      errorSessionExpired = false;
    });
    if (step < 3) {
      setState(() => step++);
      return;
    }
    if (scheduledAt == null || !scheduledAt!.isAfter(DateTime.now())) {
      setState(() {
        errorCode = 'INVALID_SCHEDULE';
        error = 'Choose an appointment time in the future.';
      });
      return;
    }
    if (address == null ||
        service == null ||
        !service!.supportsPostalCode(address!.postalCode)) {
      setState(() {
        errorCode = 'SERVICE_AREA_UNAVAILABLE';
        error =
            'This service is not available at PIN ${address?.postalCode ?? ''}.';
      });
      return;
    }
    requestKey ??= _newIdempotencyKey();
    setState(() => submitting = true);
    try {
      final result = await repo.createBooking(
        service: service!,
        address: address!,
        scheduledAt: scheduledAt!,
        instructions:
            'Problem location: $problemLocation\n${instructions.text.trim()}',
        idempotencyKey: requestKey!,
      );
      if (!mounted) return;
      customerBookingsVersion.value++;
      setState(() => confirmed = result);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        errorCode = e.code;
        errorSessionExpired = e.status == 401;
        error = e.status == 401
            ? 'Your session expired. Sign in again, then retry with these details.'
            : e.code == 'SERVICE_AREA_UNAVAILABLE'
            ? '${e.message} (PIN ${address!.postalCode}).'
            : e.message;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          error =
              'Booking could not be confirmed. Check your connection and retry.';
        });
      }
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final candidateInitial = scheduledAt ?? now.add(const Duration(days: 1));
    final initialDate = candidateInitial.isBefore(today)
        ? today
        : candidateInitial;
    final date = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
      initialDate: initialDate,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: scheduledAt == null
          ? const TimeOfDay(hour: 10, minute: 0)
          : TimeOfDay.fromDateTime(scheduledAt!),
    );
    if (time == null || !mounted) return;
    final value = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      requestKey = null;
      errorCode = null;
      if (!value.isAfter(DateTime.now())) {
        error = 'Choose an appointment time in the future.';
        scheduledAt = null;
      } else {
        error = null;
        scheduledAt = value;
      }
    });
  }

  Future<void> _editAddress(CustomerAddress? initial) async {
    final saved = await showAddAddressDialog(context, repo, initial: initial);
    if (saved != null && mounted) {
      customerSelectedAddressId.value = saved.id;
      setState(() {
        _addresses = [saved, ..._addresses.where((x) => x.id != saved.id)];
        address = saved;
        requestKey = null;
        error = null;
        errorCode = null;
      });
    }
  }

  Widget _confirmation() {
    final booking = confirmed!;
    final bookingAddress = booking.address ?? address;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Icon(
          Icons.check_circle_rounded,
          size: 72,
          color: AppColors.success,
        ),
        const SizedBox(height: 12),
        const Text(
          'Your booking is confirmed',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        Text(
          'Status: ${booking.displayStatus} · Request saved on server',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Booking ID: ${booking.id}',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                Text(
                  booking.service,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (booking.scheduledAt != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(formatBookingLocalTime(booking.scheduledAt!)),
                  ),
                if (bookingAddress != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(bookingAddress.formatted),
                  ),
                const Divider(height: 28),
                if (booking.subtotalAmount != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'Subtotal: ${formatInr(booking.subtotalAmount!)}',
                    ),
                  ),
                if (booking.taxAmount != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('Tax: ${formatInr(booking.taxAmount!)}'),
                  ),
                Text(
                  'Total: ${formatInr(booking.totalAmount)}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        AppButton(
          label: 'View my bookings',
          onPressed: () {
            customerBookingsVersion.value++;
            context.go('/customer?tab=bookings');
          },
        ),
        const SizedBox(height: 10),
        AppButton(
          label: 'Back to home',
          outlined: true,
          onPressed: () {
            customerBookingsVersion.value++;
            context.go('/customer');
          },
        ),
      ],
    );
  }

  Widget _loadError() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            sessionExpired
                ? Icons.lock_clock_outlined
                : Icons.cloud_off_outlined,
            size: 48,
            color: AppColors.muted,
          ),
          const SizedBox(height: 12),
          Text(
            loadError ?? 'Could not load booking details.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          if (sessionExpired)
            FilledButton(
              onPressed: authSession.signOut,
              child: const Text('Sign in again'),
            )
          else
            FilledButton(onPressed: _load, child: const Text('Retry')),
        ],
      ),
    ),
  );

  Widget _errorCard() => Card(
    color: const Color(0xFFFFEEEE),
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(error!, style: const TextStyle(color: AppColors.error)),
          if (errorSessionExpired ||
              errorCode == 'SERVICE_AREA_UNAVAILABLE' ||
              errorCode == 'INVALID_SCHEDULE')
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  if (errorSessionExpired) {
                    authSession.signOut();
                  } else if (errorCode == 'SERVICE_AREA_UNAVAILABLE') {
                    setState(() {
                      step = 1;
                      error = null;
                      errorCode = null;
                    });
                  } else if (errorCode == 'INVALID_SCHEDULE') {
                    setState(() {
                      step = 2;
                      error = null;
                      errorCode = null;
                    });
                  }
                },
                child: Text(
                  errorSessionExpired
                      ? 'Sign in again'
                      : errorCode == 'SERVICE_AREA_UNAVAILABLE'
                      ? 'Change address'
                      : 'Change time',
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
