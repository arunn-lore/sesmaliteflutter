import 'package:flutter/material.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';

class HomeworkScreen extends StatefulWidget {
  const HomeworkScreen({super.key, required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<HomeworkScreen> createState() => _HomeworkScreenState();
}

class _HomeworkScreenState extends State<HomeworkScreen> {
  List<Map<String, dynamic>> _assignments = const [];
  List<Map<String, dynamic>> _students = const [];
  int? _selectedHomeworkId;
  int _requestId = 0;
  int _filter = 0;
  String _search = '';
  bool _loadingAssignments = true;
  bool _loadingStudents = false;
  String? _assignmentError;
  String? _studentError;

  @override
  void initState() {
    super.initState();
    _loadAssignments();
  }

  Future<void> _loadAssignments() async {
    setState(() {
      _loadingAssignments = true;
      _assignmentError = null;
    });
    try {
      final assignments = [
        ...await widget.api.getHomeworkAssignments(widget.session),
      ];
      assignments.sort((first, second) {
        final firstDate = _dateValue(_field(first, 'dateOfHomeWork'));
        final secondDate = _dateValue(_field(second, 'dateOfHomeWork'));
        return secondDate.compareTo(firstDate);
      });
      if (!mounted) return;
      final existing = assignments
          .where((item) => _intValue(item, 'homeworkId') == _selectedHomeworkId)
          .firstOrNull;
      final selected = existing ?? assignments.firstOrNull;
      final selectedId = _intValue(selected, 'homeworkId');
      setState(() {
        _assignments = assignments;
        _selectedHomeworkId = selectedId;
        if (assignments.isEmpty) _students = const [];
      });
      if (selectedId != null) {
        await _loadStudents(selectedId);
      }
    } on SesmaliteApiException catch (error) {
      if (mounted) setState(() => _assignmentError = error.message);
    } finally {
      if (mounted) setState(() => _loadingAssignments = false);
    }
  }

  Future<void> _selectHomework(int? homeworkId) async {
    if (homeworkId == null || homeworkId == _selectedHomeworkId) return;
    setState(() {
      _selectedHomeworkId = homeworkId;
      _students = const [];
      _search = '';
      _filter = 0;
    });
    await _loadStudents(homeworkId);
  }

  Future<void> _loadStudents(int homeworkId) async {
    final requestId = ++_requestId;
    setState(() {
      _loadingStudents = true;
      _studentError = null;
    });
    try {
      final students = [
        ...await widget.api.getHomeworkStudentTracking(
          session: widget.session,
          homeworkId: homeworkId,
        ),
      ];
      if (!mounted || requestId != _requestId) return;
      students.sort((first, second) {
        final firstName = _field(first, 'studentName')?.toLowerCase() ?? '';
        final secondName = _field(second, 'studentName')?.toLowerCase() ?? '';
        return firstName.compareTo(secondName);
      });
      setState(() => _students = students);
    } on SesmaliteApiException catch (error) {
      if (mounted && requestId == _requestId) {
        setState(() => _studentError = error.message);
      }
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _loadingStudents = false);
      }
    }
  }

  Map<String, dynamic>? get _selectedHomework {
    for (final assignment in _assignments) {
      if (_intValue(assignment, 'homeworkId') == _selectedHomeworkId) {
        return assignment;
      }
    }
    return null;
  }

  List<Map<String, dynamic>> get _visibleStudents {
    final query = _search.trim().toLowerCase();
    return _students
        .where((student) {
          final submitted = _isSubmitted(student);
          final matchesFilter = _filter == 0 || (_filter == 1) == submitted;
          final matchesSearch =
              query.isEmpty ||
              (_field(student, 'studentName')?.toLowerCase().contains(query) ??
                  false) ||
              (_field(student, 'sID')?.toLowerCase().contains(query) ?? false);
          return matchesFilter && matchesSearch;
        })
        .toList(growable: false);
  }

