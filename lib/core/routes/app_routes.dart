import 'package:flutter/material.dart';

import '../../screens/auth/login_screen.dart';
import '../../screens/dashboard/dashboard_screen.dart';
import '../../screens/enquiry/enquiry_screen.dart';
import '../../screens/splash/splash_screen.dart';

/// AppRoutes centrally registers all route names and page builders.
class AppRoutes {
  AppRoutes._();

  static const String splash = '/';
  static const String login = '/login';
  static const String dashboard = '/dashboard';

  /// The enquiry form behind a QR code: /enquiry?t=<code>. Open to anyone.
  static const String enquiry = '/enquiry';

  /// Lets the app leave for the login screen from anywhere when a sign-in ends.
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  static Map<String, WidgetBuilder> get routes => {
    splash: (context) => const SplashScreen(),
    login: (context) => const LoginScreen(),
    dashboard: (context) => const DashboardScreen(),
  };

  /// The page a web address opens on. An enquiry QR code opens its form on
  /// its own, without the splash screen's sign-in; any other address starts
  /// at the splash screen as before.
  static List<Route<dynamic>> initialRoutes(String name) {
    final uri = Uri.tryParse(name);
    if (uri != null && uri.path == enquiry) return [enquiryRoute(uri, name)];
    final builders = routes;
    return [
      MaterialPageRoute(builder: builders[splash]!, settings: const RouteSettings(name: splash)),
      if (name != splash && builders[name] != null)
        MaterialPageRoute(builder: builders[name]!, settings: RouteSettings(name: name)),
    ];
  }

  /// Addresses not in [routes]: the enquiry form with its code.
  static Route<dynamic>? generate(RouteSettings settings) {
    final uri = Uri.tryParse(settings.name ?? '');
    if (uri == null || uri.path != enquiry) return null;
    return enquiryRoute(uri, settings.name!);
  }

  static Route<dynamic> enquiryRoute(Uri uri, String name) => MaterialPageRoute(
    settings: RouteSettings(name: name),
    builder: (context) => EnquiryScreen(token: uri.queryParameters['t'] ?? ''),
  );
}
