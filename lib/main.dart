import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'app/app.dart';
import 'app/dependency_injection.dart';
import 'core/network/api_client.dart';
import 'core/theme/app_theme.dart';
import 'core/notifications/firebase_messaging_service.dart';
import 'core/support/complaints_store.dart';
import 'features/auth/presentation/auth_session.dart';
import 'features/auth/domain/user_role.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ApiConfig.validateForRelease();
  await FirebaseMessagingService.initialize();
  configureDependencies();
  await restoreAppPalette();
  await ComplaintsStore.instance.restore();
  await authSession.restore(sl<TokenStore>(), sl<ApiClient>());
  _restoreWebDemoRole();
  await FirebaseMessagingService.bindAuthenticatedSession(
    authSession,
    sl<ApiClient>(),
  );
  runApp(const FieldOpsApp());
}

void _restoreWebDemoRole() {
  if (!kIsWeb || !ApiConfig.useMocks || authSession.role != null) return;
  final requestedRole = Uri.base.queryParameters['demoRole']?.toLowerCase();
  final role = switch (requestedRole) {
    'customer' => UserRole.customer,
    'technician' || 'tech' => UserRole.technician,
    'admin' || 'manager' => UserRole.manager,
    _ => null,
  };
  if (role != null) authSession.signIn(role);
}
