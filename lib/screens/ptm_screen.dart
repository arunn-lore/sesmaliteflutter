import 'package:flutter/material.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';

class PtmScreen extends StatefulWidget {
  const PtmScreen({super.key, required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<PtmScreen> createState() => _PtmScreenState();
}

class _PtmScreenState extends State<PtmScreen> {
  late Future<_PtmSetup> _setup = widget.api
      .getTeacherRoles(widget.session)
      .then(_PtmSetup.fromRoles);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_PtmSetup>(
      future: _setup,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _PtmError(
            message: snapshot.error.toString(),
            onRetry: () => setState(
              () => _setup = widget.api
                  .getTeacherRoles(widget.session)
                  .then(_PtmSetup.fromRoles),
            ),
          );
        }
        final setup = snapshot.data!;
        if (setup.scopes.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Parent Teacher Meeting is available to class teachers and headmasters.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return _PtmWorkflow(
          session: widget.session,
          api: widget.api,
          setup: setup,
        );
      },
    );
  }
}

class _PtmWorkflow extends StatefulWidget {
  const _PtmWorkflow({
    required this.session,
    required this.api,
    required this.setup,
  });

  final AppSession session;
  final SesmaliteApi api;
  final _PtmSetup setup;

  @override
  State<_PtmWorkflow> createState() => _PtmWorkflowState();
}

class _PtmWorkflowState extends State<_PtmWorkflow> {
  static const _months = [
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
    'Jan',
    'Feb',
    'Mar',
  ];
  static const _guardians = [
    'Father',
    'Mother',
    'Father-Mother',
    'Brother',
    'Sister',
    'Grand father',
    'Grand Mother',
    'Cousin',
    'Guardian',
  ];

  late _PtmScope _scope = widget.setup.scopes.first;
  late String _month = _months[_monthIndex(DateTime.now().month)];
  int _mode = 0;
  List<Map<String, dynamic>> _topics = const [];
  List<Map<String, dynamic>> _students = const [];
  List<Map<String, dynamic>> _historyMonths = const [];
  bool _historySearched = false;
  final Map<int, Set<String>> _selectedTopics = {};
  final Map<String, TextEditingController> _customTopicText = {};
  final _guardianName = TextEditingController();
  final _targets = TextEditingController();
  final _nextSteps = TextEditingController();
  final _nextMeeting = TextEditingController();
  String? _studentId;
  String _attendee = _guardians.first;
  bool _studentAbsent = false;
  bool _loading = false;
  bool _submitting = false;
  String? _error;

  bool get _guardianNameRequired =>
      !{'Father', 'Mother', 'Father-Mother'}.contains(_attendee);

