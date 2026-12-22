import 'package:field_ops_pro/app/dependency_injection.dart';
import 'package:field_ops_pro/core/theme/app_theme.dart';
import 'package:field_ops_pro/features/technician/domain/technician_job.dart';
import 'package:field_ops_pro/features/technician/presentation/technician_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('technician must add before-photo evidence to continue', (
    tester,
  ) async {
    await sl.reset();
    configureDependencies();
    addTearDown(sl.reset);

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const TechnicianJobPage(
            job: TechnicianJob(
              'FO-1844',
              'Priya Singh',
              'Kitchen leak repair',
              '11 Lake View Road',
              '01:30 PM',
              'Pending',
              'Normal',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: appTheme(), routerConfig: router),
    );
    await tester.pumpAndSettle();

    for (var step = 0; step < 3; step++) {
      await tester.ensureVisible(find.text('Save & continue'));
      await tester.tap(find.text('Save & continue'));
      await tester.pumpAndSettle();
    }

    expect(find.text('Before photos'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save & continue'));
    await tester.pump();
    expect(
      find.text('Add at least one before photo to continue.'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Add before photos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add before photos'));
    await tester.pumpAndSettle();
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Choose from gallery'), findsOneWidget);
  });
}
