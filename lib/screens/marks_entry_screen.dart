import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';

class MarksEntryScreen extends StatefulWidget {
  const MarksEntryScreen({super.key, required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<MarksEntryScreen> createState() => _MarksEntryScreenState();
}

class _MarksEntryScreenState extends State<MarksEntryScreen> {
  late Future<_MarksSetup> _setup = _loadSetup();

  Future<_MarksSetup> _loadSetup() async {
    final results = await Future.wait<Object?>([
      widget.api.getTeacherRoles(widget.session),
      widget.api.getMarkExamDescriptions(widget.session),
    ]);
    return _MarksSetup(
      roles: results[0] as Map<String, dynamic>,
      exams: results[1] as List<Map<String, dynamic>>,
    );
  }

  void _reload() => setState(() => _setup = _loadSetup());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_MarksSetup>(
      future: _setup,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _MarksError(
            message: snapshot.error.toString(),
            onRetry: _reload,
          );
        }
        final setup = snapshot.data!;
        final classRole = _asMap(setup.roles['m_Item4']);
        final subjectRole = _asMap(setup.roles['m_Item5']);
        final hasClassRole = _hasRole(classRole);
        final hasSubjectRole = _hasRole(subjectRole);
        if (!hasClassRole && !hasSubjectRole) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Your account does not have permission to enter marks.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final forms = <Widget>[];
        final tabs = <Tab>[];
        if (hasClassRole) {
          tabs.add(const Tab(text: 'Class Teacher'));
          forms.add(
            _MarksEntryForm(
              session: widget.session,
              api: widget.api,
              setup: setup,
              role: classRole,
              isClassTeacher: true,
            ),
          );
        }
        if (hasSubjectRole) {
          tabs.add(const Tab(text: 'Subject Teacher'));
          forms.add(
            _MarksEntryForm(
              session: widget.session,
              api: widget.api,
              setup: setup,
              role: subjectRole,
              isClassTeacher: false,
            ),
          );
        }
        return DefaultTabController(
          length: tabs.length,
          child: Column(
            children: [
              TabBar(
                tabs: tabs,
                labelColor: AppTheme.primary,
                indicatorColor: AppTheme.primary,
              ),
              Expanded(child: TabBarView(children: forms)),
            ],
          ),
        );
      },
    );
  }
}

class _MarksEntryForm extends StatefulWidget {
  const _MarksEntryForm({
    required this.session,
    required this.api,
    required this.setup,
    required this.role,
    required this.isClassTeacher,
  });

  final AppSession session;
  final SesmaliteApi api;
  final _MarksSetup setup;
  final Map<String, dynamic> role;
  final bool isClassTeacher;

  @override
  State<_MarksEntryForm> createState() => _MarksEntryFormState();
}

class _MarksEntryFormState extends State<_MarksEntryForm> {
  String? _exam;
  String? _selectedSubject;
  String? _selectedAssignment;
  List<String> _classSubjects = const [];
  List<_MarksStudent> _students = const [];
  final Map<String, TextEditingController> _markFields = {};
  final Map<String, TextEditingController> _attendanceFields = {};
  final Map<String, List<TextEditingController>> _faFields = {};
  final Set<String> _blockedStudents = {};
  final Set<String> _absentStudents = {};
  bool _attendanceValid = false;
  bool _loadingSubjects = false;
  bool _loadingStudents = false;
  bool _saving = false;
  String? _error;

  String get _board => _value(widget.role, 'board');
  String get _studentClass => _value(widget.role, 'clas');
  bool get _specialFa =>
      (_studentClass == '10' || (_studentClass == '9' && _board == '1')) &&
      (_exam?.contains('FA') ?? false);

  List<_MarkAssignment> get _assignments {
    final rawAssignments = widget.role['subjects'];
    final tempAssignments = widget.role['tempSubjects'];
    final assignments = [
      ..._parseAssignments(rawAssignments),
      ..._parseAssignments(tempAssignments),
    ];
    return {for (final assignment in assignments) assignment.value: assignment}
        .values
        .toList(growable: false);
  }

  List<String> get _availableExams {
    if (widget.isClassTeacher) {
      return _examNames(
        widget.setup.exams,
        board: _board,
        studentClass: _studentClass,
      );
    }
    final assignment = _currentAssignment;
    if (assignment == null) return const [];
    return _examNames(
      widget.setup.exams,
      board: assignment.board,
      studentClass: assignment.studentClass,
    );
  }

