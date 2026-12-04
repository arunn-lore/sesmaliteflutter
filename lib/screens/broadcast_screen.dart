import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';

class BroadcastScreen extends StatefulWidget {
  const BroadcastScreen({super.key, required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> {
  late Future<List<Map<String, dynamic>>> _history = widget.api
      .getBroadcastHistory(widget.session);

  Future<void> _refresh() async {
    final next = widget.api.getBroadcastHistory(widget.session);
    setState(() => _history = next);
    await next;
  }

  Future<void> _compose() async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            _BroadcastComposeScreen(session: widget.session, api: widget.api),
      ),
    );
    if (sent == true && mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Messages sent to selected school audiences',
                  style: TextStyle(color: AppTheme.muted, fontSize: 12),
                ),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
              FilledButton.icon(
                onPressed: _compose,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Compose'),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _history,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _BroadcastError(
                  message: snapshot.error.toString(),
                  onRetry: _refresh,
                );
              }
              final history = snapshot.data ?? const [];
              if (history.isEmpty) {
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    children: const [
                      SizedBox(height: 130),
                      Center(
                        child: Text(
                          'No broadcast messages yet.',
                          style: TextStyle(color: AppTheme.muted),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                  itemCount: history.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _BroadcastHistoryCard(
                    session: widget.session,
                    api: widget.api,
                    item: history[index],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BroadcastHistoryCard extends StatelessWidget {
  const _BroadcastHistoryCard({
    required this.session,
    required this.api,
    required this.item,
  });

  final AppSession session;
  final SesmaliteApi api;
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final id = _value(item, 'MsgID');
    final title = _value(item, 'msgTitle');
    final message = _value(item, 'msg');
    final attachment = _broadcastAttachment(item['url']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.campaign_outlined, color: AppTheme.primary),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title.isEmpty ? 'Broadcast message' : title,
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  [
                    _value(item, 'sentDate'),
                    _value(item, 'sentTime'),
                  ].where((part) => part.isNotEmpty).join(' '),
                  style: const TextStyle(color: AppTheme.muted, fontSize: 10),
                ),
              ],
            ),
            if (message.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                message,
                style: const TextStyle(color: AppTheme.ink, height: 1.4),
              ),
            ],
            if (attachment.isNotEmpty) ...[
              const SizedBox(height: 10),
              SelectableText(
                'Attachment: $attachment',
                style: const TextStyle(color: AppTheme.primary, fontSize: 12),
              ),
            ],
            if (id.isNotEmpty) ...[
              const Divider(height: 22),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _showRecipients(context, id),
                  icon: const Icon(Icons.people_outline, size: 18),
                  label: const Text('Recipient status'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showRecipients(BuildContext context, String messageId) async {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Recipient status'),
        content: SizedBox(
          width: 360,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: api.getBroadcastEmployeeHistory(
              session: session,
              messageId: messageId,
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 100,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return Text(snapshot.error.toString());
              }
              final recipients = snapshot.data ?? const [];
              if (recipients.isEmpty) {
                return const Text('No recipient status is available.');
              }
              return SizedBox(
                height: 300,
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: recipients.length,
                  itemBuilder: (context, index) {
                    final recipient = recipients[index];
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.person_outline),
                      title: Text(_value(recipient, 'empID')),
                      subtitle: Text(_value(recipient, 'status')),
                    );
                  },
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _BroadcastComposeScreen extends StatefulWidget {
  const _BroadcastComposeScreen({required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<_BroadcastComposeScreen> createState() =>
      _BroadcastComposeScreenState();
}

class _BroadcastComposeScreenState extends State<_BroadcastComposeScreen> {
  static const _branches = <String, String>{
    'M': 'Mico Layout',
    'B': 'Bilekahalli',
    'N': 'Nursery',
  };
  static const _boards = <String, String>{
    'STATE': 'State',
    'ICSE': 'ICSE',
    'CBSE': 'CBSE',
    'MONTESSORI': 'Montessori',
  };
  static const _roles = <String, String>{
    'ALL': 'All roles',
    'Principal': 'Principal',
    'Vice Principal': 'Vice Principal',
    'null': 'No role filter',
  };

  final _titleController = TextEditingController();
  final _messageController = TextEditingController();
  Set<String> _selectedBranches = {'ALL'};
  Set<String> _selectedBoards = {'ALL'};
  String _role = 'ALL';
  List<String> _selectedTeachers = [];
  PlatformFile? _attachment;
  bool _sending = false;

  List<String> _toggleSelection(
    Set<String> selected,
    String value,
    Set<String> allValues,
  ) {
    if (value == 'ALL') return ['ALL'];
    final next = {...selected}..remove('ALL');
    if (!next.add(value)) next.remove(value);
    return next.length == allValues.length ? ['ALL'] : next.toList();
  }

  Future<void> _selectTeachers() async {
    if (_selectedBranches.contains('ALL') || _selectedBoards.contains('ALL')) {
      _showMessage('Choose specific branches and boards first.');
      return;
    }
    try {
      final teachers = await widget.api.getBroadcastTeachers(
        session: widget.session,
        branches: _selectedBranches.toList(),
        boards: _selectedBoards.toList(),
      );
      if (!mounted) return;
      final selected = {..._selectedTeachers};
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Select teachers'),
            content: SizedBox(
              width: 360,
              height: 380,
              child: teachers.isEmpty
                  ? const Center(child: Text('No teachers found.'))
                  : ListView(
                      children: [
                        for (final teacher in teachers)
                          CheckboxListTile(
                            dense: true,
                            value: selected.contains(teacher),
                            title: Text(teacher),
                            onChanged: (checked) => setDialogState(() {
                              if (checked == true) {
                                selected.add(teacher);
                              } else {
                                selected.remove(teacher);
                              }
                            }),
                          ),
                      ],
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Apply'),
              ),
            ],
          ),
        ),
      );
      if (!mounted) return;
      setState(() => _selectedTeachers = selected.toList());
    } on SesmaliteApiException catch (error) {
      _showMessage(error.message);
    }
  }

  Future<void> _pickAttachment() async {
    try {
      final file = await FilePicker.pickFile();
      if (file != null && mounted) setState(() => _attachment = file);
    } on PlatformException catch (error) {
      if (mounted) _showMessage(error.message ?? 'Could not open file picker.');
    }
  }

  Future<void> _requestSend() async {
    if (_titleController.text.trim().isEmpty) {
      _showMessage('Title cannot be empty.');
      return;
    }
    if (_messageController.text.trim().isEmpty) {
      _showMessage('Message cannot be empty.');
      return;
    }
    if (_selectedBranches.isEmpty || _selectedBoards.isEmpty) {
      _showMessage('Select at least one branch and board.');
      return;
    }
    if (_role == 'null' && _selectedTeachers.isEmpty) {
      _showMessage('Select a role or add individual teachers.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm broadcast'),
        content: Text(
          'Send "${_titleController.text.trim()}" to '
          '${_audienceDescription()}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _send();
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      final attachment = _attachment;
      final attachments = <String, String>{};
      if (attachment != null) {
        attachments[attachment.name] = await base64.encoder
            .bind(attachment.readAsByteStream())
            .join();
      }

      final result = await widget.api.sendBroadcast(
        session: widget.session,
        title: _titleController.text.trim(),
        message: _messageController.text.trim(),
        branches: _selectedBranches.toList(),
        boards: _selectedBoards.toList(),
        role: _role,
        employeeIds: _selectedTeachers
            .map((teacher) => teacher.split('-').first.trim())
            .where((id) => id.isNotEmpty)
            .toList(),
        attachmentData: attachments,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result)));
      Navigator.of(context).pop(true);
    } on SesmaliteApiException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _audienceDescription() {
    final branchNames = _selectedBranches.contains('ALL')
        ? 'all branches'
        : _selectedBranches.map((code) => _branches[code]).join(', ');
    final boardNames = _selectedBoards.contains('ALL')
        ? 'all boards'
        : _selectedBoards.map((code) => _boards[code]).join(', ');
    final roleName = _roles[_role] ?? _role;
    final teachers = _selectedTeachers.isEmpty
        ? ''
        : ' and ${_selectedTeachers.length} selected teachers';
    return '$branchNames, $boardNames, $roleName$teachers';
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Compose broadcast')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          TextField(
            controller: _titleController,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _messageController,
            minLines: 4,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Message'),
          ),
          const SizedBox(height: 20),
          _selectionGroup(
            title: 'Branches',
            options: _branches,
            selection: _selectedBranches,
            onSelected: (values) =>
                setState(() => _selectedBranches = values.toSet()),
          ),
          const SizedBox(height: 12),
          _selectionGroup(
            title: 'Boards',
            options: _boards,
            selection: _selectedBoards,
            onSelected: (values) =>
                setState(() => _selectedBoards = values.toSet()),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _role,
            decoration: const InputDecoration(labelText: 'Role'),
            items: [
              for (final entry in _roles.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _role = value);
            },
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _sending ? null : _selectTeachers,
            icon: const Icon(Icons.person_add_alt_1_outlined),
            label: Text(
              _selectedTeachers.isEmpty
                  ? 'Add individual teachers'
                  : '${_selectedTeachers.length} teachers selected',
            ),
          ),
          OutlinedButton.icon(
            onPressed: _sending ? null : _pickAttachment,
            icon: const Icon(Icons.attach_file),
            label: Text(_attachment?.name ?? 'Attach one file'),
          ),
          if (_attachment != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() => _attachment = null),
                child: const Text('Remove attachment'),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _sending ? null : _requestSend,
            icon: _sending
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send_outlined),
            label: Text(_sending ? 'Sending...' : 'Review and send'),
          ),
        ],
      ),
    );
  }

  Widget _selectionGroup({
    required String title,
    required Map<String, String> options,
    required Set<String> selection,
    required ValueChanged<List<String>> onSelected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
        Wrap(
          spacing: 7,
          runSpacing: 4,
          children: [
            for (final entry in {'ALL': 'All', ...options}.entries)
              FilterChip(
                label: Text(entry.value),
                selected: selection.contains(entry.key),
                onSelected: (selected) {
                  final all = {...options.keys};
                  onSelected(
                    _toggleSelection(selection, entry.key, all).toList(),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _BroadcastError extends StatelessWidget {
  const _BroadcastError({required this.message, required this.onRetry});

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

String _value(Map<String, dynamic> item, String key) {
  for (final entry in item.entries) {
    if (entry.key.toLowerCase() == key.toLowerCase()) {
      return entry.value?.toString() ?? '';
    }
  }
  return '';
}

String _broadcastAttachment(Object? value) {
  if (value is List) {
    return value
        .map((item) => item?.toString() ?? '')
        .where((item) => item.isNotEmpty && !item.contains('Empty'))
        .join(', ');
  }
  final text = value?.toString() ?? '';
  return text.isEmpty || text.contains('Empty') ? '' : text;
}
