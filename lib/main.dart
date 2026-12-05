import 'import 'package:material_ui/material_ui.dart';
';

import 'data/session_store.dart';
import 'screens/dashboard_screen.dart';
import 'screens/login_screen.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = await SessionStore.load();
  runApp(SesmaliteApp(initialSession: session));
}

class SesmaliteApp extends StatefulWidget {
  const SesmaliteApp({super.key, required this.initialSession});

  final AppSession? initialSession;

  @override
  State<SesmaliteApp> createState() => _SesmaliteAppState();
}

class _SesmaliteAppState extends State<SesmaliteApp> {
  late AppSession? _session = widget.initialSession;

  void _onSignedIn(AppSession session) {
    setState(() => _session = session);
  }

  Future<void> _onSignedOut() async {
    await SessionStore.clear();
    if (mounted) setState(() => _session = null);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SESMALite',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: _session == null
          ? LoginScreen(onSignedIn: _onSignedIn)
          : DashboardScreen(session: _session!, onSignedOut: _onSignedOut),
    );
  }
}
