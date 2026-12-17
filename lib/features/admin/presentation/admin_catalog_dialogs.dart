import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/dependency_injection.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../customer/domain/customer_models.dart' show formatInr;
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';
import 'admin_blocs.dart';

Future<void> showAdminServiceEditorDialog(
  BuildContext context, {
  ManagedRecord? existing,
}) async {
  final cubit = context.read<ManagementCubit>();
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AdminServiceEditorDialog(
      repo: sl<AdminRepository>(),
      existing: existing,
    ),
  );
  if (saved == true && context.mounted) {
    await cubit.reload();
  }
}

Future<void> showAdminCategoryEditorDialog(
  BuildContext context, {
  ManagedRecord? existing,
}) async {
  final cubit = context.read<ManagementCubit>();
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AdminCategoryEditorDialog(
      repo: sl<AdminRepository>(),
      existing: existing,
    ),
  );
  if (saved == true && context.mounted) {
    await cubit.reload();
  }
}

Future<void> showAdminServiceAreaEditorDialog(
  BuildContext context, {
  ManagedRecord? existing,
}) async {
  final cubit = context.read<ManagementCubit>();
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AdminServiceAreaEditorDialog(
      repo: sl<AdminRepository>(),
      existing: existing,
    ),
  );
  if (saved == true && context.mounted) {
    await cubit.reload();
  }
}

Future<void> showAdminTechnicianProfileDialog(
  BuildContext context,
  StaffMember member,
) async {
  final bloc = context.read<TechnicianManagementBloc>();
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AdminTechnicianProfileDialog(
      repo: sl<AdminRepository>(),
      member: member,
    ),
  );
  if (saved == true && context.mounted) {
    await bloc.reload();
  }
}

class _AdminServiceEditorDialog extends StatefulWidget {
  const _AdminServiceEditorDialog({required this.repo, this.existing});

  final AdminRepository repo;
  final ManagedRecord? existing;

  @override
  State<_AdminServiceEditorDialog> createState() =>
      _AdminServiceEditorDialogState();
}