  @override
  void dispose() {
    _guardianName.dispose();
    _targets.dispose();
    _nextSteps.dispose();
    _nextMeeting.dispose();
    for (final controller in _customTopicText.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadData() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _topics = const [];
      _students = const [];
      _historyMonths = const [];
      _historySearched = false;
      _studentId = null;
      _selectedTopics.clear();
      _clearCustomTopicFields();
    });
    try {
      late final List<Map<String, dynamic>> students;
      var topics = <Map<String, dynamic>>[];
      if (_mode == 2) {
        students = await widget.api.getPtmHistoryStudents(
          session: widget.session,
          branch: _scope.branch,
          board: _scope.board,
          studentClass: _scope.studentClass,
          section: _scope.section,
        );
      } else {
        final response = await widget.api.getPtmStudentsAndTopics(
          session: widget.session,
          branch: _scope.branch,
          board: _scope.board,
          studentClass: _scope.studentClass,
          section: _scope.section,
          stage: _mode == 0 ? 'STUDENT' : 'PTM',
          month: _month,
        );
        students = (response['m_Item2'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .where(
              (item) =>
                  _intValue(item, 'studentId') != null &&
                  _value(item, 'studentName').isNotEmpty,
            )
            .toList(growable: false);
        topics = (response['m_Item1'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(growable: false);
      }
      if (!mounted) return;
      setState(() {
        _students = students;
        _topics = topics;
        _loading = false;
      });
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _loadHistoryMonths() async {
    final studentId = _studentId;
    if (studentId == null) {
      _showMessage('Select a student first.');
      return;
    }
    setState(() {
      _loading = true;
      _historyMonths = const [];
      _historySearched = false;
    });
    try {
      final months = await widget.api.getPtmHistoryMonths(
        session: widget.session,
        studentId: studentId,
        branch: _scope.branch,
        board: _scope.board,
        studentClass: _scope.studentClass,
        section: _scope.section,
      );
      if (!mounted) return;
      setState(() {
        _historyMonths = months;
        _historySearched = true;
        _loading = false;
      });
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _showHistoryDetails(Map<String, dynamic> month) async {
    final studentId = _studentId;
    if (studentId == null) return;
    final monthName = _value(month, 'Month');
    try {
      final details = await widget.api.getPtmHistoryDetails(
        session: widget.session,
        studentId: studentId,
        branch: _scope.branch,
        board: _scope.board,
        studentClass: _scope.studentClass,
        section: _scope.section,
        month: monthName,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('PTM - $monthName'),
          content: SizedBox(width: 360, child: _historyPreview(details)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } on SesmaliteApiException catch (error) {
      _showMessage(error.message);
    }
  }

  Future<void> _submit() async {
    final studentId = int.tryParse(_studentId ?? '');
    if (studentId == null) {
      _showMessage('Select a student first.');
      return;
    }
    final selectedTopics = _serializeTopics();
    if (_mode == 0) {
      for (var index = 0; index < _topics.length; index++) {
        if (_topics[index]['isRequired'] == true &&
            (selectedTopics[index]['cannedMessagesList'] as List).isEmpty) {
          _showMessage('${_value(_topics[index], 'listName')} is required.');
          return;
        }
      }
    } else if (_guardianNameRequired && _guardianName.text.trim().isEmpty) {
      _showMessage('Enter the parent or guardian name.');
      return;
    }

    final meeting = <String, Object?>{
      'studentId': studentId,
      'currentStd': _scope.studentClass,
      'currentSection': _scope.section,
      'currentBranch': _scope.branchCode,
      'currentBoard': _scope.boardId,
      'currentTeacher': widget.session.employeeId,
      'updatedBy': widget.session.employeeId,
      'stage': _mode == 0 ? 'STUDENT' : 'PTM',
      'month': _month,
    };
    if (_mode == 0) {
      meeting['selectedTopics'] = selectedTopics;
    } else {
      meeting.addAll({
        'attendee': _studentAbsent ? '-' : _attendee,
        'attendeeName': _studentAbsent
            ? '-'
            : _guardianNameRequired
            ? _guardianName.text.trim()
            : '-',
        'targets': _targets.text.trim(),
        'nextSteps': _nextSteps.text.trim(),
        'nextMeeting': _nextMeeting.text.trim(),
        'isAbsent': _studentAbsent ? 'Y' : 'N',
      });
    }

    setState(() => _submitting = true);
    try {
      final success = await widget.api.submitPtm(
        session: widget.session,
        meeting: meeting,
      );
      if (!success) {
        throw const SesmaliteApiException(
          'The server did not accept the PTM entry.',
        );
      }
      if (!mounted) return;
      _showMessage('PTM form submitted successfully.');
      _guardianName.clear();
      _targets.clear();
      _nextSteps.clear();
      _nextMeeting.clear();
      _studentAbsent = false;
      await _loadData();
    } on SesmaliteApiException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  List<Map<String, Object?>> _serializeTopics() {
    return [
      for (var index = 0; index < _topics.length; index++)
        {
          'listName': _value(_topics[index], 'listName'),
          'order': _intValue(_topics[index], 'order') ?? index,
          'cannedMessagesList': [
            for (final message in _selectedTopics[index] ?? const <String>{})
              message.contains('_____')
                  ? message.replaceAll(
                      '_____',
                      _customTopicText['$index:$message']?.text.trim() ?? '',
                    )
                  : message,
          ],
        },
    ];
  }

  void _toggleTopic(int index, String message, bool selected) {
    setState(() {
      final selection = _selectedTopics.putIfAbsent(index, () => <String>{});
      if (selected) {
        selection.add(message);
        if (message.contains('_____')) {
          _customTopicText.putIfAbsent(
            '$index:$message',
            TextEditingController.new,
          );
        }
      } else {
        selection.remove(message);
        _customTopicText.remove('$index:$message')?.dispose();
      }
    });
  }

  void _clearCustomTopicFields() {
    for (final controller in _customTopicText.values) {
      controller.dispose();
    }
    _customTopicText.clear();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final students = _students;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Student evaluation')),
                  ButtonSegment(value: 1, label: Text('PTM meeting')),
                  ButtonSegment(value: 2, label: Text('History')),
                ],
                selected: {_mode},
                onSelectionChanged: (value) {
                  setState(() {
                    _mode = value.first;
                    _topics = const [];
                    _students = const [];
                    _historyMonths = const [];
                    _historySearched = false;
                    _studentId = null;
                    _selectedTopics.clear();
                    _clearCustomTopicFields();
                  });
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<_PtmScope>(
                      initialValue: _scope,
                      decoration: const InputDecoration(labelText: 'Class'),
                      items: [
                        for (final scope in widget.setup.scopes)
                          DropdownMenuItem(
                            value: scope,
                            child: Text(scope.display),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _scope = value;
                            _students = const [];
                            _topics = const [];
                            _historyMonths = const [];
                            _historySearched = false;
                            _studentId = null;
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_mode != 2) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _month,
                        decoration: const InputDecoration(labelText: 'Month'),
                        items: [
                          for (final month in _months)
                            DropdownMenuItem(value: month, child: Text(month)),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() {
                              _month = value;
                              _students = const [];
                              _topics = const [];
                            });
                          }
                        },
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _loading ? null : _loadData,
                  icon: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search),
                  label: Text(
                    _loading
                        ? 'Loading...'
                        : _mode == 2
                        ? 'Load history students'
                        : 'Load students',
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              _error!,
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
          ),
        Expanded(
          child: students.isEmpty
              ? Center(
                  child: Text(
                    _loading
                        ? 'Loading student list...'
                        : 'Load students to begin.',
                    style: const TextStyle(color: AppTheme.muted),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue:
                          students.any(
                            (student) =>
                                _value(student, 'studentId') == _studentId,
                          )
                          ? _studentId
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Select student',
                      ),
                      items: [
                        for (final student in students)
                          DropdownMenuItem(
                            value: _value(student, 'studentId'),
                            child: Text(_value(student, 'studentName')),
                          ),
                      ],
                      onChanged: (value) => setState(() {
                        _studentId = value;
                        _historyMonths = const [];
                        _historySearched = false;
                      }),
                    ),
                    const SizedBox(height: 10),
                    if (_mode == 0) ..._topicWidgets(),
                    if (_mode == 1) ..._meetingWidgets(),
                    if (_mode == 2) ..._historyWidgets(),
                    if (_mode != 2) ...[
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _submitting ? null : _submit,
                        icon: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.save_outlined),
                        label: Text(_submitting ? 'Submitting...' : 'Submit'),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  List<Widget> _historyWidgets() {
    return [
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _loading ? null : _loadHistoryMonths,
          icon: const Icon(Icons.history),
          label: const Text('Load student PTM history'),
        ),
      ),
      if (_historyMonths.isEmpty)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            _historySearched
                ? 'No PTM history was found for this student.'
                : 'Choose a student and load their PTM history.',
            style: const TextStyle(color: AppTheme.muted),
          ),
        )
      else
        for (final month in _historyMonths)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const Icon(Icons.event_note),
              title: Text(_value(month, 'Month')),
              subtitle: Text(_value(month, 'AcademicYear')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showHistoryDetails(month),
            ),
          ),
    ];
  }

  Widget _historyPreview(Map<String, dynamic> details) {
    final absent = _value(details, 'isAbsent').toUpperCase() == 'Y';
    final attendeeName = _value(details, 'attendeeName');
    if (absent) {
      return const Text('The student was marked absent for this PTM.');
    }
    if (attendeeName.isEmpty || attendeeName.toLowerCase() == 'null') {
      return const Text('No PTM evaluation was entered for this month.');
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _historyDetail('Student ID', _value(details, 'studentId')),
          _historyDetail('Class', _value(details, 'currentStd')),
          _historyDetail('Section', _value(details, 'currentSection')),
          _historyDetail('Attendee', _value(details, 'attendee')),
          _historyDetail('Attendee name', attendeeName),
          _historyDetail('Current teacher', _value(details, 'currentTeacher')),
          _historyDetail('Next steps', _value(details, 'nextSteps')),
          _historyDetail(
            'Next meeting',
            _value(details, 'nextMeeting').isEmpty
                ? '-'
                : _value(details, 'nextMeeting'),
          ),
        ],
      ),
    );
  }

  Widget _historyDetail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Text('$label: ${value.isEmpty ? '-' : value}'),
    );
  }

  List<Widget> _topicWidgets() {
    if (_topics.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'No evaluation topics were returned for this class and month.',
            style: TextStyle(color: AppTheme.muted),
          ),
        ),
      ];
    }
    return [
      for (var index = 0; index < _topics.length; index++) _buildTopic(index),
    ];
  }

  Widget _buildTopic(int index) {
    final topic = _topics[index];
    final messages = topic['cannedMessagesList'] is List
        ? (topic['cannedMessagesList'] as List)
              .map((message) => message.toString())
              .toList(growable: false)
        : const <String>[];
    final selected = _selectedTopics[index] ?? const <String>{};
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        title: Text(
          _value(topic, 'listName'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: topic['isRequired'] == true
            ? const Text(
                'Required',
                style: TextStyle(color: Colors.red, fontSize: 11),
              )
            : null,
        children: [
          for (final message in messages) ...[
            CheckboxListTile(
              dense: true,
              value: selected.contains(message),
              title: Text(message),
              onChanged: (value) => _toggleTopic(index, message, value == true),
            ),
            if (selected.contains(message) && message.contains('_____'))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: TextField(
                  controller: _customTopicText['$index:$message'],
                  decoration: const InputDecoration(
                    labelText: 'Fill in the selected topic',
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  List<Widget> _meetingWidgets() {
    return [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Student absent'),
        value: _studentAbsent,
        onChanged: (value) => setState(() => _studentAbsent = value),
      ),
      if (!_studentAbsent) ...[
        DropdownButtonFormField<String>(
          initialValue: _attendee,
          decoration: const InputDecoration(labelText: 'Parent / guardian'),
          items: [
            for (final guardian in _guardians)
              DropdownMenuItem(value: guardian, child: Text(guardian)),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _attendee = value);
          },
        ),
        if (_guardianNameRequired)
          TextField(
            controller: _guardianName,
            decoration: const InputDecoration(
              labelText: 'Parent / guardian name',
            ),
          ),
      ],
      TextField(
        controller: _targets,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(labelText: 'Targets'),
      ),
      TextField(
        controller: _nextSteps,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(labelText: 'Next steps'),
      ),
      TextField(
        controller: _nextMeeting,
        readOnly: true,
        decoration: const InputDecoration(
          labelText: 'Next meeting date',
          suffixIcon: Icon(Icons.calendar_today_outlined),
        ),
        onTap: () async {
          final selected = await showDatePicker(
            context: context,
            initialDate: DateTime.now(),
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
          );
          if (selected != null) {
            _nextMeeting.text =
                '${selected.day.toString().padLeft(2, '0')}/'
                '${selected.month.toString().padLeft(2, '0')}/'
                '${selected.year}';
          }
        },
      ),
    ];
  }
}

class _PtmSetup {
  const _PtmSetup(this.scopes);

  factory _PtmSetup.fromRoles(Map<String, dynamic> roles) {
    final headmaster = _asMap(roles['m_Item3']);
    final classTeacher = _asMap(roles['m_Item4']);
    final isHeadmaster = _hasRole(headmaster);
    final role = isHeadmaster ? headmaster : classTeacher;
    if (!_hasRole(role)) {
      return const _PtmSetup([]);
    }

    final boardId = _value(role, 'board');
    final board = switch (boardId) {
      '1' => 'STATE',
      '2' => 'ICSE',
      _ =>
        boardId.toUpperCase() == 'STATE' || boardId.toUpperCase() == 'ICSE'
            ? boardId.toUpperCase()
            : 'CBSE',
    };
    final branch = _value(role, 'branch');
    final scopes = <_PtmScope>[];
    if (isHeadmaster) {
      final assigned = role['clas'];
      if (assigned is List) {
        for (final item in assigned) {
          final parts = item
              .toString()
              .replaceAll('[', '')
              .replaceAll(']', '')
              .split('/');
          if (parts.length >= 2) {
            scopes.add(
              _PtmScope(
                branch: branch,
                board: board,
                studentClass: parts.first.trim(),
                section: parts[1].trim(),
              ),
            );
          }
        }
      }
    } else {
      final studentClass = _value(role, 'clas');
      final section = _value(role, 'section');
      if (studentClass.isNotEmpty && section.isNotEmpty) {
        scopes.add(
          _PtmScope(
            branch: branch,
            board: board,
            studentClass: studentClass,
            section: section,
          ),
        );
      }
    }
    return _PtmSetup(scopes.toSet().toList(growable: false));
  }

  final List<_PtmScope> scopes;
}

class _PtmScope {
  const _PtmScope({
    required this.branch,
    required this.board,
    required this.studentClass,
    required this.section,
  });

  final String branch;
  final String board;
  final String studentClass;
  final String section;

  String get branchCode =>
      branch.toLowerCase().contains('mico') || branch.toUpperCase() == 'M'
      ? 'M'
      : 'B';

  int get boardId => switch (board.toUpperCase()) {
    'STATE' => 1,
    'ICSE' => 2,
    _ => 3,
  };

  String get display => '$studentClass • $section • $board • $branch';

  @override
  bool operator ==(Object other) =>
      other is _PtmScope &&
      other.branch == branch &&
      other.board == board &&
      other.studentClass == studentClass &&
      other.section == section;

  @override
  int get hashCode => Object.hash(branch, board, studentClass, section);
}

class _PtmError extends StatelessWidget {
  const _PtmError({required this.message, required this.onRetry});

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
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

int _monthIndex(int monthNumber) {
  final month = DateTime(2000, monthNumber).toString().substring(5, 7);
  const monthNumbers = [4, 5, 6, 7, 8, 9, 10, 11, 12, 1, 2, 3];
  final index = monthNumbers.indexOf(int.parse(month));
  return index < 0 ? 0 : index;
}

Map<String, dynamic> _asMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

String _value(Map<String, dynamic> map, String key) {
  for (final entry in map.entries) {
    if (entry.key.toLowerCase() == key.toLowerCase()) {
      return entry.value?.toString() ?? '';
    }
  }
  return '';
}

int? _intValue(Map<String, dynamic> map, String key) =>
    int.tryParse(_value(map, key));

bool _hasRole(Map<String, dynamic> role) {
  final id = _value(role, 'roleID');
  return id.isNotEmpty && id != '0';
}
