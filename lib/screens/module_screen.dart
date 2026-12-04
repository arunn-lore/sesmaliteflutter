import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../models/app_module.dart';
import '../theme/app_theme.dart';
import 'attendance_screen.dart';
import 'broadcast_screen.dart';
import 'chat_screen.dart';
import 'homework_screen.dart';
import 'indents_screen.dart';
import 'leave_management_screen.dart';
import 'marks_entry_screen.dart';
import 'payroll_screen.dart';
import 'ptm_screen.dart';
import 'profile_screen.dart';

class ModuleScreen extends StatefulWidget {
  const ModuleScreen({super.key, required this.module, required this.session});

  final AppModule module;
  final AppSession session;

  @override
  State<ModuleScreen> createState() => _ModuleScreenState();
}

class _ModuleScreenState extends State<ModuleScreen> {
  late final SesmaliteApi _api = SesmaliteApi();
  late Future<Object?> _content;

  @override
  void initState() {
    super.initState();
    _content =
        const {
          'attendance',
          'activity_tracker',
          'appointments',
          'broadcast',
          'chat',
          'check_in_out',
          'homework',
          'indents',
          'lms',
          'marks',
          'parent_communication',
          'ptm',
          'profile',
          'salary',
        }.contains(widget.module.id)
        ? Future<Object?>.value()
        : _api.getModuleData(widget.module.id, widget.session);
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _content = _api.getModuleData(widget.module.id, widget.session);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.module.id == 'attendance') {
      return AttendanceScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'homework') {
      return HomeworkScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'check_in_out') {
      return _CheckInOutForm(session: widget.session, api: _api);
    }
    if (widget.module.id == 'activity_tracker') {
      return _ActivityTrackerScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'parent_communication') {
      return _ParentCommunicationScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'appointments') {
      return _AppointmentsScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'lms') {
      return LeaveManagementScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'indents') {
      return IndentsScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'marks') {
      return MarksEntryScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'ptm') {
      return PtmScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'chat') {
      return ChatScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'broadcast') {
      return BroadcastScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'profile') {
      return ProfileScreen(session: widget.session, api: _api);
    }
    if (widget.module.id == 'salary') {
      return PayrollScreen(session: widget.session, api: _api);
    }

    return FutureBuilder<Object?>(
      future: _content,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ModuleError(
            module: widget.module,
            message: snapshot.error.toString(),
            onRetry: _reload,
          );
        }
        return _ModuleData(
          module: widget.module,
          data: snapshot.data,
          onRefresh: _reload,
        );
      },
    );
  }
}

class _ModuleData extends StatelessWidget {
  const _ModuleData({
    required this.module,
    required this.data,
    required this.onRefresh,
  });

  final AppModule module;
  final Object? data;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final records = switch (data) {
      List values => values,
      Map value => [value],
      null => const <Object?>[],
      final value => [value],
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      children: [
        _ModuleBanner(module: module, onRefresh: onRefresh),
        const SizedBox(height: 18),
        if (records.isEmpty)
          _EmptyRecords(moduleName: module.title)
        else ...[
          Text(
            '${records.length} ${records.length == 1 ? 'record' : 'records'}',
            style: const TextStyle(
              color: AppTheme.muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          for (var index = 0; index < records.length; index++)
            _RecordCard(record: records[index], index: index, module: module),
        ],
      ],
    );
  }
}

class _ModuleBanner extends StatelessWidget {
  const _ModuleBanner({required this.module, required this.onRefresh});

