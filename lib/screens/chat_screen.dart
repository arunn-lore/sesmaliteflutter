import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _searchController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _chats = _loadChats();
  String _query = '';

  Future<List<Map<String, dynamic>>> _loadChats() =>
      widget.api.getRecentChats(widget.session);

  void _reload() => setState(() => _chats = _loadChats());

  Future<void> _openContacts() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            _ChatContactsScreen(session: widget.session, api: widget.api),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openConversation(Map<String, dynamic> chat) async {
    final userId = _value(chat, 'UserId') ?? '';
    final name = _value(chat, 'FullName') ?? userId;
    if (userId.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _PrivateChatScreen(
          session: widget.session,
          api: widget.api,
          otherUserId: userId,
          otherUserName: name,
        ),
      ),
    );
    if (mounted) _reload();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            labelColor: AppTheme.primary,
            indicatorColor: AppTheme.primary,
            tabs: [
              Tab(text: 'Private'),
              Tab(text: 'Groups'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _privateChats(),
                _GroupChatListScreen(session: widget.session, api: widget.api),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _privateChats() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _chats,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ChatError(
            message: snapshot.error.toString(),
            onRetry: _reload,
          );
        }
        final allChats = snapshot.data ?? const [];
        final chats = allChats
            .where((chat) {
              final name = _value(chat, 'FullName')?.toLowerCase() ?? '';
              final message = _value(chat, 'LastMessage')?.toLowerCase() ?? '';
              return name.contains(_query) || message.contains(_query);
            })
            .toList(growable: false);

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search conversations',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  final next = _loadChats();
                  setState(() => _chats = next);
                  await next;
                },
                child: chats.isEmpty
                    ? ListView(
                        children: [
                          const SizedBox(height: 130),
                          Center(
                            child: Text(
                              allChats.isEmpty
                                  ? 'No conversations yet.'
                                  : 'No conversations match your search.',
                              style: const TextStyle(color: AppTheme.muted),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                        itemCount: chats.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final chat = chats[index];
                          final unseen =
                              int.tryParse(_value(chat, 'UnseenCount') ?? '') ??
                              0;
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.primary.withValues(
                                alpha: 0.1,
                              ),
                              child: Text(
                                (_value(chat, 'FullName') ?? '?')
                                    .characters
                                    .first
                                    .toUpperCase(),
                                style: const TextStyle(
                                  color: AppTheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            title: Text(
                              _value(chat, 'FullName') ?? 'Unknown user',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              _value(chat, 'LastMessage') ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  _value(chat, 'LastMessageTime') ?? '',
                                  style: const TextStyle(
                                    color: AppTheme.muted,
                                    fontSize: 10,
                                  ),
                                ),
                                if (unseen > 0) ...[
                                  const SizedBox(height: 5),
                                  CircleAvatar(
                                    radius: 10,
                                    backgroundColor: AppTheme.primary,
                                    child: Text(
                                      '$unseen',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            onTap: () => _openConversation(chat),
                          );
                        },
                      ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _openContacts,
                    icon: const Icon(Icons.edit_square),
                    label: const Text('New conversation'),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ChatContactsScreen extends StatefulWidget {
  const _ChatContactsScreen({required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<_ChatContactsScreen> createState() => _ChatContactsScreenState();
}

class _ChatContactsScreenState extends State<_ChatContactsScreen> {
  final _searchController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _contacts = widget.api
      .getChatTeachers(widget.session);
  String _query = '';

  Future<void> _open(Map<String, dynamic> contact) async {
    final userId = _value(contact, 'uid') ?? '';
    final name = _value(contact, 'fullname') ?? userId;
    if (userId.isEmpty || userId == widget.session.employeeId) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _PrivateChatScreen(
          session: widget.session,
          api: widget.api,
          otherUserId: userId,
          otherUserName: name,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New conversation')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _contacts,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ChatError(
              message: snapshot.error.toString(),
              onRetry: () => setState(
                () => _contacts = widget.api.getChatTeachers(widget.session),
              ),
            );
          }
          final contacts = (snapshot.data ?? const [])
              .where((contact) {
                final id = _value(contact, 'uid') ?? '';
                final name = _value(contact, 'fullname')?.toLowerCase() ?? '';
                return id != widget.session.employeeId &&
                    (name.contains(_query) ||
                        id.toLowerCase().contains(_query));
              })
              .toList(growable: false);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    hintText: 'Search staff',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: contacts.length,
                  itemBuilder: (context, index) {
                    final contact = contacts[index];
                    return ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.person_outline),
                      ),
                      title: Text(
                        _value(contact, 'fullname') ?? 'Staff member',
                      ),
                      subtitle: Text(_value(contact, 'uid') ?? ''),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _open(contact),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PrivateChatScreen extends StatefulWidget {
  const _PrivateChatScreen({
    required this.session,
    required this.api,
    required this.otherUserId,
    required this.otherUserName,
  });

  final AppSession session;
  final SesmaliteApi api;
  final String otherUserId;
  final String otherUserName;

  @override
  State<_PrivateChatScreen> createState() => _PrivateChatScreenState();
}

class _PrivateChatScreenState extends State<_PrivateChatScreen> {
  final _messageController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _messages = _loadMessages();
  PlatformFile? _attachment;
  int? _attachmentLength;
  bool _sending = false;

  Future<List<Map<String, dynamic>>> _loadMessages() async {
    final messages = await widget.api.getPrivateMessages(
      session: widget.session,
      otherUserId: widget.otherUserId,
    );
    await widget.api.markPrivateMessagesRead(
      session: widget.session,
      otherUserId: widget.otherUserId,
    );
    return messages;
  }

  void _reload() => setState(() => _messages = _loadMessages());

  Future<void> _pickAttachment() async {
    try {
      final file = await FilePicker.pickFile();
      if (file == null || !mounted) return;
      final length = await file.length();
      if (!mounted) return;
      if (length == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not read the selected file.')),
        );
        return;
      }
      setState(() {
        _attachment = file;
        _attachmentLength = length;
      });
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message ?? 'Could not open the file picker.'),
          ),
        );
      }
    }
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    final attachment = _attachment;
    if ((text.isEmpty && attachment == null) || _sending) return;
    setState(() => _sending = true);
    try {
      final sent = await widget.api.sendPrivateMessage(
        session: widget.session,
        receiverId: widget.otherUserId,
        message: text,
        fileStream: attachment?.readAsByteStream(),
        fileLength: _attachmentLength,
        fileName: attachment?.name,
      );
      if (!mounted) return;
      if (!sent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The server did not send the message.')),
        );
        return;
      }
      _messageController.clear();
      setState(() {
        _attachment = null;
        _attachmentLength = null;
      });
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
      appBar: AppBar(title: Text(widget.otherUserName)),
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
                  return _ChatError(
                    message: snapshot.error.toString(),
                    onRetry: _reload,
                  );
                }
                final messages = snapshot.data ?? const [];
                if (messages.isEmpty) {
                  return const Center(child: Text('Start the conversation.'));
                }
                return RefreshIndicator(
                  onRefresh: () async {
                    final next = _loadMessages();
                    setState(() => _messages = next);
                    await next;
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final isMine =
                          (_value(message, 'SenderId') ?? '').toUpperCase() ==
                          widget.session.employeeId.toUpperCase();
                      return Align(
                        alignment: isMine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                          ),
                          margin: const EdgeInsets.only(bottom: 9),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isMine ? AppTheme.primary : Colors.white,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _value(message, 'MessageText') ?? '',
                                style: TextStyle(
                                  color: isMine ? Colors.white : AppTheme.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _value(message, 'SentAt') ?? '',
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_attachment != null)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.attach_file),
                    title: Text(
                      _attachment!.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: 'Remove attachment',
                      onPressed: () => setState(() {
                        _attachment = null;
                        _attachmentLength = null;
                      }),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Attach file',
                        onPressed: _sending ? null : _pickAttachment,
                        icon: const Icon(Icons.attach_file),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _messageController,
                          minLines: 1,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            hintText: 'Message',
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatError extends StatelessWidget {
  const _ChatError({required this.message, required this.onRetry});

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

class _GroupChatListScreen extends StatefulWidget {
  const _GroupChatListScreen({required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<_GroupChatListScreen> createState() => _GroupChatListScreenState();
}

class _GroupChatListScreenState extends State<_GroupChatListScreen> {
  late Future<List<Map<String, dynamic>>> _groups = _loadGroups();

  Future<List<Map<String, dynamic>>> _loadGroups() =>
      widget.api.getChatGroups(widget.session);

  void _reload() => setState(() => _groups = _loadGroups());

  Future<void> _createGroup() async {
    final created = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) =>
            _CreateChatGroupScreen(session: widget.session, api: widget.api),
      ),
    );
    if (created != null && mounted) _reload();
  }

  Future<void> _openGroup(Map<String, dynamic> group) async {
    final groupId = int.tryParse(_value(group, 'GroupId') ?? '');
    if (groupId == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _GroupConversationScreen(
          session: widget.session,
          api: widget.api,
          groupId: groupId,
          groupName: _value(group, 'GroupName') ?? 'Group',
        ),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _groups,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return _ChatError(message: snapshot.error.toString(), onRetry: _reload);
      }
      final groups = snapshot.data ?? const [];
      return Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                final next = _loadGroups();
                setState(() => _groups = next);
                await next;
              },
              child: groups.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 130),
                        Center(
                          child: Text(
                            'You are not in any groups yet.',
                            style: TextStyle(color: AppTheme.muted),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                      itemCount: groups.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final group = groups[index];
                        final unseen =
                            int.tryParse(_value(group, 'UnseenCount') ?? '') ??
                            0;
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppTheme.primary.withValues(
                              alpha: 0.1,
                            ),
                            child: const Icon(
                              Icons.groups_rounded,
                              color: AppTheme.primary,
                            ),
                          ),
                          title: Text(
                            _value(group, 'GroupName') ?? 'Group',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            _value(group, 'LastMessage') ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: unseen > 0
                              ? CircleAvatar(
                                  radius: 10,
                                  backgroundColor: AppTheme.primary,
                                  child: Text(
                                    '$unseen',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                    ),
                                  ),
                                )
                              : Text(
                                  _value(group, 'LastMessageTime') ?? '',
                                  style: const TextStyle(
                                    color: AppTheme.muted,
                                    fontSize: 10,
                                  ),
                                ),
                          onTap: () => _openGroup(group),
                        );
                      },
                    ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _createGroup,
                  icon: const Icon(Icons.group_add_outlined),
                  label: const Text('Create group'),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _CreateChatGroupScreen extends StatefulWidget {
  const _CreateChatGroupScreen({required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<_CreateChatGroupScreen> createState() => _CreateChatGroupScreenState();
}

class _CreateChatGroupScreenState extends State<_CreateChatGroupScreen> {
  final _nameController = TextEditingController();
  final _searchController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _contacts = widget.api
      .getChatTeachers(widget.session);
  final Set<String> _selected = {};
  String _query = '';
  bool _creating = false;

  Future<void> _create() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _selected.isEmpty || _creating) return;
    setState(() => _creating = true);
    try {
      final members = {..._selected, widget.session.employeeId.toUpperCase()};
      final groupId = await widget.api.createChatGroup(
        session: widget.session,
        name: name,
        employeeIds: members.toList(growable: false),
      );
      if (mounted) Navigator.of(context).pop(groupId);
    } on SesmaliteApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create group')),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _contacts,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ChatError(
            message: snapshot.error.toString(),
            onRetry: () => setState(
              () => _contacts = widget.api.getChatTeachers(widget.session),
            ),
          );
        }
        final contacts = (snapshot.data ?? const [])
            .where((contact) {
              final id = _value(contact, 'uid') ?? '';
              final name = _value(contact, 'fullname')?.toLowerCase() ?? '';
              return id.toUpperCase() !=
                      widget.session.employeeId.toUpperCase() &&
                  (name.contains(_query) || id.toLowerCase().contains(_query));
            })
            .toList(growable: false);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: TextField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Group name'),
                textCapitalization: TextCapitalization.words,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  hintText: 'Search staff',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: contacts.length,
                itemBuilder: (context, index) {
                  final contact = contacts[index];
                  final id = _value(contact, 'uid') ?? '';
                  final name = _value(contact, 'fullname') ?? id;
                  return CheckboxListTile(
                    value: _selected.contains(id),
                    title: Text(name),
                    subtitle: Text(id),
                    onChanged: (selected) => setState(() {
                      if (selected == true) {
                        _selected.add(id);
                      } else {
                        _selected.remove(id);
                      }
                    }),
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _creating || _selected.isEmpty ? null : _create,
                    child: _creating
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text('Create group (${_selected.length})'),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _GroupConversationScreen extends StatefulWidget {
  const _GroupConversationScreen({
    required this.session,
    required this.api,
    required this.groupId,
    required this.groupName,
  });

  final AppSession session;
  final SesmaliteApi api;
  final int groupId;
  final String groupName;

  @override
  State<_GroupConversationScreen> createState() =>
      _GroupConversationScreenState();
}

class _GroupConversationScreenState extends State<_GroupConversationScreen> {
  final _messageController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _messages = _loadMessages();
  PlatformFile? _attachment;
  int? _attachmentLength;
  bool _sending = false;

  Future<List<Map<String, dynamic>>> _loadMessages() async {
    final messages = await widget.api.getGroupMessages(
      session: widget.session,
      groupId: widget.groupId,
    );
    await widget.api.markGroupMessagesRead(
      session: widget.session,
      groupId: widget.groupId,
    );
    return messages;
  }

  void _reload() => setState(() => _messages = _loadMessages());

  Future<void> _pickAttachment() async {
    try {
      final file = await FilePicker.pickFile();
      if (file == null || !mounted) return;
      final length = await file.length();
      if (!mounted) return;
      if (length == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not read the selected file.')),
        );
        return;
      }
      setState(() {
        _attachment = file;
        _attachmentLength = length;
      });
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message ?? 'Could not open the file picker.'),
          ),
        );
      }
    }
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    final attachment = _attachment;
    if ((text.isEmpty && attachment == null) || _sending) return;
    setState(() => _sending = true);
    try {
      final sent = await widget.api.sendGroupMessage(
        session: widget.session,
        groupId: widget.groupId,
        message: text,
        fileStream: attachment?.readAsByteStream(),
        fileLength: _attachmentLength,
        fileName: attachment?.name,
      );
      if (!mounted) return;
      if (!sent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The server did not send the message.')),
        );
        return;
      }
      _messageController.clear();
      setState(() {
        _attachment = null;
        _attachmentLength = null;
      });
      _reload();
    } on SesmaliteApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.groupName)),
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
                return _ChatError(
                  message: snapshot.error.toString(),
                  onRetry: _reload,
                );
              }
              final messages = snapshot.data ?? const [];
              if (messages.isEmpty) {
                return const Center(
                  child: Text('Start the group conversation.'),
                );
              }
              return RefreshIndicator(
                onRefresh: () async {
                  final next = _loadMessages();
                  setState(() => _messages = next);
                  await next;
                },
                child: ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(14),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[messages.length - 1 - index];
                    final isMine =
                        (_value(message, 'SenderId') ?? '').toUpperCase() ==
                        widget.session.employeeId.toUpperCase();
                    return Align(
                      alignment: isMine
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                        ),
                        margin: const EdgeInsets.only(bottom: 9),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isMine ? AppTheme.primary : Colors.white,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isMine)
                              Text(
                                _value(message, 'SenderName') ?? 'Member',
                                style: const TextStyle(
                                  color: AppTheme.primary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            Text(
                              _value(message, 'MessageText') ?? '',
                              style: TextStyle(
                                color: isMine ? Colors.white : AppTheme.ink,
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Text(
                                _value(message, 'SentAt') ?? '',
                                style: TextStyle(
                                  color: isMine
                                      ? Colors.white70
                                      : AppTheme.muted,
                                  fontSize: 10,
                                ),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_attachment != null)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.attach_file),
                  title: Text(
                    _attachment!.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove attachment',
                    onPressed: () => setState(() {
                      _attachment = null;
                      _attachmentLength = null;
                    }),
                    icon: const Icon(Icons.close),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Attach file',
                      onPressed: _sending ? null : _pickAttachment,
                      icon: const Icon(Icons.attach_file),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        minLines: 1,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: 'Message the group',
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
            ],
          ),
        ),
      ],
    ),
  );
}