  _MarkAssignment? get _currentAssignment {
    for (final assignment in _assignments) {
      if (assignment.value == _selectedAssignment) return assignment;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    if (!widget.isClassTeacher && _assignments.isNotEmpty) {
      _selectedAssignment = _assignments.first.value;
    }
    final exams = _availableExams;
    if (exams.isNotEmpty) _exam = exams.first;
    if (widget.isClassTeacher && _exam != null) {
      _loadClassSubjects();
    }
  }

  @override
  void dispose() {
    _clearStudentFields();
    super.dispose();
  }

  Future<void> _loadClassSubjects() async {
    final exam = _exam;
    if (exam == null) return;
    setState(() {
      _loadingSubjects = true;
      _error = null;
      _selectedSubject = null;
      _students = const [];
      _clearStudentFields();
    });
    try {
      final subjects = await widget.api.getMarkSubjectsForExam(
        session: widget.session,
        board: _board,
        studentClass: _studentClass,
        examDescription: exam,
      );
      if (!mounted) return;
      setState(() {
        _classSubjects = subjects;
        _selectedSubject = subjects.isEmpty ? null : subjects.first;
        _loadingSubjects = false;
      });
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _classSubjects = const [];
        _loadingSubjects = false;
        _error = error.message;
      });
    }
  }

  Future<void> _loadStudents() async {
    final exam = _exam;
    final filters = _studentFilters(exam);
    if (exam == null || filters == null) {
      _showMessage('Select an exam and subject first.');
      return;
    }
    setState(() {
      _loadingStudents = true;
      _error = null;
      _students = const [];
      _clearStudentFields();
    });
    try {
      final response = await widget.api.getMarksEntryStudents(
        session: widget.session,
        filters: filters,
      );
      final errorMessage = response['errorMessage']?.toString();
      if (errorMessage != null && errorMessage != 'null') {
        throw SesmaliteApiException(errorMessage);
      }
      final rawStudents = response['marksEntryStudentDetails'];
      if (rawStudents is! List) {
        throw const SesmaliteApiException(
          'The server returned no marks student list.',
        );
      }
      final students = rawStudents
          .whereType<Map>()
          .map(
            (student) =>
                _MarksStudent.fromMap(Map<String, dynamic>.from(student)),
          )
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _students = students;
        _attendanceValid =
            response['isAttendanceValid']?.toString().toLowerCase() == 'true';
        _loadingStudents = false;
        for (final student in students) {
          _markFields[student.id] = TextEditingController();
          _attendanceFields[student.id] = TextEditingController(
            text: student.attendance,
          );
          _faFields[student.id] = List.generate(
            3,
            (index) => TextEditingController(),
          );
        }
      });
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingStudents = false;
        _error = error.message;
      });
    }
  }

  Map<String, Object?>? _studentFilters(String? exam) {
    if (exam == null) return null;
    if (widget.isClassTeacher) {
      final selected = _selectedSubject;
      if (selected == null) return null;
      final parts = selected.split(':');
      if (parts.length < 2) return null;
      return {
        'branch': _value(widget.role, 'branch'),
        'board': _board,
        'clas': _studentClass,
        'section': _value(widget.role, 'section'),
        'gender': _value(widget.role, 'gender'),
        'subject': parts.sublist(1).join(':'),
        'subject_id': parts.first,
        'testDesc': exam,
        'role': '5',
      };
    }

    final assignment = _currentAssignment;
    if (assignment == null) return null;
    return {
      'branch': assignment.branch,
      'board': assignment.boardId,
      'clas': assignment.studentClass,
      'section': assignment.section,
      'gender': assignment.gender,
      'subject': assignment.subject,
      'subject_id': assignment.subjectId,
      'testDesc': exam,
      'role': '6',
    };
  }

  Future<void> _save() async {
    if (_students.isEmpty || _saving) return;
    if (_students.any((student) => student.hasSavedMarks)) {
      _showMessage('Marks are already saved for this exam and subject.');
      return;
    }
    final exam = _exam;
    final filters = _studentFilters(exam);
    if (exam == null || filters == null) return;
    final entries = <Map<String, Object?>>[];
    final subject = _subjectParts();
    if (subject == null) {
      _showMessage('Select a valid subject before saving.');
      return;
    }
    final boardId = int.tryParse(filters['board']?.toString() ?? '');
    final roleId = int.tryParse(filters['role']?.toString() ?? '');
    if (boardId == null || roleId == null) {
      _showMessage('The selected marks assignment is invalid.');
      return;
    }
    for (final student in _students) {
      final absent = _absentStudents.contains(student.id);
      final marks = _specialFa
          ? _faFields[student.id]!
                .map((field) => absent ? '-1' : field.text.trim())
                .toList()
          : [absent ? '-1' : (_markFields[student.id]?.text.trim() ?? '')];
      if (marks.any((mark) => mark.isEmpty)) {
        _showMessage('Enter marks for every student or mark them absent.');
        return;
      }
      if (marks.any((mark) {
        final value = double.tryParse(mark);
        return value == null || !value.isFinite;
      })) {
        _showMessage('Marks must be numeric, or use the absent checkbox.');
        return;
      }
      final attendance = _attendanceFields[student.id]?.text.trim() ?? '0';
      final attendanceValue = _attendanceValid && widget.isClassTeacher
          ? double.tryParse(attendance)
          : 0.0;
      if (_attendanceValid &&
          widget.isClassTeacher &&
          (attendanceValue == null || !attendanceValue.isFinite)) {
        _showMessage('Enter attendance for every student.');
        return;
      }
      final studentId = int.tryParse(student.id);
      if (studentId == null) {
        _showMessage(
          'A student record has an invalid ID; marks were not saved.',
        );
        return;
      }
      final markLine = [subject.$1, subject.$2, ...marks].join(':');
      entries.add({
        'id': studentId,
        'attendance': attendanceValue ?? 0,
        'isBlocked': _blockedStudents.contains(student.id) ? 1 : 0,
        'marks': [markLine],
      });
    }

    setState(() => _saving = true);
    try {
      final response = await widget.api.saveMarksEntry(
        session: widget.session,
        marks: {
          'board': boardId,
          'role': roleId,
          'examDesc': exam,
          'studentClass': filters['clas'],
          'studentWithMarks': entries,
        },
      );
      final status = response['response']?.toString();
      if (status != '200') {
        throw SesmaliteApiException(
          response['message']?.toString().trim().isNotEmpty == true
              ? response['message'].toString()
              : 'The server did not save the marks.',
        );
      }
      if (!mounted) return;
      _showMessage('Marks saved successfully.');
      setState(() {
        _students = _students
            .map((student) => student.copyWith(hasSavedMarks: true))
            .toList(growable: false);
      });
    } on SesmaliteApiException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  (String, String)? _subjectParts() {
    if (widget.isClassTeacher) {
      final parts = _selectedSubject?.split(':') ?? const [];
      if (parts.length < 2) return null;
      return (parts.first, parts.sublist(1).join(':'));
    }
    final assignment = _currentAssignment;
    if (assignment == null) return null;
    return (assignment.subjectId, assignment.subject);
  }

  void _clearStudentFields() {
    for (final controller in _markFields.values) {
      controller.dispose();
    }
    for (final controller in _attendanceFields.values) {
      controller.dispose();
    }
    for (final controllers in _faFields.values) {
      for (final controller in controllers) {
        controller.dispose();
      }
    }
    _markFields.clear();
    _attendanceFields.clear();
    _faFields.clear();
    _blockedStudents.clear();
    _absentStudents.clear();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final exams = _availableExams;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            children: [
              if (!widget.isClassTeacher) ...[
                DropdownButtonFormField<String>(
                  initialValue: _selectedAssignment,
                  decoration: const InputDecoration(
                    labelText: 'Class / subject',
                  ),
                  items: [
                    for (final assignment in _assignments)
                      DropdownMenuItem(
                        value: assignment.value,
                        child: Text(
                          assignment.display,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedAssignment = value;
                      _students = const [];
                      _exam = null;
                      _clearStudentFields();
                    });
                    final available = _availableExams;
                    if (available.isNotEmpty) {
                      setState(() => _exam = available.first);
                    }
                  },
                ),
                const SizedBox(height: 10),
              ] else
                _ClassRoleCard(role: widget.role),
              DropdownButtonFormField<String>(
                initialValue: exams.contains(_exam) ? _exam : null,
                decoration: const InputDecoration(labelText: 'Exam'),
                items: [
                  for (final exam in exams)
                    DropdownMenuItem(value: exam, child: Text(exam)),
                ],
                onChanged: (value) {
                  setState(() {
                    _exam = value;
                    _students = const [];
                    _clearStudentFields();
                  });
                  if (widget.isClassTeacher) _loadClassSubjects();
                },
              ),
              if (widget.isClassTeacher) ...[
                const SizedBox(height: 10),
                if (_loadingSubjects)
                  const LinearProgressIndicator()
                else
                  DropdownButtonFormField<String>(
                    initialValue: _classSubjects.contains(_selectedSubject)
                        ? _selectedSubject
                        : null,
                    decoration: const InputDecoration(labelText: 'Subject'),
                    items: [
                      for (final subject in _classSubjects)
                        DropdownMenuItem(
                          value: subject,
                          child: Text(_subjectLabel(subject)),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      _selectedSubject = value;
                      _students = const [];
                      _clearStudentFields();
                    }),
                  ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _loadingStudents || _saving ? null : _loadStudents,
                icon: _loadingStudents
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.people_outline),
                label: Text(_loadingStudents ? 'Loading...' : 'Load students'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ],
              if (_students.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  '${_students.length} students',
                  style: const TextStyle(
                    color: AppTheme.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                for (final student in _students) _studentCard(student),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'Saving...' : 'Save marks'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _studentCard(_MarksStudent student) {
    final saved = student.hasSavedMarks;
    final isAbsent = _absentStudents.contains(student.id);
    final fields = _faFields[student.id] ?? const <TextEditingController>[];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    student.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (student.isRte)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Block', style: TextStyle(fontSize: 11)),
                      Checkbox(
                        semanticLabel: 'Block student',
                        value: _blockedStudents.contains(student.id),
                        onChanged: saved
                            ? null
                            : (value) => setState(() {
                                if (value == true) {
                                  _blockedStudents.add(student.id);
                                } else {
                                  _blockedStudents.remove(student.id);
                                }
                              }),
                      ),
                    ],
                  ),
                if (!saved)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Absent', style: TextStyle(fontSize: 11)),
                      Checkbox(
                        semanticLabel: 'Absent student',
                        value: isAbsent,
                        onChanged: (value) => setState(() {
                          if (value == true) {
                            _absentStudents.add(student.id);
                          } else {
                            _absentStudents.remove(student.id);
                          }
                        }),
                      ),
                    ],
                  ),
                if (saved)
                  const Icon(
                    Icons.lock_outline,
                    color: AppTheme.muted,
                    size: 18,
                  ),
              ],
            ),
            if (_specialFa)
              Row(
                children: [
                  for (var index = 0; index < fields.length; index++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: index == 2 ? 0 : 7),
                        child: _numberField(
                          fields[index],
                          label: [
                            'Activity 1',
                            'Activity 2',
                            'Achievement',
                          ][index],
                          enabled: !saved && !isAbsent,
                        ),
                      ),
                    ),
                ],
              )
            else
              _numberField(
                _markFields[student.id]!,
                label: saved ? 'Saved marks: ${student.savedMarks}' : 'Marks',
                enabled: !saved && !isAbsent,
              ),
            if (widget.isClassTeacher && _attendanceValid) ...[
              const SizedBox(height: 8),
              _numberField(
                _attendanceFields[student.id]!,
                label: 'Attendance',
                enabled: !saved,
              ),
            ],
            if (student.isRte && !saved)
              const Text(
                'RTE / block',
                style: TextStyle(color: AppTheme.muted, fontSize: 10),
              ),
            if (!saved)
              const Text(
                'Absent students are saved with -1 marks.',
                style: TextStyle(color: AppTheme.muted, fontSize: 10),
              ),
          ],
        ),
      ),
    );
  }

  Widget _numberField(
    TextEditingController controller, {
    required String label,
    required bool enabled,
  }) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[-0-9.]'))],
      decoration: InputDecoration(labelText: label, isDense: true),
    );
  }

  String _subjectLabel(String subject) {
    final parts = subject.split(':');
    return parts.length > 1 ? parts.sublist(1).join(':') : subject;
  }
}

