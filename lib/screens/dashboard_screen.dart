import 'package:flutter/material.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../models/app_module.dart';
import '../theme/app_theme.dart';
import 'module_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.session,
    required this.onSignedOut,
  });

  final AppSession session;
  final Future<void> Function() onSignedOut;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _api = SesmaliteApi();
  List<String> _permissions = const [];
  String? _menuError;
  bool _loadingMenu = false;
  AppModule? _selectedModule;

  List<AppModule> get _availableModules =>
      appModules.where((module) => module.isAllowed(_permissions)).toList();

  @override
  void initState() {
    super.initState();
    _loadMenu();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _loadMenu() async {
    setState(() {
      _loadingMenu = true;
      _menuError = null;
    });
    try {
      final permissions = await _api.getTeacherMenu(widget.session);
      if (!mounted) return;
      setState(() => _permissions = permissions);
    } on SesmaliteApiException catch (error) {
      if (mounted) setState(() => _menuError = error.message);
    } finally {
      if (mounted) setState(() => _loadingMenu = false);
    }
  }

  void _openModule(AppModule? module) {
    Navigator.of(context).pop();
    setState(() => _selectedModule = module);
  }

  Future<void> _signOut() async {
    Navigator.of(context).pop();
    await widget.onSignedOut();
  }

  @override
  Widget build(BuildContext context) {
    final module = _selectedModule;
    return Scaffold(
      appBar: AppBar(
        title: Text(module?.title ?? 'Dashboard'),
        actions: [
          if (_loadingMenu)
            const Padding(
              padding: EdgeInsets.only(right: 18),
              child: Center(
                child: SizedBox.square(
                  dimension: 19,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Refresh menu',
              onPressed: _loadMenu,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      drawer: _AppDrawer(
        session: widget.session,
        modules: _availableModules,
        selectedId: module?.id,
        onHome: () => _openModule(null),
        onSelectModule: _openModule,
        onSignOut: _signOut,
      ),
      body: module == null
          ? _DashboardHome(
              session: widget.session,
              modules: _availableModules,
              menuError: _menuError,
              loadingMenu: _loadingMenu,
              onRetry: _loadMenu,
              onSelectModule: (selected) =>
                  setState(() => _selectedModule = selected),
            )
          : ModuleScreen(module: module, session: widget.session),
    );
  }
}

class _AppDrawer extends StatelessWidget {
  const _AppDrawer({
    required this.session,
    required this.modules,
    required this.selectedId,
    required this.onHome,
    required this.onSelectModule,
    required this.onSignOut,
  });

  final AppSession session;
  final List<AppModule> modules;
  final String? selectedId;
  final VoidCallback onHome;
  final ValueChanged<AppModule?> onSelectModule;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<AppModule>>{};
    for (final module in modules) {
      groups.putIfAbsent(module.group, () => []).add(module);
    }
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF207FC1), Color(0xFF17659B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 25,
                    backgroundColor: Colors.white,
                    child: Text(
                      session.employeeId.isEmpty ? 'S' : session.employeeId[0],
                      style: const TextStyle(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.employeeId,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          session.role,
                          style: const TextStyle(
                            color: Color(0xFFDCEFFA),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.home_outlined),
              title: const Text('Dashboard'),
              selected: selectedId == null,
              onTap: onHome,
            ),
            const Divider(height: 8),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: groups.entries.map((entry) {
                  return ExpansionTile(
                    initiallyExpanded: entry.value.any(
                      (module) => module.id == selectedId,
                    ),
                    leading: Icon(_groupIcon(entry.key)),
                    title: Text(entry.key),
                    children: entry.value.map((module) {
                      return ListTile(
                        contentPadding: const EdgeInsets.only(
                          left: 58,
                          right: 16,
                        ),
                        leading: Icon(module.icon, color: module.color),
                        title: Text(module.title),
                        selected: selectedId == module.id,
                        onTap: () => onSelectModule(module),
                      );
                    }).toList(),
                  );
                }).toList(),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: const Text('Sign out'),
              onTap: onSignOut,
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text(
                'SESMALite 1.2.9',
                style: TextStyle(color: AppTheme.muted, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _groupIcon(String group) {
    return switch (group) {
      'School' => Icons.school_outlined,
      'Operations' => Icons.business_center_outlined,
      'SpecialMe' => Icons.auto_awesome_outlined,
      'Transport' => Icons.directions_bus_outlined,
      _ => Icons.person_outline,
    };
  }
}

class _DashboardHome extends StatelessWidget {
  const _DashboardHome({
    required this.session,
    required this.modules,
    required this.menuError,
    required this.loadingMenu,
    required this.onRetry,
    required this.onSelectModule,
  });

  final AppSession session;
  final List<AppModule> modules;
  final String? menuError;
  final bool loadingMenu;
  final VoidCallback onRetry;
  final ValueChanged<AppModule> onSelectModule;

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<AppModule>>{};
    for (final module in modules) {
      groups.putIfAbsent(module.group, () => []).add(module);
    }
    AppModule? profileModule;
    for (final module in modules) {
      if (module.id == 'profile') {
        profileModule = module;
        break;
      }
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      children: [
        _WelcomeCard(
          session: session,
          onViewProfile: profileModule == null
              ? null
              : () => onSelectModule(profileModule!),
        ),
        if (menuError != null) ...[
          const SizedBox(height: 14),
          _MenuErrorBanner(message: menuError!, onRetry: onRetry),
        ],
        const SizedBox(height: 23),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Your services',
                style: TextStyle(
                  color: AppTheme.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (loadingMenu)
              const Text(
                'Loading permissions…',
                style: TextStyle(color: AppTheme.muted, fontSize: 11),
              ),
          ],
        ),
        const SizedBox(height: 5),
        const Text(
          'Available services for your account',
          style: TextStyle(color: AppTheme.muted, fontSize: 13),
        ),
        if (modules.isEmpty && !loadingMenu) ...[
          const SizedBox(height: 18),
          const _EmptyModulesCard(),
        ],
        for (final group in groups.entries) ...[
          const SizedBox(height: 20),
          _SectionHeading(title: group.key),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 600 ? 3 : 2;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: group.value.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: 142,
                ),
                itemBuilder: (context, index) {
                  final module = group.value[index];
                  return _ModuleCard(
                    module: module,
                    onTap: () => onSelectModule(module),
                  );
                },
              );
            },
          ),
        ],
      ],
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.session, this.onViewProfile});

  final AppSession session;
  final VoidCallback? onViewProfile;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF207FC1), Color(0xFF14649A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33207FC1),
            blurRadius: 16,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Active profile',
                  style: TextStyle(color: Color(0xFFDCEFFA), fontSize: 13),
                ),
                const SizedBox(height: 5),
                Text(
                  session.employeeId,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  session.role,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
                if (onViewProfile != null) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: onViewProfile,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.account_circle_outlined, size: 17),
                    label: const Text('View profile'),
                  ),
                ],
              ],
            ),
          ),
          Container(
            height: 56,
            width: 56,
            decoration: BoxDecoration(
              color: const Color(0x26FFFFFF),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.school_rounded,
              color: Colors.white,
              size: 31,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({required this.module, required this.onTap});

  final AppModule module;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: module.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(module.icon, color: module.color, size: 22),
              ),
              const Spacer(),
              Text(
                module.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                module.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppTheme.muted, fontSize: 10),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: AppTheme.primary,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 9),
        Text(
          title,
          style: const TextStyle(
            color: AppTheme.ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _EmptyModulesCard extends StatelessWidget {
  const _EmptyModulesCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            const Icon(
              Icons.grid_view_rounded,
              size: 34,
              color: AppTheme.primary,
            ),
            const SizedBox(height: 10),
            const Text(
              'No services were assigned to this account.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'Contact your school administrator if this looks incorrect.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuErrorBanner extends StatelessWidget {
  const _MenuErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: Color(0xFFB05B20)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFF77411F), fontSize: 12),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

IconData appModuleIcon(AppModule module) => module.icon;
