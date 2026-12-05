import 'import 'package:material_ui/material_ui.dart';
';

class AppModule {
  const AppModule({
    required this.id,
    required this.title,
    required this.description,
    required this.group,
    required this.icon,
    required this.color,
    this.permissionKeys = const [],
    this.alwaysVisible = false,
  });

  final String id;
  final String title;
  final String description;
  final String group;
  final IconData icon;
  final Color color;
  final List<String> permissionKeys;
  final bool alwaysVisible;

  bool isAllowed(List<String> permissions) {
    if (alwaysVisible) return true;
    final normalized = permissions.map(_normalize).toSet();
    return permissionKeys.any((key) => normalized.contains(_normalize(key)));
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

const appModules = <AppModule>[
  AppModule(
    id: 'attendance',
    title: 'Attendance',
    description: 'Attendance marking and attendance records',
    group: 'School',
    icon: Icons.fact_check_outlined,
    color: Color(0xFF207FC1),
    permissionKeys: ['attendance'],
  ),
  AppModule(
    id: 'homework',
    title: 'Homework Tracker',
    description: 'Class homework and completion tracking',
    group: 'School',
    icon: Icons.menu_book_outlined,
    color: Color(0xFF2E9C84),
    permissionKeys: ['homework tracker'],
  ),
  AppModule(
    id: 'lms',
    title: 'Leave Management',
    description: 'Leave requests, balances and transactions',
    group: 'School',
    icon: Icons.event_note_outlined,
    color: Color(0xFF7357B8),
    permissionKeys: ['lms', 'Android'],
  ),
  AppModule(
    id: 'academic_profile',
    title: 'Academic Profile',
    description: 'Teacher academic and class information',
    group: 'School',
    icon: Icons.person_search_outlined,
    color: Color(0xFF168A9B),
    permissionKeys: ['academic_role'],
  ),
  AppModule(
    id: 'marks',
    title: 'Marks Entry',
    description: 'Class and subject marks entry',
    group: 'School',
    icon: Icons.edit_note_rounded,
    color: Color(0xFFCB7A2B),
    permissionKeys: ['Exam_mark'],
  ),
  AppModule(
    id: 'broadcast',
    title: 'Message Broadcast',
    description: 'Communication with students and parents',
    group: 'School',
    icon: Icons.campaign_outlined,
    color: Color(0xFF267BB4),
    permissionKeys: ['app_teacher_communication'],
  ),
  AppModule(
    id: 'activity_tracker',
    title: 'Activity Tracker',
    description: 'Daily activity tracking',
    group: 'School',
    icon: Icons.track_changes_rounded,
    color: Color(0xFF3B8E64),
    permissionKeys: ['activity_tracker'],
  ),
  AppModule(
    id: 'assignments',
    title: 'Assignments / Projects',
    description: 'Create and monitor assignments and projects',
    group: 'School',
    icon: Icons.assignment_outlined,
    color: Color(0xFFB36C36),
    permissionKeys: ['assignment_project'],
  ),
  AppModule(
    id: 'ptm',
    title: 'Parent Teacher Meeting',
    description: 'PTM scheduling and meeting details',
    group: 'School',
    icon: Icons.groups_2_outlined,
    color: Color(0xFF6D69B5),
    permissionKeys: ['ptm_form', 'ptm_history'],
  ),
  AppModule(
    id: 'appointments',
    title: 'Appointments',
    description: 'Parent and visitor appointment workflows',
    group: 'School',
    icon: Icons.calendar_month_outlined,
    color: Color(0xFFCA7058),
    permissionKeys: ['appointment', 'appointments'],
  ),
  AppModule(
    id: 'indents',
    title: 'Requests & Indents',
    description: 'Material, service and approval requests',
    group: 'Operations',
    icon: Icons.inventory_2_outlined,
    color: Color(0xFF267BB4),
    permissionKeys: ['indent', 'request'],
  ),
  AppModule(
    id: 'salary',
    title: 'Salary Slips',
    description: 'Payroll and salary information',
    group: 'Operations',
    icon: Icons.account_balance_wallet_outlined,
    color: Color(0xFF2C8C77),
    permissionKeys: ['salary_structure', 'salary'],
  ),
  AppModule(
    id: 'profile',
    title: 'Personal Profile',
    description: 'Employee profile information',
    group: 'Account',
    icon: Icons.account_circle_outlined,
    color: Color(0xFF555EAA),
    permissionKeys: ['profile', 'teacher_profile'],
  ),
  AppModule(
    id: 'notifications',
    title: 'Notifications',
    description: 'School announcements and app notifications',
    group: 'Account',
    icon: Icons.notifications_none_rounded,
    color: Color(0xFFE07A3F),
    alwaysVisible: true,
  ),
  AppModule(
    id: 'chat',
    title: 'Chat',
    description: 'School staff messaging',
    group: 'Account',
    icon: Icons.chat_bubble_outline_rounded,
    color: Color(0xFF2E9C84),
    alwaysVisible: true,
  ),
  AppModule(
    id: 'check_in_out',
    title: 'Check In-Out',
    description: 'Staff check-in and check-out',
    group: 'SpecialMe',
    icon: Icons.location_on_outlined,
    color: Color(0xFF277EB2),
    permissionKeys: ['checkinout'],
  ),
  AppModule(
    id: 'parent_communication',
    title: 'Parent Communication',
    description: 'Parent-teacher queries and conversations',
    group: 'SpecialMe',
    icon: Icons.forum_outlined,
    color: Color(0xFF7C64A8),
    permissionKeys: ['parent_teacher_communication'],
  ),
  AppModule(
    id: 'van',
    title: 'Van / GPS',
    description: 'School transport and GPS tracking',
    group: 'Transport',
    icon: Icons.directions_bus_outlined,
    color: Color(0xFF267BB4),
    permissionKeys: ['Transport', 'van'],
  ),
  AppModule(
    id: 'quick_mark',
    title: 'QuickMark',
    description: 'QR-based attendance',
    group: 'Transport',
    icon: Icons.qr_code_scanner_rounded,
    color: Color(0xFF3A9272),
    permissionKeys: ['QRCODE_STUDENT_ATTENDENCE'],
  ),
];
