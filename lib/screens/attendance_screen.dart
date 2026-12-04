import 'package:flutter/material.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';
import 'employee_attendance_dashboard.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _selectedDate;
  late Future<List<Map<String, dynamic>>> _attendance = _loadMonth();

  Future<List<Map<String, dynamic>>> _loadMonth() =>
      widget.api.getMonthlyAttendanceSummary(
        session: widget.session,
        month: _month.month,
        year: _month.year,
      );

  void _changeMonth(int offset) {
    final nextMonth = DateTime(_month.year, _month.month + offset);
    final now = DateTime.now();
    if (nextMonth.isAfter(DateTime(now.year, now.month))) return;
    setState(() {
      _month = nextMonth;
      _selectedDate = null;
      _attendance = _loadMonth();
    });
  }

  Future<void> _selectMonth() async {
    final now = DateTime.now();
    var month = _month.month;
    var year = _month.year;
    final selected = await showDialog<DateTime>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Select month and year'),
          content: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: month,
                  decoration: const InputDecoration(labelText: 'Month'),
                  items: [
                    for (var value = 1; value <= 12; value++)
                      DropdownMenuItem(
                        value: value,
                        child: Text(_monthName(value)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => month = value);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: year,
                  decoration: const InputDecoration(labelText: 'Year'),
                  items: [
                    for (var value = now.year - 5; value <= now.year; value++)
                      DropdownMenuItem(value: value, child: Text('$value')),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => year = value);
                  },
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final selected = DateTime(year, month);
                final current = DateTime(now.year, now.month);
                Navigator.pop(
                  context,
                  selected.isAfter(current) ? current : selected,
                );
              },
              child: const Text('Show'),
            ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _month = selected;
      _selectedDate = null;
      _attendance = _loadMonth();
    });
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            child: const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.today_outlined), text: 'Today'),
                Tab(icon: Icon(Icons.calendar_month_outlined), text: 'History'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                EmployeeAttendanceDashboard(
                  session: widget.session,
                  api: widget.api,
                ),
                _buildHistoryView(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryView() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _attendance,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _AttendanceError(
            message: snapshot.error.toString(),
            onRetry: () => setState(() => _attendance = _loadMonth()),
          );
        }
        final recordsByDate = <String, Map<String, dynamic>>{};
        for (final record in snapshot.data ?? const []) {
          final date = _field(record, 'DateOfAttendance');
          if (date != null && date.length >= 10) {
            recordsByDate[date.substring(0, 10)] = record;
          }
        }
        final today = DateTime.now();
        final selected =
            _selectedDate ??
            (DateUtils.isSameMonth(_month, today)
                ? DateTime(today.year, today.month, today.day)
                : _latestRecordedDate(recordsByDate) ??
                      DateTime(_month.year, _month.month, 1));
        final selectedRecord = recordsByDate[_dateKey(selected)];

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _monthSelector(context, today),
            const SizedBox(height: 12),
            _attendanceSummary(recordsByDate.values.toList(growable: false)),
            const SizedBox(height: 16),
            _calendar(recordsByDate, today, selected),
            const SizedBox(height: 18),
            _attendanceDetails(selected, selectedRecord),
          ],
        );
      },
    );
  }

  Widget _monthSelector(BuildContext context, DateTime today) {
    final canAdvance = !DateUtils.isSameMonth(_month, today);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE0E7EE)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            onPressed: () => _changeMonth(-1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: TextButton(
              onPressed: _selectMonth,
              child: Text(
                '${_monthName(_month.month)} ${_month.year}',
                style: const TextStyle(
                  color: AppTheme.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: canAdvance ? () => _changeMonth(1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }

  Widget _calendar(
    Map<String, Map<String, dynamic>> records,
    DateTime today,
    DateTime selected,
  ) {
    final firstWeekday = DateTime(_month.year, _month.month, 1).weekday % 7;
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final cells = <Widget>[
      for (final weekday in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
        Center(
          child: Text(
            weekday,
            style: const TextStyle(
              color: AppTheme.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      for (var index = 0; index < firstWeekday; index++)
        const SizedBox.shrink(),
      for (var day = 1; day <= daysInMonth; day++)
        _dayCell(day, records, today, selected),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE0E7EE)),
      ),
      child: GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.18,
        children: cells,
      ),
    );
  }

  Widget _dayCell(
    int day,
    Map<String, Map<String, dynamic>> records,
    DateTime today,
    DateTime selected,
  ) {
    final date = DateTime(_month.year, _month.month, day);
    final key = _dateKey(date);
    final record = records[key];
    final isSelected = DateUtils.isSameDay(date, selected);
    final isToday = DateUtils.isSameDay(date, today);
    final isFuture = date.isAfter(DateTime(today.year, today.month, today.day));
    final color = record == null ? AppTheme.primary : _statusColor(record);

    return Padding(
      padding: const EdgeInsets.all(3),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: isFuture ? null : () => setState(() => _selectedDate = date),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isSelected
                ? AppTheme.primary
                : record != null
                ? color.withValues(alpha: 0.13)
                : Colors.transparent,
            border: isToday && !isSelected
                ? Border.all(color: AppTheme.primary, width: 1.4)
                : null,
          ),
          child: Center(
            child: Text(
              '$day',
              style: TextStyle(
                color: isSelected
                    ? Colors.white
                    : isFuture
                    ? AppTheme.muted.withValues(alpha: 0.55)
                    : record != null
                    ? color
                    : AppTheme.ink,
                fontWeight: record != null || isSelected || isToday
                    ? FontWeight.w700
                    : FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _attendanceDetails(DateTime date, Map<String, dynamic>? record) {
    final title =
        '${_weekdayName(date.weekday)}, ${date.day} ${_monthName(date.month)} ${date.year}';
    if (record == null) {
      return _detailsCard(
        title,
        const Text(
          'No attendance record for this day.',
          style: TextStyle(color: AppTheme.muted),
        ),
      );
    }

    final status = _field(record, 'AttendanceStatus') ?? 'Attendance';
    final missedLogout =
        _field(record, 'LoginTime') != null &&
        _field(record, 'LoginTime') == _field(record, 'LogoutTime');
    final statusLabel = [
      status,
      if (missedLogout) 'Missed punch',
      if (_hasDuration(_field(record, 'EarlyOutHours'))) 'Early out',
    ].join(' · ');

    return _detailsCard(
      title,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _statusColor(record).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                color: _statusColor(record),
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _detailRow('Login', _formatTime(_field(record, 'LoginTime'))),
          _detailRow(
            'Logout',
            missedLogout ? '--:--' : _formatTime(_field(record, 'LogoutTime')),
          ),
          _detailRow(
            'Worked',
            missedLogout
                ? '--'
                : _formatDuration(_field(record, 'WorkedHours')),
          ),
          _detailRow('Late in', _formatDuration(_field(record, 'LateInHours'))),
          _detailRow(
            'Early out',
            missedLogout
                ? '--'
                : _formatDuration(_field(record, 'EarlyOutHours')),
          ),
          _detailRow(
            'Mode',
            _field(record, 'ModeOfAttendance') ??
                (_field(record, 'WFH') == '1' ? 'Work from home' : 'On site'),
          ),
        ],
      ),
    );
  }

  Widget _attendanceSummary(List<Map<String, dynamic>> records) {
    final present = records.where((record) {
      final status = _field(record, 'AttendanceStatus')?.toLowerCase() ?? '';
      return status.contains('present') || status.contains('half');
    }).length;
    final absent = records.where((record) {
      return _field(record, 'AttendanceStatus')?.toLowerCase() == 'absent';
    }).length;
    final other = records.length - present - absent;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE0E7EE)),
      ),
      child: Row(
        children: [
          _SummaryValue(
            label: 'Present',
            value: present,
            color: _statusColor({'AttendanceStatus': 'Present'}),
          ),
          _SummaryValue(
            label: 'Absent',
            value: absent,
            color: _statusColor({'AttendanceStatus': 'Absent'}),
          ),
          _SummaryValue(label: 'Other', value: other, color: AppTheme.muted),
        ],
      ),
    );
  }

  Widget _detailsCard(String title, Widget content) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFE0E7EE)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        content,
      ],
    ),
  );

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: AppTheme.muted)),
        ),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