class _ClassRoleCard extends StatelessWidget {
  const _ClassRoleCard({required this.role});

  final Map<String, dynamic> role;

  @override
  Widget build(BuildContext context) {
    final boardId = _value(role, 'board');
    final board = switch (boardId) {
      '1' => 'STATE',
      '2' => 'ICSE',
      _ => 'CBSE',
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: const Icon(Icons.school_outlined, color: AppTheme.primary),
        title: Text('$board • ${_value(role, 'clas')}'),
        subtitle: Text(
          '${_value(role, 'section')} • ${_value(role, 'branch')}',
        ),
      ),
    );
  }
}

class _MarksError extends StatelessWidget {
  const _MarksError({required this.message, required this.onRetry});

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

class _MarksSetup {
  const _MarksSetup({required this.roles, required this.exams});

  final Map<String, dynamic> roles;
  final List<Map<String, dynamic>> exams;
}

class _MarksStudent {
  const _MarksStudent({
    required this.id,
    required this.name,
    required this.isRte,
    required this.attendance,
    required this.hasSavedMarks,
    required this.savedMarks,
  });

  factory _MarksStudent.fromMap(Map<String, dynamic> map) {
    final id = _value(map, 'id');
    final name = _value(map, 'name');
    if (int.tryParse(id) == null || name.isEmpty) {
      throw const SesmaliteApiException(
        'The server returned a student record without a valid ID or name.',
      );
    }
    final rawMarks = map['marks'];
    final hasMarks = rawMarks != null && rawMarks.toString() != 'null';
    final savedMarks = rawMarks is List
        ? rawMarks.map((value) => value.toString()).join(', ')
        : rawMarks?.toString() ?? '';
    return _MarksStudent(
      id: id,
      name: name,
      isRte: _value(map, 'isRTE').toLowerCase() == 'true',
      attendance: _value(map, 'attendance'),
      hasSavedMarks: hasMarks,
      savedMarks: savedMarks,
    );
  }

