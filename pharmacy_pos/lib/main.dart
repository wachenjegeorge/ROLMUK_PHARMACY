import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'services/auth_service.dart';
import 'api/api_client.dart';
import 'theme.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final authService = AuthService();
  await authService.loadFromStorage();

  // Hand the navigator key to ApiClient so 401s can bounce to /login.
  ApiClient.navigatorKey = navigatorKey;

  runApp(
    ChangeNotifierProvider(
      create: (_) => authService,
      child: MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rolmuk Pharmacy POS',
      navigatorKey: navigatorKey,
      theme: AppTheme.lightTheme,
      initialRoute: context.watch<AuthService>().isLoggedIn ? '/dashboard' : '/login',
      routes: {
        '/login': (context) => LoginScreen(),
        '/dashboard': (context) => DashboardScreen(),
      },
    );
  }
}