class _SummaryValue extends StatelessWidget {
  const _SummaryValue({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            color: color,
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(color: AppTheme.muted, fontSize: 11),
        ),
      ],
    ),
  );
}

class _AttendanceError extends StatelessWidget {
  const _AttendanceError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}

DateTime? _latestRecordedDate(Map<String, Map<String, dynamic>> records) {
  final dates = records.keys.map(DateTime.tryParse).whereType<DateTime>();
  return dates.isEmpty
      ? null
      : dates.reduce((latest, next) => next.isAfter(latest) ? next : latest);
}

String? _field(Map<String, dynamic> record, String name) {
  for (final entry in record.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) {
      final value = entry.value;
      if (value == null || value.toString().toLowerCase() == 'null') {
        return null;
      }
      return value.toString();
    }
  }
  return null;
}

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String _monthName(int month) => const [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
][month - 1];

String _weekdayName(int weekday) => const [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
][weekday - 1];

bool _hasDuration(String? value) =>
    value != null && value.isNotEmpty && !value.startsWith('00:00:00');

String _formatTime(String? raw) {
  if (raw == null || raw.isEmpty || raw.startsWith('00:00:00')) return '--:--';
  final parts = raw.split(':');
  if (parts.length < 2) return raw;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return raw;
  final period = hour >= 12 ? 'PM' : 'AM';
  final displayHour = hour % 12 == 0 ? 12 : hour % 12;
  return '$displayHour:${minute.toString().padLeft(2, '0')} $period';
}

String _formatDuration(String? raw) {
  if (!_hasDuration(raw)) return 'None';
  final parts = raw!.split(':');
  if (parts.length < 2) return raw;
  final hours = int.tryParse(parts[0]);
  final minutes = int.tryParse(parts[1]);
  if (hours == null || minutes == null) return raw;
  return hours > 0
      ? '${hours}h ${minutes.toString().padLeft(2, '0')}m'
      : '${minutes}m';
}

Color _statusColor(Map<String, dynamic> record) {
  final status = _field(record, 'AttendanceStatus')?.toLowerCase() ?? '';
  final login = _field(record, 'LoginTime');
  final logout = _field(record, 'LogoutTime');
  if (status == 'absent') return const Color(0xFFB91C1C);
  if (status.contains('leave')) return const Color(0xFF7357B8);
  if (login != null && login == logout ||
      status.contains('late') ||
      status.contains('half') ||
      _hasDuration(_field(record, 'LateInHours')) ||
      _hasDuration(_field(record, 'EarlyOutHours'))) {
    return const Color(0xFFB45309);
  }
  return const Color(0xFF15803D);
}
