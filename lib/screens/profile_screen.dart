import 'package:flutter/material.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<Object?> _profile;

  @override
  void initState() {
    super.initState();
    _profile = _loadProfile();
  }

  Future<Object?> _loadProfile() =>
      widget.api.getModuleData('profile', widget.session);

  void _reload() => setState(() => _profile = _loadProfile());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Object?>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ProfileError(
            message: snapshot.error.toString(),
            onRetry: _reload,
          );
        }

        final fields = _flattenProfile(snapshot.data);
        if (fields.isEmpty) {
          return _ProfileError(
            message: 'No profile information is available for this account.',
            onRetry: _reload,
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF207FC1), Color(0xFF17659B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 27,
                    backgroundColor: Colors.white,
                    child: Icon(
                      Icons.person_rounded,
                      color: AppTheme.primary,
                      size: 30,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _profileName(fields) ?? widget.session.employeeId,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${widget.session.employeeId} · ${widget.session.role}',
                          style: const TextStyle(
                            color: Color(0xFFDCEFFA),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh profile',
                    onPressed: _reload,
                    color: Colors.white,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Personal and employment details',
              style: TextStyle(
                color: AppTheme.ink,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 9),
            Card(
              child: Column(
                children: [
                  for (var index = 0; index < fields.length; index++) ...[
                    if (index > 0) const Divider(height: 1, indent: 16),
                    ListTile(
                      dense: true,
                      title: Text(
                        _humanize(fields[index].key),
                        style: const TextStyle(
                          color: AppTheme.muted,
                          fontSize: 12,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          fields[index].value,
                          style: const TextStyle(
                            color: AppTheme.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  List<MapEntry<String, String>> _flattenProfile(Object? value) {
    final fields = <MapEntry<String, String>>[];
    void visit(Object? item) {
      if (item is Map) {
        for (final entry in item.entries) {
          final key = entry.key.toString();
          final child = entry.value;
          if (child is Map || child is List) {
            visit(child);
          } else if (child != null &&
              child.toString().trim().isNotEmpty &&
              !_isPrivateField(key)) {
            fields.add(MapEntry(key, child.toString()));
          }
        }
      } else if (item is List) {
        for (final child in item) {
          visit(child);
        }
      }
    }

    visit(value);
    return fields;
  }

  bool _isPrivateField(String key) {
    final normalized = key.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
    return normalized.contains('password') ||
        normalized.contains('token') ||
        normalized.contains('secret');
  }

  String? _profileName(List<MapEntry<String, String>> fields) {
    for (final entry in fields) {
      final key = entry.key.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
      if (key == 'name' || key == 'employeename' || key == 'teachername') {
        return entry.value;
      }
    }
    return null;
  }

  String _humanize(String value) {
    final separated = value
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (match) => '${match[1]} ${match[2]}',
        )
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .trim();
    if (separated.isEmpty) return value;
    return separated[0].toUpperCase() + separated.substring(1);
  }
}

class _ProfileError extends StatelessWidget {
  const _ProfileError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.person_off_outlined,
              size: 40,
              color: AppTheme.muted,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            FilledButton.tonal(
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