  int get _submittedCount => _students.where(_isSubmitted).length;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadAssignments,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          _introCard(),
          const SizedBox(height: 16),
          if (_loadingAssignments && _assignments.isEmpty)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_assignmentError != null)
            _ErrorCard(message: _assignmentError!, onRetry: _loadAssignments)
          else if (_assignments.isEmpty)
            const _EmptyHomework()
          else ...[
            _assignmentSelector(),
            const SizedBox(height: 14),
            if (_selectedHomework != null) _homeworkDetails(_selectedHomework!),
            const SizedBox(height: 14),
            _studentHeader(),
            if (_studentError != null) ...[
              const SizedBox(height: 8),
              _ErrorCard(
                message: _studentError!,
                onRetry: () {
                  final id = _selectedHomeworkId;
                  if (id != null) _loadStudents(id);
                },
              ),
            ] else if (_loadingStudents)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_visibleStudents.isEmpty)
              _EmptyStudents(
                message: _students.isEmpty
                    ? 'No students are assigned to this homework.'
                    : 'No students match this filter.',
              )
            else
              for (final student in _visibleStudents)
                _StudentCard(student: student),
          ],
        ],
      ),
    );
  }

  Widget _introCard() => Container(
    padding: const EdgeInsets.all(19),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF2E9C84), Color(0xFF207966)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(19),
    ),
    child: Row(
      children: [
        const Icon(Icons.menu_book_rounded, color: Colors.white, size: 33),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Homework tracker',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Review assignments and student submissions',
                style: TextStyle(color: Color(0xFFE0F4EF), fontSize: 12),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Refresh assignments',
          onPressed: _loadingAssignments ? null : _loadAssignments,
          color: Colors.white,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
  );

  Widget _assignmentSelector() => DropdownButtonFormField<int>(
    initialValue: _selectedHomeworkId,
    isExpanded: true,
    decoration: const InputDecoration(
      labelText: 'Homework date',
      prefixIcon: Icon(Icons.calendar_today_outlined),
    ),
    items: [
      for (final assignment in _assignments)
        if (_intValue(assignment, 'homeworkId') case final int id)
          DropdownMenuItem(
            value: id,
            child: Text(
              _formatDate(_field(assignment, 'dateOfHomeWork')),
              overflow: TextOverflow.ellipsis,
            ),
          ),
    ],
    onChanged: _loadingStudents ? null : _selectHomework,
  );

  Widget _homeworkDetails(Map<String, dynamic> homework) => Card(
    child: Padding(
      padding: const EdgeInsets.all(17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Assignment',
            style: TextStyle(
              color: AppTheme.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            _field(homework, 'homework') ?? 'Homework details unavailable',
            style: const TextStyle(
              color: AppTheme.ink,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.event_outlined, size: 17, color: AppTheme.muted),
              const SizedBox(width: 6),
              Text(
                _formatDate(_field(homework, 'dateOfHomeWork')),
                style: const TextStyle(color: AppTheme.muted, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _studentHeader() {
    final total = _students.length;
    final submitted = _submittedCount;
    final pending = total - submitted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Student submissions',
                style: TextStyle(
                  color: AppTheme.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh submissions',
              onPressed: _loadingStudents || _selectedHomeworkId == null
                  ? null
                  : () => _loadStudents(_selectedHomeworkId!),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        if (!_loadingStudents && _studentError == null) ...[
          Row(
            children: [
              _CountPill(
                label: 'Submitted',
                count: submitted,
                color: const Color(0xFF21845D),
              ),
              const SizedBox(width: 8),
              _CountPill(
                label: 'Pending',
                count: pending,
                color: const Color(0xFFB05B20),
              ),
              const SizedBox(width: 8),
              _CountPill(label: 'Total', count: total, color: AppTheme.primary),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (value) => setState(() => _search = value),
            decoration: const InputDecoration(
              labelText: 'Find a student',
              prefixIcon: Icon(Icons.search_rounded),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('All')),
              ButtonSegment(value: 1, label: Text('Submitted')),
              ButtonSegment(value: 2, label: Text('Pending')),
            ],
            selected: {_filter},
            onSelectionChanged: (selection) =>
                setState(() => _filter = selection.first),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({required this.student});

  final Map<String, dynamic> student;

  @override
  Widget build(BuildContext context) {
    final submitted = _isSubmitted(student);
    final color = submitted ? const Color(0xFF21845D) : const Color(0xFFB05B20);
    final name = _field(student, 'studentName') ?? 'Unnamed student';
    final studentId = _field(student, 'sID') ?? '—';
    final submittedDate = _field(student, 'dateOfSubmit');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.1),
          child: Icon(
            submitted ? Icons.check_rounded : Icons.schedule_rounded,
            color: color,
          ),
        ),
        title: Text(
          name,
          style: const TextStyle(
            color: AppTheme.ink,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          submitted
              ? 'ID $studentId · Submitted${submittedDate == null ? '' : ' ${_formatDate(submittedDate)}'}'
              : 'ID $studentId · Not submitted',
          style: const TextStyle(color: AppTheme.muted, fontSize: 12),
        ),
        trailing: Icon(
          submitted ? Icons.verified_rounded : Icons.pending_outlined,
          color: color,
          size: 20,
        ),
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              color: color,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 10),
          ),
        ],
      ),
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: AppTheme.coral, size: 32),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}

class _EmptyHomework extends StatelessWidget {
  const _EmptyHomework();

  @override
  Widget build(BuildContext context) => const _EmptyState(
    icon: Icons.menu_book_outlined,
    title: 'No homework assignments',
    message: 'Assignments assigned to you will appear here.',
  );
}

class _EmptyStudents extends StatelessWidget {
  const _EmptyStudents({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => _EmptyState(
    icon: Icons.people_outline_rounded,
    title: 'No students found',
    message: message,
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 25, horizontal: 18),
      child: Column(
        children: [
          Icon(icon, size: 38, color: AppTheme.primary),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

String? _field(Map<String, dynamic>? map, String field) {
  if (map == null) return null;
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

int? _intValue(Map<String, dynamic>? map, String field) =>
    int.tryParse(_field(map, field) ?? '');

bool _isSubmitted(Map<String, dynamic> student) {
  final value = _field(student, 'isSubmitted')?.toLowerCase();
  return value == 'true' || value == '1';
}

DateTime _dateValue(String? value) =>
    DateTime.tryParse(value ?? '') ?? DateTime(1970);

String _formatDate(String? value) {
  if (value == null) return 'Date unavailable';
  final date = DateTime.tryParse(value);
  if (date == null) return value;
  return '${date.day.toString().padLeft(2, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-${date.year}';
}
