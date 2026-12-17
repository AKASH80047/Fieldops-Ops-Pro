import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFFBFAFF), AppColors.background],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Positioned(
                top: -125,
                right: -95,
                child: Container(
                  width: 300,
                  height: 300,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        primary.withValues(alpha: .22),
                        primary.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -110,
                left: -115,
                child: Container(
                  width: 270,
                  height: 270,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: primary.withValues(alpha: .07),
                  ),
                ),
              ),
            LayoutBuilder(
              builder: (context, constraints) {
                final desktop = constraints.maxWidth >= 1000;
                final card = _AuthCard(child: child);
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    desktop ? 40 : 22,
                    desktop ? 28 : 24,
                    desktop ? 40 : 22,
                    20 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight > 56
                          ? constraints.maxHeight - 56
                          : 0,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: desktop ? 1180 : 480,
                        ),
                        child: desktop
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  const Expanded(child: _AuthWebHero()),
                                  const SizedBox(width: 64),
                                  SizedBox(width: 480, child: card),
                                ],
                              )
                            : child,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    ),
    );
  }
}

class _AuthCard extends StatelessWidget {
  const _AuthCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(28),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1A432A91),
          blurRadius: 48,
          offset: Offset(0, 22),
        ),
      ],
    ),
    child: Material(
      color: Colors.white.withValues(alpha: .96),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(36), child: child),
    ),
  );
}

class _AuthWebHero extends StatelessWidget {
  const _AuthWebHero();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(40),
              border: Border.all(color: colors.primary.withValues(alpha: .15)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 17,
                  color: colors.primary,
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    'AI-assisted field service operations',
                    style: TextStyle(
                      color: colors.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Text(
            'One workspace.\nEvery service visit.',
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w900,
              height: 1.05,
              letterSpacing: -1.2,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Connect customers, field technicians and operations teams with live updates from booking to completion.',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 17,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 30),
          const Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _FeaturePoint(
                icon: Icons.radar_rounded,
                title: 'Live job tracking',
                subtitle: 'Status, location and progress in one view',
              ),
              _FeaturePoint(
                icon: Icons.verified_user_outlined,
                title: 'Verified workforce',
                subtitle: 'Skills, eKYC and approvals built in',
              ),
              _FeaturePoint(
                icon: Icons.insights_rounded,
                title: 'Operations analytics',
                subtitle: 'Jobs, revenue and performance trends',
              ),
              _FeaturePoint(
                icon: Icons.devices_rounded,
                title: 'Works everywhere',
                subtitle: 'Responsive on desktop, tablet and mobile',
              ),
            ],
          ),
          const SizedBox(height: 28),
          const Row(
            children: [
              _TrustMetric(value: '3', label: 'role-based workspaces'),
              _MetricDivider(),
              _TrustMetric(value: '24/7', label: 'service visibility'),
              _MetricDivider(),
              _TrustMetric(value: '1', label: 'shared workflow'),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeaturePoint extends StatelessWidget {
  const _FeaturePoint({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 250,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TrustMetric extends StatelessWidget {
  const _TrustMetric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Flexible(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w900,
            fontSize: 18,
          ),
        ),
        Text(
          label,
          maxLines: 2,
          style: const TextStyle(color: AppColors.muted, fontSize: 11),
        ),
      ],
    ),
  );
}

class _MetricDivider extends StatelessWidget {
  const _MetricDivider();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 18),
    child: SizedBox(height: 42, child: VerticalDivider()),
  );
}

class AuthBrand extends StatelessWidget {
  const AuthBrand({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Color.lerp(primary, Colors.white, .22) ?? primary;
    return Row(
      children: [
        Container(
          width: compact ? 40 : 46,
          height: compact ? 40 : 46,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [primary, secondary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: primary.withValues(alpha: .22),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(Icons.hub_rounded, color: Colors.white),
        ),
      const SizedBox(width: 12),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'FieldOps',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 19,
              color: AppColors.ink,
            ),
          ),
          Text(
            'PRO',
            style: TextStyle(
              letterSpacing: 2,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: secondary,
            ),
          ),
        ],
      ),
    ],
    );
  }
}

class AuthField extends StatelessWidget {
  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    this.icon,
    this.password = false,
    this.visible = false,
    this.onVisibility,
    this.validator,
    this.onChanged,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onFieldSubmitted,
  });
  final String label;
  final TextEditingController controller;
  final IconData? icon;
  final bool password, visible;
  final VoidCallback? onVisibility;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onFieldSubmitted;
  @override
  Widget build(BuildContext c) => TextFormField(
    controller: controller,
    obscureText: password && !visible,
    validator: validator,
    onChanged: onChanged,
    keyboardType: keyboardType,
    textInputAction: textInputAction,
    autofillHints: autofillHints,
    onFieldSubmitted: onFieldSubmitted,
    textCapitalization: TextCapitalization.none,
    autocorrect: false,
    enableSuggestions: !password,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: icon == null ? null : Icon(icon, color: AppColors.muted),
      suffixIcon: password
          ? IconButton(
              tooltip: visible ? 'Hide password' : 'Show password',
              onPressed: onVisibility,
              icon: Icon(
                visible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppColors.muted,
              ),
            )
          : null,
    ),
  );
}