  final AppModule module;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [module.color, module.color.withValues(alpha: 0.8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0x26FFFFFF),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(module.icon, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  module.group,
                  style: const TextStyle(
                    color: Color(0xDFFFFFFF),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  module.description,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: onRefresh,
            color: Colors.white,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.record,
    required this.index,
    required this.module,
  });

  final Object? record;
  final int index;
  final AppModule module;

  @override
  Widget build(BuildContext context) {
    if (record is! Map) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_displayValue(record)),
        ),
      );
    }

    final values = (record as Map).map(
      (key, value) => MapEntry(key.toString(), value),
    );
    final title = _firstValue(values, [
      'Msg_Heading',
      'Heading',
      'subject',
      'homework',
      'empName',
      'name',
      'title',
    ]);
    final subtitle = _firstValue(values, [
      'Msg',
      'Desc',
      'description',
      'Sender',
      'branch',
      'dateOfHomeWork',
      'createDate',
      'Date_Of_Sent',
    ]);
    final date = _firstValue(values, [
      'Date_Of_Sent',
      'dateOfHomeWork',
      'createDate',
      'DueDate',
    ]);
    final details = values.entries
        .where(
          (entry) => entry.value != null && entry.value.toString().isNotEmpty,
        )
        .toList();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: module.color.withValues(alpha: 0.1),
          child: Icon(module.icon, color: module.color, size: 20),
        ),
        title: Text(
          title.isEmpty ? '${module.title} ${index + 1}' : title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AppTheme.ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: subtitle.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                ),
              ),
        trailing: date.isEmpty
            ? const Icon(Icons.expand_more_rounded)
            : Text(
                date,
                style: const TextStyle(color: AppTheme.muted, fontSize: 10),
              ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          const Divider(height: 1),
          const SizedBox(height: 8),
          for (final entry in details)
            _DetailRow(
              label: _readableLabel(entry.key),
              value: _displayValue(entry.value),
            ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: const TextStyle(
                color: AppTheme.muted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppTheme.ink,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyRecords extends StatelessWidget {
  const _EmptyRecords({required this.moduleName});

  final String moduleName;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.inbox_outlined, color: AppTheme.primary, size: 38),
            const SizedBox(height: 10),
            const Text(
              'Nothing to show',
              style: TextStyle(
                color: AppTheme.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'There are no $moduleName records right now.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModuleError extends StatelessWidget {
  const _ModuleError({
    required this.module,
    required this.message,
    required this.onRetry,
  });

  final AppModule module;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                Icon(Icons.cloud_off_outlined, color: module.color, size: 40),
                const SizedBox(height: 12),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.ink, height: 1.45),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _firstValue(Map<String, dynamic> values, List<String> keys) {
  for (final key in keys) {
    for (final entry in values.entries) {
      if (entry.key.toLowerCase() == key.toLowerCase() &&
          entry.value != null &&
          entry.value.toString().trim().isNotEmpty) {
        return _displayValue(entry.value);
      }
    }
  }
  return '';
}

String _displayValue(Object? value) {
  if (value == null) return '';
  if (value is Map || value is List) return jsonEncode(value);
  return value.toString();
}

String _readableLabel(String value) => value
    .replaceAllMapped(
      RegExp(r'([a-z])([A-Z])'),
      (match) => '${match[1]} ${match[2]}',
    )
    .replaceAll('_', ' ')
    .trim();

class _ActivityTrackerScreen extends StatefulWidget {
  const _ActivityTrackerScreen({required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<_ActivityTrackerScreen> createState() => _ActivityTrackerScreenState();
}

class _ActivityTrackerScreenState extends State<_ActivityTrackerScreen> {
  late DateTime _date = DateTime.now();
  String _board = '1';
  String _branch = 'M';
  int _tabIndex = 0;
  late Future<Object?> _content = _load();

  Future<Object?> _load() => widget.api.getActivityTrackerData(
    session: widget.session,
    date: _date,
    board: _board,
    branch: _branch,
  );

  void _reload() => setState(() => _content = _load());

  String get _formattedDate =>
      '${_date.year.toString().padLeft(4, '0')}-'
      '${_date.month.toString().padLeft(2, '0')}-'
      '${_date.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _branch,
                      decoration: const InputDecoration(labelText: 'Branch'),
                      items: const [
                        DropdownMenuItem(
                          value: 'M',
                          child: Text('Mico Layout'),
                        ),
                        DropdownMenuItem(
                          value: 'B',
                          child: Text('Bilekahalli'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _branch = value);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _board,
                      decoration: const InputDecoration(labelText: 'Board'),
                      items: const [
                        DropdownMenuItem(value: '1', child: Text('STATE')),
                        DropdownMenuItem(value: '2', child: Text('ICSE')),
                        DropdownMenuItem(value: '3', child: Text('CBSE')),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _board = value);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final selected = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime(2018),
                          lastDate: DateTime.now(),
                        );
                        if (selected != null) setState(() => _date = selected);
                      },
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(_formattedDate),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.search),
                    label: const Text('Load'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Homework')),
              ButtonSegment(value: 1, label: Text('Attendance')),
            ],
            selected: {_tabIndex},
            onSelectionChanged: (selection) =>
                setState(() => _tabIndex = selection.first),
          ),
        ),
        Expanded(
          child: FutureBuilder<Object?>(
            future: _content,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _ModuleError(
                  module: appModules.firstWhere(
                    (module) => module.id == 'activity_tracker',
                  ),
                  message: snapshot.error.toString(),
                  onRetry: _reload,
                );
              }
              return _buildResults(snapshot.data);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildResults(Object? response) {
    if (response is! Map) {
      return const Center(child: Text('No activity tracker data available.'));
    }

    final message = response['m_Item3']?.toString() ?? '';
    if (message == "It's a Holiday" || message == "It's not a Working day") {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message, style: const TextStyle(color: AppTheme.muted)),
        ),
      );
    }

    final sectionData = response[_tabIndex == 0 ? 'm_Item1' : 'm_Item2'];
    if (sectionData is! Map) {
      return const Center(child: Text('No records found.'));
    }
    final records = sectionData.entries
        .where(
          (entry) => entry.value is List && (entry.value as List).isNotEmpty,
        )
        .toList();
    if (records.isEmpty) {
      return const Center(child: Text('No records found.'));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      children: [
        for (final record in records)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Class ${record.key}',
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Divider(height: 18),
                  for (final section in record.value as List)
                    if (section is Map)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Section ${section['section'] ?? ''}',
                                style: const TextStyle(color: AppTheme.ink),
                              ),
                            ),
                            Text(
                              section['status']?.toString() ?? '',
                              style: const TextStyle(
                                color: AppTheme.muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _AppointmentsScreen extends StatefulWidget {
  const _AppointmentsScreen({required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<_AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<_AppointmentsScreen> {
  late Future<Object?> _content = _load();

  Future<Object?> _load() =>
      widget.api.getModuleData('appointments', widget.session);

  void _reload() => setState(() => _content = _load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Object?>(
      future: _content,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ModuleError(
            module: appModules.firstWhere(
              (module) => module.id == 'appointments',
            ),
            message: snapshot.error.toString(),
            onRetry: _reload,
          );
        }
        if (snapshot.data is! Map) {
          return const Center(child: Text('No appointments found.'));
        }
        final response = snapshot.data as Map;
        final appointments = response['m_Item1'];
        final students = response['m_Item2'];
        final records = appointments is List
            ? appointments.whereType<Map>().toList(growable: false)
            : const <Map>[];
        if (records.isEmpty) {
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              children: const [
                SizedBox(height: 180),
                Center(child: Text('No appointments found.')),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: records.length,
            itemBuilder: (context, index) {
              final appointment = records[index];
              final studentId = _mapValue(appointment, 's_id')?.toString();
              String? studentName;
              if (students is List && studentId != null) {
                for (final student in students.whereType<Map>()) {
                  if (_mapValue(student, 'studentId')?.toString() ==
                      studentId) {
                    studentName = _mapValue(student, 'studentName')?.toString();
                    break;
                  }
                }
              }
              final visitorName =
                  _mapValue(appointment, 'visitor_name')?.toString() ?? '';
              final name = visitorName.isNotEmpty
                  ? visitorName
                  : studentName ?? 'Appointment';
              final date =
                  _mapValue(appointment, 'appointment_date')?.toString() ?? '';
              final time =
                  _mapValue(appointment, 'appointment_time')?.toString() ?? '';
              final status =
                  _mapValue(appointment, 'appointment_status')?.toString() ??
                  'Pending';
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ExpansionTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.calendar_month_outlined),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [date, time].where((value) => value.isNotEmpty).join(' · '),
                  ),
                  trailing: Text(
                    status,
                    style: const TextStyle(
                      color: AppTheme.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  children: [
                    _appointmentDetail(
                      'Type',
                      _mapValue(appointment, 'appointment_type'),
                    ),
                    _appointmentDetail(
                      'Purpose',
                      _mapValue(appointment, 'purpose'),
                    ),
                    _appointmentDetail(
                      'Person to meet',
                      _mapValue(appointment, 'person_to_meet_name'),
                    ),
                    _appointmentDetail(
                      'Branch / board',
                      [
                        _mapValue(appointment, 'branch'),
                        _mapValue(appointment, 'board'),
                      ].where((value) => value != null).join(' / '),
                    ),
                    _appointmentDetail(
                      'Class / section',
                      [
                        _mapValue(appointment, 'class'),
                        _mapValue(appointment, 'section'),
                      ].where((value) => value != null).join(' / '),
                    ),
                    _appointmentDetail(
                      'Remarks',
                      _mapValue(appointment, 'Remarks'),
                    ),
                    _appointmentDetail('Student ID', studentId),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _appointmentDetail(String label, Object? value) {
    final text = value?.toString() ?? '';
    if (text.isEmpty || text == 'null') return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                color: AppTheme.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: AppTheme.ink, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ParentCommunicationScreen extends StatefulWidget {
  const _ParentCommunicationScreen({required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<_ParentCommunicationScreen> createState() =>
      _ParentCommunicationScreenState();
}

class _ParentCommunicationScreenState
    extends State<_ParentCommunicationScreen> {
  late Future<List<Map<String, dynamic>>> _queries = _loadQueries();

  Future<List<Map<String, dynamic>>> _loadQueries() async {
    final response = await widget.api.getModuleData(
      'parent_communication',
      widget.session,
    );
    if (response is! List) {
      throw const SesmaliteApiException(
        'The server returned an invalid parent-query list.',
      );
    }
    return response
        .whereType<Map>()
        .map((query) => Map<String, dynamic>.from(query))
        .toList(growable: false);
  }

  void _reload() => setState(() => _queries = _loadQueries());

  Future<void> _openConversation(Map<String, dynamic> query) async {
    final queryId = int.tryParse(_mapValue(query, 'qid')?.toString() ?? '');
    final studentId = _mapValue(query, 'sid')?.toString() ?? '';
    final studentName = _mapValue(query, 'sname')?.toString() ?? 'Parent';
    final recipientId = _mapValue(query, 'mesgfrom')?.toString() ?? '';
    if (queryId == null ||
        queryId <= 0 ||
        studentId.isEmpty ||
        recipientId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This query has incomplete details.')),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _ParentConversationScreen(
          session: widget.session,
          api: widget.api,
          queryId: queryId,
          studentId: studentId,
          studentName: studentName,
          recipientId: recipientId,
        ),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _queries,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ModuleError(
            module: appModules.firstWhere(
              (module) => module.id == 'parent_communication',
            ),
            message: snapshot.error.toString(),
            onRetry: _reload,
          );
        }
        final queries = snapshot.data ?? const [];
        if (queries.isEmpty) {
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              children: const [
                SizedBox(height: 180),
                Center(child: Text('No parent queries found.')),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: queries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final query = queries[index];
              final studentName =
                  _mapValue(query, 'sname')?.toString() ?? 'Parent query';
              final lastMessage = _mapValue(query, 'mesg')?.toString() ?? '';
              final time = _mapValue(query, 'querytime')?.toString() ?? '';
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                    child: const Icon(
                      Icons.person_outline,
                      color: AppTheme.primary,
                    ),
                  ),
                  title: Text(
                    '$studentName parent',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    lastMessage.isEmpty ? 'Open conversation' : lastMessage,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: time.isEmpty
                      ? const Icon(Icons.chevron_right_rounded)
                      : Text(time, style: const TextStyle(fontSize: 11)),
                  onTap: () => _openConversation(query),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _ParentConversationScreen extends StatefulWidget {
  const _ParentConversationScreen({
    required this.session,
    required this.api,
    required this.queryId,
    required this.studentId,
    required this.studentName,
    required this.recipientId,
  });

  final AppSession session;
  final SesmaliteApi api;
  final int queryId;
  final String studentId;
  final String studentName;
  final String recipientId;

  @override
  State<_ParentConversationScreen> createState() =>
      _ParentConversationScreenState();
}

class _ParentConversationScreenState extends State<_ParentConversationScreen> {
  final _messageController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _messages = _loadMessages();
  bool _sending = false;

  Future<List<Map<String, dynamic>>> _loadMessages() => widget.api
      .getParentConversation(session: widget.session, queryId: widget.queryId);

  void _reload() => setState(() => _messages = _loadMessages());

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final result = await widget.api.sendParentMessage(
        session: widget.session,
        recipientId: widget.recipientId,
        studentId: widget.studentId,
        message: text,
        queryId: widget.queryId,
      );
      if (!mounted) return;
      if (result.toLowerCase() != 'inserted successfully') {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(result)));
        return;
      }
      _messageController.clear();
      _reload();
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("${widget.studentName}'s parent")),
      body: Column(
        children: [
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _messages,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          snapshot.error.toString(),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _reload,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                }
                final messages = snapshot.data ?? const [];
                if (messages.isEmpty) {
                  return const Center(child: Text('No messages yet.'));
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final isMine =
                          _mapValue(message, 'messagefrom')?.toString() ==
                          widget.session.employeeId;
                      return Align(
                        alignment: isMine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                          ),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isMine ? AppTheme.primary : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _mapValue(message, 'message')?.toString() ?? '',
                                style: TextStyle(
                                  color: isMine ? Colors.white : AppTheme.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _mapValue(message, 'messagetime')?.toString() ??
                                    '',
                                style: TextStyle(
                                  color: isMine
                                      ? Colors.white70
                                      : AppTheme.muted,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Type a message',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Object? _mapValue(Map<dynamic, dynamic> map, String key) {
  for (final entry in map.entries) {
    if (entry.key.toString().toLowerCase() == key.toLowerCase()) {
      return entry.value;
    }
  }
  return null;
}

class _CheckInOutForm extends StatefulWidget {
  const _CheckInOutForm({required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<_CheckInOutForm> createState() => _CheckInOutFormState();
}

class _CheckInOutFormState extends State<_CheckInOutForm> {
  final _timeController = TextEditingController();
  TextEditingController? _autocompleteController;
  Map<String, dynamic>? _selectedStudent;
  String _type = 'Checked In';
  bool _submitting = false;
  late Future<void> _contextFuture;
  List<Map<String, dynamic>> _students = const [];
  String _serverDate = '';

  @override
  void initState() {
    super.initState();
    _contextFuture = _loadContext();
  }

  Future<void> _loadContext() async {
    final results = await Future.wait<Object>([
      widget.api.getSpecialMeStudents(widget.session),
      widget.api.getServerDateTime(widget.session),
    ]);
    _students = results[0] as List<Map<String, dynamic>>;
    final serverDateTime = results[1] as Map<String, dynamic>;
    _serverDate = serverDateTime['serverdate']?.toString() ?? '';
    _timeController.text = _formatTime(
      serverDateTime['servertime']?.toString() ?? '',
    );
  }

  String _formatTime(String value) {
    final input = value.trim();
    final twelveHour = RegExp(
      r'^(\d{1,2}):(\d{2})(?::\d{2})?\s*(AM|PM)$',
      caseSensitive: false,
    ).firstMatch(input);
    if (twelveHour != null) {
      final hour = int.parse(twelveHour.group(1)!);
      final minute = twelveHour.group(2)!;
      final period = twelveHour.group(3)!.toUpperCase();
      return '${hour.toString().padLeft(2, '0')}:$minute $period';
    }

    final twentyFourHour = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$')
        .firstMatch(input);
    if (twentyFourHour == null) {
      throw const SesmaliteApiException(
        'The server returned an invalid time value.',
      );
    }
    final hour = int.parse(twentyFourHour.group(1)!);
    final minute = twentyFourHour.group(2)!;
    final period = hour >= 12 ? 'PM' : 'AM';
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    return '${hour12.toString().padLeft(2, '0')}:$minute $period';
  }

  @override
  void dispose() {
    _timeController.dispose();
    super.dispose();
  }

  void _handleStudentInputChange() {
    final selectedStudent = _selectedStudent;
    if (selectedStudent != null &&
        _autocompleteController?.text != selectedStudent['name'].toString()) {
      _selectedStudent = null;
    }
  }

  Future<void> _scanStudentCode() async {
    final scannedId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const _QrScannerPage()),
    );
    if (!mounted || scannedId == null) return;

    Map<String, dynamic>? matchedStudent;
    for (final student in _students) {
      if (student['id'].toString().toUpperCase() ==
          scannedId.trim().toUpperCase()) {
        matchedStudent = student;
        break;
      }
    }
    if (matchedStudent == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The scanned code is not a student ID.')),
      );
      return;
    }

    _autocompleteController?.text = matchedStudent['name'].toString();
    _selectedStudent = matchedStudent;
  }

  Future<void> _submit() async {
    final studentId = _selectedStudent?['id']?.toString() ?? '';
    final time = _timeController.text.trim();
    if (studentId.isEmpty || time.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a student and time.')),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final result = await widget.api.submitCheckInOut(
        session: widget.session,
        studentId: studentId,
        type: _type,
        time: time,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result)));
      _selectedStudent = null;
      _autocompleteController?.clear();
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _contextFuture,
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
                    onPressed: () {
                      setState(() => _contextFuture = _loadContext());
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        return _buildForm();
      },
    );
  }

  Widget _buildForm() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text(
          'Student check-in / check-out',
          style: TextStyle(
            color: AppTheme.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Submit an attendance event for a student.',
          style: TextStyle(color: AppTheme.muted, fontSize: 13),
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Autocomplete<Map<String, dynamic>>(
                  displayStringForOption: (student) =>
                      student['name'].toString(),
                  optionsBuilder: (value) {
                    final query = value.text.trim().toLowerCase();
                    if (query.isEmpty) return const [];
                    return _students.where(
                      (student) =>
                          student['id'].toString().toLowerCase().contains(
                            query,
                          ) ||
                          student['name'].toString().toLowerCase().contains(
                            query,
                          ),
                    );
                  },
                  onSelected: (student) {
                    _selectedStudent = student;
                  },
                  fieldViewBuilder:
                      (context, controller, focusNode, onFieldSubmitted) {
                        if (!identical(_autocompleteController, controller)) {
                          _autocompleteController = controller;
                          controller.addListener(_handleStudentInputChange);
                        }
                        return TextField(
                          controller: controller,
                          focusNode: focusNode,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Find student by ID or name',
                            prefixIcon: Icon(Icons.badge_outlined),
                          ),
                        );
                      },
                  optionsViewBuilder: (context, onSelected, options) => Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      elevation: 4,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 240),
                        child: ListView(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          children: [
                            for (final student in options)
                              ListTile(
                                title: Text(student['name'].toString()),
                                subtitle: Text(student['id'].toString()),
                                onTap: () => onSelected(student),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _scanStudentCode,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    label: const Text('Scan student QR code'),
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'Checked In',
                      label: Text('Check in'),
                      icon: Icon(Icons.login_rounded),
                    ),
                    ButtonSegment(
                      value: 'Checked Out',
                      label: Text('Check out'),
                      icon: Icon(Icons.logout_rounded),
                    ),
                  ],
                  selected: {_type},
                  onSelectionChanged: (value) {
                    setState(() => _type = value.first);
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _timeController,
                  readOnly: true,
                  onTap: () async {
                    final initialParts = RegExp(
                      r'^(\d{1,2}):(\d{2})\s*(AM|PM)$',
                    ).firstMatch(_timeController.text);
                    var hour = initialParts == null
                        ? TimeOfDay.now().hour
                        : int.parse(initialParts.group(1)!);
                    if (initialParts != null) {
                      final isPm = initialParts.group(3) == 'PM';
                      hour = hour % 12 + (isPm ? 12 : 0);
                    }
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(
                        hour: hour,
                        minute: initialParts == null
                            ? TimeOfDay.now().minute
                            : int.parse(initialParts.group(2)!),
                      ),
                    );
                    if (picked == null) return;
                    final hour12 = picked.hourOfPeriod == 0
                        ? 12
                        : picked.hourOfPeriod;
                    final period = picked.period == DayPeriod.am ? 'AM' : 'PM';
                    _timeController.text =
                        '${hour12.toString().padLeft(2, '0')}:'
                        '${picked.minute.toString().padLeft(2, '0')} $period';
                  },
                  decoration: const InputDecoration(
                    labelText: 'Server time',
                    prefixIcon: Icon(Icons.access_time_rounded),
                  ),
                ),
                if (_serverDate.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Server date: $_serverDate',
                      style: const TextStyle(
                        color: AppTheme.muted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _submitting ? null : _submit,
                    icon: _submitting
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(_submitting ? 'Submitting…' : 'Submit'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _QrScannerPage extends StatefulWidget {
  const _QrScannerPage();

  @override
  State<_QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<_QrScannerPage> {
  bool _completed = false;

  void _onDetect(BarcodeCapture capture) {
    if (_completed) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim();
      if (value == null || value.isEmpty) continue;
      _completed = true;
      Navigator.of(context).pop(value);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan student QR code')),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(onDetect: _onDetect),
          const Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Position the student QR code inside the camera view.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
