import 'package:flutter/material.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';

class LeaveManagementScreen extends StatefulWidget {
  const LeaveManagementScreen({
    super.key,
    required this.session,
    required this.api,
  });

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<LeaveManagementScreen> createState() => _LeaveManagementScreenState();
}

class _LeaveManagementScreenState extends State<LeaveManagementScreen> {
  late Future<_LeaveData> _data = _load();

  Future<_LeaveData> _load() async {
    final employeeId = _employeeId(widget.session.employeeId);
    final results = await Future.wait<Object>([
      widget.api.getLeaveBalances(
        session: widget.session,
        employeeId: employeeId,
      ),
      widget.api.getLeaveTransactions(
        session: widget.session,
        employeeId: employeeId,
      ),
    ]);
    final balances =
        (results[0] as List<Map<String, dynamic>>)
            .where((balance) => _asInt(_value(balance, 'EmpId')) == employeeId)
            .toList()
          ..sort(
            (left, right) => (_value(left, 'LeaveTypeName') ?? '').compareTo(
              _value(right, 'LeaveTypeName') ?? '',
            ),
          );
    final history = (results[1] as List<Map<String, dynamic>>).toList()
      ..sort(
        (left, right) => (_value(right, 'CreatedOn') ?? '').compareTo(
          _value(left, 'CreatedOn') ?? '',
        ),
      );
    return _LeaveData(balances: balances, history: history);
  }

  int _employeeId(String rawEmployeeId) {
    final normalized = rawEmployeeId
        .replaceFirst(RegExp(r'^E', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^0+'), '');
    final employeeId = int.tryParse(normalized);
    if (employeeId == null || employeeId <= 0) {
      throw const SesmaliteApiException(
        'This account does not have a numeric employee ID for leave services.',
      );
    }
    return employeeId;
  }

  void _reload() => setState(() => _data = _load());

  Future<void> _applyLeave(List<Map<String, dynamic>> balances) async {
    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _ApplyLeaveSheet(
        session: widget.session,
        api: widget.api,
        employeeId: _employeeId(widget.session.employeeId),
        balances: balances,
      ),
    );
    if (applied == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Leave application submitted.')),
      );
      _reload();
    }
  }

