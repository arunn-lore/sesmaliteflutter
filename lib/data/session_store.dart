import 'package:shared_preferences/shared_preferences.dart';

class AppSession {
  const AppSession({
    required this.employeeId,
    required this.role,
    required this.token,
    required this.serverHost,
  });

  final String employeeId;
  final String role;
  final String token;
  final String serverHost;

  AppSession copyWith({String? serverHost}) => AppSession(
        employeeId: employeeId,
        role: role,
        token: token,
        serverHost: serverHost ?? this.serverHost,
      );
}

class SessionStore {
  static const _employeeIdKey = 'employee_id';
  static const _roleKey = 'role';
  static const _tokenKey = 'access_token';
  static const _serverHostKey = 'server_host';

  static Future<AppSession?> load() async {
    final preferences = await SharedPreferences.getInstance();
    final employeeId = preferences.getString(_employeeIdKey);
    final role = preferences.getString(_roleKey);
    final token = preferences.getString(_tokenKey);
    final serverHost = preferences.getString(_serverHostKey);
    if (employeeId == null ||
        role == null ||
        token == null ||
        serverHost == null ||
        token.isEmpty) {
      return null;
    }

    return AppSession(
      employeeId: employeeId,
      role: role,
      token: token,
      serverHost: serverHost,
    );
  }

  static Future<void> save(AppSession session) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_employeeIdKey, session.employeeId);
    await preferences.setString(_roleKey, session.role);
    await preferences.setString(_tokenKey, session.token);
    await preferences.setString(_serverHostKey, session.serverHost);
  }

  static Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_employeeIdKey);
    await preferences.remove(_roleKey);
    await preferences.remove(_tokenKey);
    await preferences.remove(_serverHostKey);
  }
}