  final String id;
  final String name;
  final bool isRte;
  final String attendance;
  final bool hasSavedMarks;
  final String savedMarks;

  _MarksStudent copyWith({bool? hasSavedMarks}) => _MarksStudent(
    id: id,
    name: name,
    isRte: isRte,
    attendance: attendance,
    hasSavedMarks: hasSavedMarks ?? this.hasSavedMarks,
    savedMarks: savedMarks,
  );
}

class _MarkAssignment {
  const _MarkAssignment({
    required this.studentClass,
    required this.section,
    required this.subject,
    required this.subjectId,
    required this.gender,
    required this.board,
    required this.branch,
  });

  final String studentClass;
  final String section;
  final String subject;
  final String subjectId;
  final String gender;
  final String board;
  final String branch;

  String get boardId => switch (board) {
    'STATE' => '1',
    'ICSE' => '2',
    _ => '3',
  };

  String get value =>
      '$studentClass/$section/$subject/$subjectId/$gender/$board/$branch';

  String get display => '$studentClass • $section • $subject • $board';
}

List<_MarkAssignment> _parseAssignments(Object? value) {
  if (value is! List) return const [];
  final assignments = <_MarkAssignment>[];
  for (final item in value) {
    final parts = item.toString().split('/');
    if (parts.length < 7) continue;
    assignments.add(
      _MarkAssignment(
        studentClass: parts[0].trim(),
        section: parts[1].trim(),
        subject: parts[2].trim(),
        subjectId: parts[3].trim(),
        gender: parts[4].trim(),
        board: parts[5].trim(),
        branch: parts[6].trim(),
      ),
    );
  }
  return assignments;
}

List<String> _examNames(
  List<Map<String, dynamic>> exams, {
  required String board,
  required String studentClass,
}) {
  final names = <String>[];
  for (final exam in exams) {
    if (_value(exam, 'board') != board ||
        _value(exam, 'examClass') != studentClass) {
      continue;
    }
    final descriptions = exam['testDesriptions'];
    if (descriptions is List) {
      names.addAll(descriptions.map((item) => item.toString()));
    }
  }
  return names.toSet().toList(growable: false);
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

bool _hasRole(Map<String, dynamic> role) {
  final id = _value(role, 'roleID');
  return id.isNotEmpty && id != '0';
}