class _AdminServiceEditorDialogState extends State<_AdminServiceEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _minPriceController;
  late final TextEditingController _maxPriceController;
  late final TextEditingController _taxRateController;
  late final TextEditingController _durationController;
  late final TextEditingController _skillsController;

  late String _pricingType;
  late bool _active;
  String? _categoryId;
  final Set<String> _selectedAreaIds = <String>{};

  bool _loadingMeta = true;
  bool _saving = false;
  String? _error;
  List<AdminCategory> _categories = const [];
  List<AdminServiceArea> _areas = const [];

  static String _editableNumber(num? value, {String fallback = ''}) {
    if (value == null) return fallback;
    return value == value.roundToDouble() ? '${value.round()}' : '$value';
  }

  @override
  void initState() {
    super.initState();
    final meta = widget.existing?.metadata ?? const <String, dynamic>{};
    _pricingType = '${meta['pricingType'] ?? 'FIXED'}'.toUpperCase() == 'RANGE'
        ? 'RANGE'
        : 'FIXED';
    _active = widget.existing?.active ?? true;
    _categoryId = meta['categoryId'] as String?;
    for (final areaId in meta['serviceAreaIds'] as List<dynamic>? ?? const []) {
      final text = '$areaId'.trim();
      if (text.isNotEmpty) _selectedAreaIds.add(text);
    }

    final initialBase = _editableNumber(
      meta['basePrice'] as num?,
      fallback: '499',
    );
    final initialMax = _editableNumber(meta['maxPrice'] as num?);
    final initialTax = _editableNumber(meta['taxRate'] as num?, fallback: '18');
    final initialDuration = _editableNumber(
      meta['durationMinutes'] as num?,
      fallback: '60',
    );
    final initialSkills =
        (meta['requiredSkills'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .join(', ');

    _nameController = TextEditingController(text: widget.existing?.title ?? '');
    _descriptionController = TextEditingController(
      text: meta['description'] as String? ?? '',
    );
    _minPriceController = TextEditingController(text: initialBase);
    _maxPriceController = TextEditingController(text: initialMax);
    _taxRateController = TextEditingController(text: initialTax);
    _durationController = TextEditingController(text: initialDuration);
    _skillsController = TextEditingController(text: initialSkills);

    _loadReferences();
  }

  Future<void> _loadReferences() async {
    setState(() {
      _loadingMeta = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.repo.serviceCategories(),
        widget.repo.serviceAreas(),
      ]);
      if (!mounted) return;
      final cats = results[0] as List<AdminCategory>;
      final areas = results[1] as List<AdminServiceArea>;
      setState(() {
        _categories = cats;
        _areas = areas;
        if (_categoryId == null || !cats.any((c) => c.id == _categoryId)) {
          _categoryId = cats.firstOrNull?.id;
        }
        _loadingMeta = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMeta = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingMeta = false;
        _error = 'Could not load categories and service areas.';
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _minPriceController.dispose();
    _maxPriceController.dispose();
    _taxRateController.dispose();
    _durationController.dispose();
    _skillsController.dispose();
    super.dispose();
  }

  String _previewText() {
    final base = double.tryParse(_minPriceController.text.trim()) ?? 0;
    final max = double.tryParse(_maxPriceController.text.trim());
    final tax = double.tryParse(_taxRateController.text.trim()) ?? 0;
    final duration = int.tryParse(_durationController.text.trim()) ?? 60;
    final priceLabel = _pricingType == 'RANGE' && max != null && max >= base
        ? '${formatInr(base)} – ${formatInr(max)}'
        : formatInr(base);
    final taxLabel = _editableNumber(tax);
    return '$priceLabel${tax > 0 ? ' + $taxLabel% tax' : ''} · $duration min';
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null || _categoryId!.isEmpty) {
      setState(() => _error = 'Create a service category first.');
      return;
    }
    final basePrice = double.parse(_minPriceController.text.trim());
    final maxPrice = _pricingType == 'RANGE'
        ? double.parse(_maxPriceController.text.trim())
        : null;
    final taxRate = double.tryParse(_taxRateController.text.trim()) ?? 0;
    final duration = int.parse(_durationController.text.trim());
    final skills = _skillsController.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repo.saveService(
        id: widget.existing?.id,
        categoryId: _categoryId!,
        name: _nameController.text.trim(),
        description: _descriptionController.text.trim(),
        pricingType: _pricingType,
        basePrice: basePrice,
        maxPrice: maxPrice,
        durationMinutes: duration,
        taxRate: taxRate,
        requiredSkills: skills,
        serviceAreaIds: _selectedAreaIds.toList(),
        active: _active,
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save service pricing.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      title: Text(editing ? 'Edit service & pricing' : 'Add service & pricing'),
      content: SizedBox(
        width: 460,
        child: _loadingMeta
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            : SingleChildScrollView(
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFEEEE),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: AppColors.error),
                          ),
                        ),
                      ],
                      if (_categories.isEmpty)
                        Card(
                          color: const Color(0xFFFFF4E5),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              'No categories found. Add a category under Service categories before publishing services.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        )
                      else
                        DropdownButtonFormField<String>(
                          initialValue: _categoryId,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                          ),
                          items: _categories
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c.id,
                                  child: Text(c.name),
                                ),
                              )
                              .toList(),
                          onChanged: _saving
                              ? null
                              : (value) => setState(() => _categoryId = value),
                        ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _nameController,
                        enabled: !_saving,
                        maxLength: 160,
                        decoration: const InputDecoration(
                          labelText: 'Service name',
                          hintText: 'AC deep service',
                          counterText: '',
                        ),
                        validator: (v) => (v ?? '').trim().length < 2
                            ? 'Enter at least 2 characters.'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _descriptionController,
                        enabled: !_saving,
                        minLines: 2,
                        maxLines: 3,
                        maxLength: 5000,
                        decoration: const InputDecoration(
                          labelText: 'Scope & description',
                          hintText:
                              'Inspect unit, clean coils, and verify cooling.',
                          counterText: '',
                        ),
                        validator: (v) => (v ?? '').trim().length < 10
                            ? 'Enter at least 10 characters.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Pricing type',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('Fixed price'),
                            selected: _pricingType == 'FIXED',
                            onSelected: _saving
                                ? null
                                : (_) => setState(() => _pricingType = 'FIXED'),
                          ),
                          ChoiceChip(
                            label: const Text('Price range'),
                            selected: _pricingType == 'RANGE',
                            onSelected: _saving
                                ? null
                                : (_) => setState(() => _pricingType = 'RANGE'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _minPriceController,
                              enabled: !_saving,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText: _pricingType == 'RANGE'
                                    ? 'Min price (₹)'
                                    : 'Price (₹)',
                              ),
                              validator: (v) {
                                final parsed = double.tryParse(
                                  (v ?? '').trim(),
                                );
                                if (parsed == null || parsed < 0) {
                                  return 'Enter valid amount.';
                                }
                                return null;
                              },
                            ),
                          ),
                          if (_pricingType == 'RANGE') ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextFormField(
                                controller: _maxPriceController,
                                enabled: !_saving,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Max price (₹)',
                                ),
                                validator: (v) {
                                  final max = double.tryParse((v ?? '').trim());
                                  final min =
                                      double.tryParse(
                                        _minPriceController.text.trim(),
                                      ) ??
                                      0;
                                  if (max == null || max < min) {
                                    return 'Must be >= min price.';
                                  }
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _taxRateController,
                              enabled: !_saving,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Tax (%)',
                              ),
                              validator: (v) {
                                final parsed = double.tryParse(
                                  (v ?? '').trim(),
                                );
                                if (parsed == null ||
                                    parsed < 0 ||
                                    parsed > 100) {
                                  return '0 to 100.';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _durationController,
                              enabled: !_saving,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Duration (min)',
                              ),
                              validator: (v) {
                                final parsed = int.tryParse((v ?? '').trim());
                                if (parsed == null || parsed < 1) {
                                  return 'Min 1 minute.';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.softPrimary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Customer view: ${_previewText()}',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _skillsController,
                        enabled: !_saving,
                        decoration: const InputDecoration(
                          labelText: 'Required skills (comma-separated)',
                          hintText: 'AC Technician',
                        ),
                      ),
                      if (_areas.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Service areas (leave empty for all active areas)',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _areas
                              .map(
                                (area) => FilterChip(
                                  label: Text(
                                    '${area.name} (${area.postalCodes.length})',
                                  ),
                                  selected: _selectedAreaIds.contains(area.id),
                                  onSelected: _saving
                                      ? null
                                      : (selected) => setState(() {
                                          if (selected) {
                                            _selectedAreaIds.add(area.id);
                                          } else {
                                            _selectedAreaIds.remove(area.id);
                                          }
                                        }),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Active for customer booking'),
                        value: _active,
                        onChanged: _saving
                            ? null
                            : (v) => setState(() => _active = v),
                      ),
                    ],
                  ),
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: (_saving || _loadingMeta || _categories.isEmpty)
              ? null
              : _save,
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

class _AdminCategoryEditorDialog extends StatefulWidget {
  const _AdminCategoryEditorDialog({required this.repo, this.existing});

  final AdminRepository repo;
  final ManagedRecord? existing;

  @override
  State<_AdminCategoryEditorDialog> createState() =>
      _AdminCategoryEditorDialogState();
}

class _AdminCategoryEditorDialogState
    extends State<_AdminCategoryEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _orderController;
  late bool _active;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final meta = widget.existing?.metadata ?? const <String, dynamic>{};
    _nameController = TextEditingController(text: widget.existing?.title ?? '');
    _descController = TextEditingController(
      text: meta['description'] as String? ?? '',
    );
    _orderController = TextEditingController(
      text: '${meta['displayOrder'] ?? 0}',
    );
    _active = widget.existing?.active ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _orderController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repo.saveCategory(
        id: widget.existing?.id,
        name: _nameController.text.trim(),
        description: _descController.text.trim(),
        displayOrder: int.tryParse(_orderController.text.trim()) ?? 0,
        active: _active,
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save category.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      title: Text(editing ? 'Edit category' : 'Add service category'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            TextFormField(
              controller: _nameController,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'Category name'),
              validator: (v) => (v ?? '').trim().length < 2
                  ? 'Enter at least 2 characters.'
                  : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _descController,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _orderController,
              enabled: !_saving,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Display order'),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              value: _active,
              onChanged: _saving ? null : (v) => setState(() => _active = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _AdminServiceAreaEditorDialog extends StatefulWidget {
  const _AdminServiceAreaEditorDialog({required this.repo, this.existing});

  final AdminRepository repo;
  final ManagedRecord? existing;

  @override
  State<_AdminServiceAreaEditorDialog> createState() =>
      _AdminServiceAreaEditorDialogState();
}

class _AdminServiceAreaEditorDialogState
    extends State<_AdminServiceAreaEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _pinsController;
  late bool _active;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final meta = widget.existing?.metadata ?? const <String, dynamic>{};
    final pins = (meta['postalCodes'] as List<dynamic>? ?? const [])
        .map((e) => '$e')
        .join(', ');
    _nameController = TextEditingController(text: widget.existing?.title ?? '');
    _pinsController = TextEditingController(text: pins);
    _active = widget.existing?.active ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pinsController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final pins = _pinsController.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repo.saveServiceArea(
        id: widget.existing?.id,
        name: _nameController.text.trim(),
        postalCodes: pins,
        active: _active,
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save service area.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      title: Text(editing ? 'Edit service area' : 'Add service area'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            TextFormField(
              controller: _nameController,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'Zone or city name'),
              validator: (v) => (v ?? '').trim().length < 2
                  ? 'Enter at least 2 characters.'
                  : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _pinsController,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'PIN codes (comma-separated)',
                hintText: '560001, 560025',
              ),
              validator: (v) {
                final pins = (v ?? '')
                    .split(',')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
                if (pins.isEmpty || pins.any((p) => p.length < 3)) {
                  return 'Enter one or more valid PIN codes.';
                }
                return null;
              },
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              value: _active,
              onChanged: _saving ? null : (v) => setState(() => _active = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _AdminTechnicianProfileDialog extends StatefulWidget {
  const _AdminTechnicianProfileDialog({required this.repo, required this.member});

  final AdminRepository repo;
  final StaffMember member;

  @override
  State<_AdminTechnicianProfileDialog> createState() =>
      _AdminTechnicianProfileDialogState();
}

class _AdminTechnicianProfileDialogState
    extends State<_AdminTechnicianProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _skillsController;
  final Set<String> _selectedAreaIds = <String>{};
  List<AdminServiceArea> _areas = const [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _skillsController = TextEditingController(text: widget.member.skill);
    _loadAreas();
  }

  Future<void> _loadAreas() async {
    try {
      final areas = await widget.repo.serviceAreas();
      if (!mounted) return;
      setState(() {
        _areas = areas;
        for (final area in areas) {
          if (widget.member.serviceAreas.contains(area.name)) {
            _selectedAreaIds.add(area.id);
          }
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _skillsController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final skills = _skillsController.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repo.updateTechnicianProfile(
        widget.member.id,
        skills: skills,
        serviceAreaIds: _selectedAreaIds.toList(),
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not update technician profile.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Configure ${widget.member.name}'),
      content: SizedBox(
        width: 420,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            : Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      ),
                    TextFormField(
                      controller: _skillsController,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                        labelText: 'Skills (comma-separated)',
                      ),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? 'Enter at least one skill.'
                          : null,
                    ),
                    if (_areas.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Assigned service areas',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _areas
                            .map(
                              (area) => FilterChip(
                                label: Text(area.name),
                                selected: _selectedAreaIds.contains(area.id),
                                onSelected: _saving
                                    ? null
                                    : (selected) => setState(() {
                                        if (selected) {
                                          _selectedAreaIds.add(area.id);
                                        } else {
                                          _selectedAreaIds.remove(area.id);
                                        }
                                      }),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: (_saving || _loading) ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