  Future<void> _cancelLeave(Map<String, dynamic> item) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel leave request?'),
        content: Text(
          'Cancel ${_value(item, 'LeaveTypeName') ?? 'leave'} '
          'from ${_formatLeaveRange(item['LeaveFrom'], item['LeaveTo'])}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;

    final request = <String, Object?>{
      'ApprovedId': _value(item, 'ApprovedId') ?? '',
      'Attachments': _value(item, 'Attachments') ?? '',
      'CreatedOn': _value(item, 'CreatedOn') ?? '',
      'EmpId': _value(item, 'EmpId') ?? 0,
      'IsHalfDay': _value(item, 'IsHalfDay') ?? 'N',
      'LeaveDescription': _value(item, 'LeaveDescription') ?? '',
      'LeaveDuration': _asDouble(_value(item, 'LeaveDuration')),
      'LeaveFrom': _value(item, 'LeaveFrom') ?? '',
      'LeaveId': _value(item, 'LeaveId') ?? 0,
      'LeaveTo': _value(item, 'LeaveTo') ?? '',
      'LeaveTypeId': _value(item, 'LeaveTypeId') ?? 0,
      'LeaveTypeName': _value(item, 'LeaveTypeName') ?? '',
      'Status': 'Cancelled',
    };
    try {
      final cancelled = await widget.api.cancelLeave(
        session: widget.session,
        request: request,
      );
      if (!mounted) return;
      if (cancelled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Leave request cancelled.')),
        );
        _reload();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The leave request was not cancelled.')),
        );
      }
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_LeaveData>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(snapshot.error.toString(), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        final data = snapshot.data!;
        return RefreshIndicator(
          onRefresh: () async {
            final next = _load();
            setState(() => _data = next);
            await next;
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Leave balance',
                      style: TextStyle(
                        color: AppTheme.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _applyLeave(data.balances),
                    icon: const Icon(Icons.add),
                    label: const Text('Apply'),
                  ),
                ],
              ),
              if (data.balances.isEmpty)
                const _LeaveEmptyCard(message: 'No leave balances found.')
              else
                SizedBox(
                  height: 148,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: data.balances.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final balance = data.balances[index];
                      final calendarYear = _value(balance, 'CalenderYear');
                      return SizedBox(
                        width: 225,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _value(balance, 'LeaveTypeName') ??
                                      'Leave type',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.ink,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${_formatDays(balance['AvailableLeave'])} '
                                  'days left',
                                  style: const TextStyle(
                                    color: AppTheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Used ${_formatDays(balance['AvailedLeave'])} '
                                  'of ${_formatDays(_asDouble(balance['AvailableLeave']) + _asDouble(balance['AvailedLeave']))}'
                                  ' · Carry over ${_formatDays(balance['CarryOverBalance'])}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.muted,
                                    fontSize: 11,
                                  ),
                                ),
                                if (calendarYear != null)
                                  Text(
                                    'Year $calendarYear',
                                    style: const TextStyle(
                                      color: AppTheme.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 20),
              const Text(
                'Leave history',
                style: TextStyle(
                  color: AppTheme.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (data.history.isEmpty)
                const _LeaveEmptyCard(message: 'No leave requests yet.')
              else
                for (final item in data.history)
                  _LeaveHistoryCard(
                    item: item,
                    onCancel: () => _cancelLeave(item),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _LeaveHistoryCard extends StatelessWidget {
  const _LeaveHistoryCard({required this.item, required this.onCancel});

  final Map<String, dynamic> item;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final type = _value(item, 'LeaveTypeName') ?? 'Leave';
    final status = _value(item, 'Status') ?? 'Unknown';
    final description = _value(item, 'LeaveDescription') ?? '';
    final normalizedStatus = status.trim().toLowerCase();
    final canCancel =
        (normalizedStatus == 'pending' || normalizedStatus == 'approved') &&
        !_hasLeaveEnded(item['LeaveTo']);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        leading: const CircleAvatar(child: Icon(Icons.event_note_outlined)),
        title: Text(type, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(_formatLeaveRange(item['LeaveFrom'], item['LeaveTo'])),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              status.toUpperCase(),
              style: TextStyle(
                color: _leaveStatusColor(status),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Icon(Icons.expand_more, color: AppTheme.muted),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          _leaveDetail(
            'Duration',
            '${_formatDays(_resolvedDuration(item))} day(s)'
                '${_isHalfDay(item) ? ' · Half day' : ''}',
          ),
          _leaveDetail('Reason', description),
          _leaveDetail('Applied on', _formatLeaveDate(item['CreatedOn']) ?? ''),
          if (canCancel)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onCancel,
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Cancel request'),
              ),
            ),
        ],
      ),
    );
  }
}

class _ApplyLeaveSheet extends StatefulWidget {
  const _ApplyLeaveSheet({
    required this.session,
    required this.api,
    required this.employeeId,
    required this.balances,
  });

  final AppSession session;
  final SesmaliteApi api;
  final int employeeId;
  final List<Map<String, dynamic>> balances;

  @override
  State<_ApplyLeaveSheet> createState() => _ApplyLeaveSheetState();
}

class _ApplyLeaveSheetState extends State<_ApplyLeaveSheet> {
  final _reasonController = TextEditingController();
  int? _leaveTypeId;
  DateTime? _from;
  DateTime? _to;
  bool _isRange = false;
  bool _halfDay = false;
  bool _submitting = false;

  List<Map<String, dynamic>> get _leaveTypes {
    if (widget.balances.isEmpty) return const [];
    final currentYear = widget.balances
        .map((item) => _value(item, 'CalenderYear') ?? '')
        .reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    return widget.balances
        .where((item) => (_value(item, 'CalenderYear') ?? '') == currentYear)
        .toList(growable: false);
  }

  double get _duration {
    if (_from == null) return 0;
    if (!_isRange) return _halfDay ? 0.5 : 1;
    if (_to == null || _to!.isBefore(_from!)) return 0;
    final fromDate = DateTime.utc(_from!.year, _from!.month, _from!.day);
    final toDate = DateTime.utc(_to!.year, _to!.month, _to!.day);
    return toDate.difference(fromDate).inDays + 1;
  }

  Future<void> _pickDate({required bool from}) async {
    if (!from && _from == null) return;
    final initial = from ? _from : _to;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial ?? _from ?? DateTime.now(),
      firstDate: DateTime(2018),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _from = picked;
        if (!_isRange) _to = picked;
        if (_isRange && _to != null && _to!.isBefore(picked)) _to = null;
      } else {
        _to = picked;
      }
    });
  }

  Future<void> _submit() async {
    final selectedType = _leaveTypes.where(
      (item) => _asInt(_value(item, 'LeaveTypeId')) == _leaveTypeId,
    );
    if (selectedType.isEmpty) {
      _showMessage('Select a leave type.');
      return;
    }
    final leaveType = selectedType.first;
    if (_from == null || (_isRange && _to == null)) {
      _showMessage('Select the leave date or date range.');
      return;
    }
    if (_duration <= 0) {
      _showMessage('The end date must be on or after the start date.');
      return;
    }
    final available = _asDouble(_value(leaveType, 'AvailableLeave'));
    if (_duration > available) {
      _showMessage('Only $available day(s) are available for this leave type.');
      return;
    }
    final reason = _reasonController.text.trim();
    if (reason.isEmpty) {
      _showMessage('Add a reason for the leave request.');
      return;
    }
    final end = _to ?? _from!;
    final now = DateTime.now().toIso8601String().split('.').first;
    final request = <String, Object?>{
      'ApprovedId': '',
      'Attachments': '',
      'CreatedOn': now,
      'EmpId': widget.employeeId,
      'IsHalfDay': !_isRange && _halfDay ? 'Y' : 'N',
      'LeaveDescription': reason,
      'LeaveDuration': _duration,
      'LeaveFrom': _dateString(_from!),
      'LeaveId': 0,
      'LeaveTo': _dateString(end),
      'LeaveTypeId': _leaveTypeId,
      'LeaveTypeName': _value(leaveType, 'LeaveTypeName'),
      'Status': 'Pending',
    };

    setState(() => _submitting = true);
    try {
      final submitted = await widget.api.applyForLeave(
        session: widget.session,
        request: request,
      );
      if (!mounted) return;
      if (submitted) {
        Navigator.of(context).pop(true);
      } else {
        _showMessage('The server did not accept the leave request.');
      }
    } on SesmaliteApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        18,
        18,
        MediaQuery.viewInsetsOf(context).bottom + 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Apply for leave',
                    style: TextStyle(
                      color: AppTheme.ink,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            DropdownButtonFormField<int>(
              initialValue: _leaveTypeId,
              decoration: const InputDecoration(labelText: 'Leave type'),
              items: [
                for (final type in _leaveTypes)
                  DropdownMenuItem(
                    value: _asInt(_value(type, 'LeaveTypeId')),
                    child: Text(
                      '${_value(type, 'LeaveTypeName') ?? 'Leave'} '
                      '(available ${_value(type, 'AvailableLeave') ?? 0})',
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _leaveTypeId = value),
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Single day')),
                ButtonSegment(value: true, label: Text('Date range')),
              ],
              selected: {_isRange},
              onSelectionChanged: (selection) {
                setState(() {
                  _isRange = selection.first;
                  _halfDay = false;
                  if (!_isRange && _from != null) _to = _from;
                });
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _pickDate(from: true),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(_from == null ? 'Select date' : _dateString(_from!)),
            ),
            if (_isRange)
              OutlinedButton.icon(
                onPressed: () => _pickDate(from: false),
                icon: const Icon(Icons.event_outlined),
                label: Text(
                  _to == null ? 'Select end date' : _dateString(_to!),
                ),
              ),
            if (!_isRange)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Half-day leave'),
                value: _halfDay,
                onChanged: (value) => setState(() => _halfDay = value),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Duration: ${_duration.toStringAsFixed(_duration % 1 == 0 ? 0 : 1)} day(s)',
                style: const TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextField(
              controller: _reasonController,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Reason',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Submit leave request'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeaveData {
  const _LeaveData({required this.balances, required this.history});

  final List<Map<String, dynamic>> balances;
  final List<Map<String, dynamic>> history;
}

class _LeaveEmptyCard extends StatelessWidget {
  const _LeaveEmptyCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(message, style: const TextStyle(color: AppTheme.muted)),
    ),
  );
}

Widget _leaveDetail(String label, String value) {
  if (value.isEmpty || value == 'null') return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        SizedBox(
          width: 95,
          child: Text(
            label,
            style: const TextStyle(color: AppTheme.muted, fontSize: 12),
          ),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
}

String? _value(Map<String, dynamic> map, String field) {
  for (final entry in map.entries) {
    if (entry.key.toLowerCase() == field.toLowerCase()) {
      final value = entry.value;
      if (value == null || value.toString().toLowerCase() == 'null') {
        return null;
      }
      return value.toString();
    }
  }
  return null;
}

String _formatDays(Object? value) {
  final days = _asDouble(value);
  if (!days.isFinite) return '0';
  return days % 1 == 0 ? days.toInt().toString() : days.toStringAsFixed(1);
}

String? _formatLeaveDate(Object? value) {
  final raw = value?.toString().trim();
  if (raw == null || raw.isEmpty || raw.startsWith('0001-01-01')) return null;
  final date = DateTime.tryParse(raw.length >= 10 ? raw.substring(0, 10) : raw);
  if (date == null) return raw;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${date.day.toString().padLeft(2, '0')} '
      '${months[date.month - 1]} ${date.year}';
}

String _formatLeaveRange(Object? from, Object? to) {
  final formattedFrom = _formatLeaveDate(from);
  final formattedTo = _formatLeaveDate(to);
  if (formattedFrom == null) return 'Date not set';
  if (formattedTo == null || formattedTo == formattedFrom) return formattedFrom;
  return '$formattedFrom — $formattedTo';
}

bool _hasLeaveEnded(Object? rawDate) {
  final date = _parseLeaveDate(rawDate);
  if (date == null) return false;
  final today = DateTime.now();
  final todayDate = DateTime(today.year, today.month, today.day);
  return date.isBefore(todayDate);
}

DateTime? _parseLeaveDate(Object? value) {
  final raw = value?.toString().trim();
  if (raw == null || raw.isEmpty || raw.startsWith('0001-01-01')) return null;
  return DateTime.tryParse(raw.length >= 10 ? raw.substring(0, 10) : raw);
}

bool _isHalfDay(Map<String, dynamic> item) {
  final value = (_value(item, 'IsHalfDay') ?? '').trim().toLowerCase();
  return value == 'y' || value == 'yes' || value == 'true';
}

double _resolvedDuration(Map<String, dynamic> item) {
  final duration = _asDouble(_value(item, 'LeaveDuration'));
  if (duration > 0) return duration;
  final from = _parseLeaveDate(item['LeaveFrom']);
  final to = _parseLeaveDate(item['LeaveTo']);
  if (from == null || to == null || to.isBefore(from)) return duration;
  final fromDate = DateTime.utc(from.year, from.month, from.day);
  final toDate = DateTime.utc(to.year, to.month, to.day);
  return (toDate.difference(fromDate).inDays + 1).toDouble();
}

Color _leaveStatusColor(String status) {
  switch (status.trim().toLowerCase()) {
    case 'approved':
      return const Color(0xFF2E8B57);
    case 'rejected':
    case 'denied':
    case 'cancelled':
    case 'canceled':
      return const Color(0xFFC44545);
    default:
      return const Color(0xFFB7791F);
  }
}

int _asInt(String? value) => int.tryParse(value ?? '') ?? 0;

double _asDouble(Object? value) =>
    double.tryParse(value?.toString() ?? '') ?? 0;

String _dateString(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
