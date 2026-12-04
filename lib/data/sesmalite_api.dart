import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';

import 'chat_message_cipher.dart';
import 'session_store.dart';

class SesmaliteApiException implements Exception {
  const SesmaliteApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SesmaliteApi {
  SesmaliteApi({http.Client? client, ChatMessageCipher? chatCipher})
    : _client = client ?? http.Client(),
      _chatCipher = chatCipher ?? const PlatformChatMessageCipher();

  static const _bootstrapUrl =
      'https://www.loresoftwaresolutions.com/iptimeselector.php/';
  static const _moduleEndpoints = <String, _ModuleEndpoint>{
    'notifications': _ModuleEndpoint(
      'TeachersNotification/GetNotificationList',
      'userId',
    ),
    'homework': _ModuleEndpoint('TrackHomework/GetHomeworkList', 'empId'),
    'assignments': _ModuleEndpoint(
      'AssignmentAndProject/GetAllAssignments',
      'empID',
    ),
    'profile': _ModuleEndpoint(
      'TeacherProfileDetails/GetTeacherProfileDetails',
      'context',
    ),
    'lms': _ModuleEndpoint(
      'LeaveApplication/LeaveCount',
      'empID',
      method: 'POST',
    ),
    'appointments': _ModuleEndpoint(
      'Appointments/GetAppointmentHistory',
      'createdby',
    ),
    'parent_communication': _ModuleEndpoint(
      'GetDetails/QueryMessages',
      'teacherID',
    ),
  };
  final http.Client _client;
  final ChatMessageCipher _chatCipher;
  final Random _random = Random.secure();

  Future<String> discoverServerHost() async {
    try {
      final response = await _client
          .get(Uri.parse(_bootstrapUrl))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Server discovery failed (${response.statusCode}).',
        );
      }

      final raw = utf8.decode(response.bodyBytes).trim();
      final value =
          raw.length >= 2 &&
              ((raw.startsWith('"') && raw.endsWith('"')) ||
                  (raw.startsWith("'") && raw.endsWith("'")))
          ? raw.substring(1, raw.length - 1)
          : raw;
      final host = value.split('|').first.trim();
      final normalizedHost = host
          .replaceFirst(RegExp(r'^https?://', caseSensitive: false), '')
          .replaceAll(RegExp(r'/$'), '');
      if (normalizedHost.isEmpty || normalizedHost.contains('/')) {
        throw const SesmaliteApiException(
          'The server discovery service returned an invalid address.',
        );
      }
      return normalizedHost;
    } on TimeoutException {
      throw const SesmaliteApiException('Server discovery timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not reach server discovery: $error');
    }
  }

  Future<AppSession> signIn({
    required String serverHost,
    required String employeeId,
    required String password,
  }) async {
    final host = serverHost.trim().replaceFirst(RegExp(r'/$'), '');
    if (host.isEmpty || host.contains('/') || host.contains('://')) {
      throw const SesmaliteApiException('Enter a valid server address.');
    }

    final endpoint = Uri.https(host, '/sesmaauthserver/oauth2/token');
    final installId =
        '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
    try {
      final response = await _client
          .post(
            endpoint,
            headers: const {
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: {
              'UserName': employeeId.trim().toUpperCase(),
              'Password': password,
              'grant_type': 'password',
              'device_id': installId,
            },
          )
          .timeout(const Duration(seconds: 40));

      final payload = _decodeObject(response.bodyBytes);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          _errorMessage(payload, response.statusCode),
        );
      }

      final token = payload['access_token']?.toString();
      final role = payload['roleType']?.toString();
      if (token == null || token.isEmpty || role == null || role.isEmpty) {
        throw const SesmaliteApiException(
          'The sign-in response is missing account information.',
        );
      }

      return AppSession(
        employeeId: employeeId.trim().toUpperCase(),
        role: role,
        token: token,
        serverHost: host,
      );
    } on TimeoutException {
      throw const SesmaliteApiException('Sign-in timed out. Please try again.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not connect to the server: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned an invalid sign-in response.',
      );
    }
  }

  Future<List<String>> getTeacherMenu(AppSession session) async {
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/TeacherRole/GetTeacherMenu',
      {'empID': session.employeeId},
    );
    try {
      final response = await _client
          .get(endpoint, headers: {'Authorization': 'Bearer ${session.token}'})
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not load your menu (${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) {
        throw const SesmaliteApiException(
          'The server returned an invalid menu response.',
        );
      }
      return decoded.map((entry) => entry.toString()).toList(growable: false);
    } on TimeoutException {
      throw const SesmaliteApiException('Loading the menu timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not load your menu: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned an invalid menu response.',
      );
    }
  }

  Future<String> submitCheckInOut({
    required AppSession session,
    required String studentId,
    required String type,
    required String time,
  }) async {
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/AddDetails/CheckInOut',
    );
    try {
      final response = await _client
          .post(
            endpoint,
            headers: {'Authorization': 'Bearer ${session.token}'},
            body: {
              'sID': studentId,
              'type': type,
              'time': time,
              'sender': session.employeeId,
            },
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Check-in submission failed (HTTP ${response.statusCode}).',
        );
      }

      final payload = _decodeObject(response.bodyBytes);
      final message = payload['message']?.toString();
      if (message == null || message.isEmpty) {
        throw const SesmaliteApiException(
          'The server returned no check-in result.',
        );
      }
      return message;
    } on TimeoutException {
      throw const SesmaliteApiException('Check-in submission timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not submit check-in: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned an invalid check-in response.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> getSpecialMeStudents(
    AppSession session,
  ) async {
    final decoded = await _getAuthorizedJson(
      session,
      'GetDetails/GetSpecialMeStudents',
      'student list',
    );
    if (decoded is! List) {
      throw const SesmaliteApiException(
        'The server returned an invalid student list.',
      );
    }
    return decoded
        .whereType<Map>()
        .map((student) => Map<String, dynamic>.from(student))
        .where(
          (student) =>
              student['id']?.toString().isNotEmpty == true &&
              student['name']?.toString().isNotEmpty == true,
        )
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> getServerDateTime(AppSession session) async {
    final decoded = await _getAuthorizedJson(
      session,
      'GetDetails/GetDateTime',
      'server time',
    );
    if (decoded is! Map) {
      throw const SesmaliteApiException(
        'The server returned an invalid date and time.',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<List<Map<String, dynamic>>> getLeaveBalances({
    required AppSession session,
    required int employeeId,
  }) async {
    final decoded = await _getAuthorizedJson(
      session,
      'LeaveMaster/GetLeaveSummaryById',
      'leave balances',
      query: {'empid': employeeId.toString()},
    );
    return _decodeObjectList(decoded, 'leave balances');
  }

  Future<List<Map<String, dynamic>>> getLeaveTransactions({
    required AppSession session,
    required int employeeId,
  }) async {
    final decoded = await _getAuthorizedJson(
      session,
      'LeaveMaster/GetLeaveTransactionById',
      'leave history',
      query: {'empid': employeeId.toString()},
    );
    return _decodeObjectList(decoded, 'leave history');
  }

  Future<bool> applyForLeave({
    required AppSession session,
    required Map<String, Object?> request,
  }) async {
    final response = await _postAuthorizedJson(
      session,
      'LeaveMaster/LeaveTransactionRegistration',
      request,
      'leave application',
    );
    return _decodeBooleanResponse(response, 'leave application');
  }

  Future<bool> cancelLeave({
    required AppSession session,
    required Map<String, Object?> request,
  }) async {
    final response = await _postAuthorizedJson(
      session,
      'LeaveMaster/UpdateLeaveTransaction',
      request,
      'leave cancellation',
    );
    return _decodeBooleanResponse(response, 'leave cancellation');
  }

  Future<List<Map<String, dynamic>>> getRecentChats(AppSession session) async {
    final decoded = await _getAuthorizedJson(
      session,
      'Chat/GetLastMessagesOfPrivate',
      'recent chats',
      query: {'loginuserId': session.employeeId.toUpperCase()},
    );
    final chats = _decodeObjectList(decoded, 'recent chats');
    for (final chat in chats) {
      final encrypted = _mapValue(chat, 'LastMessage');
      if (encrypted != null && encrypted.isNotEmpty) {
        _setMapValue(
          chat,
          'LastMessage',
          await _decryptChatText(encrypted, 'recent chat preview'),
        );
      }
    }
    return chats;
  }

  Future<List<Map<String, dynamic>>> getHomeworkAssignments(
    AppSession session,
  ) async {
    final decoded = await _getAuthorizedJson(
      session,
      'TrackHomework/GetHomeworkList',
      'homework assignments',
      query: {'empId': session.employeeId},
    );
    return _decodeObjectList(decoded, 'homework assignments');
  }

  Future<List<Map<String, dynamic>>> getHomeworkStudentTracking({
    required AppSession session,
    required int homeworkId,
  }) async {
    if (homeworkId < 1) {
      throw const SesmaliteApiException('Select a valid homework assignment.');
    }
    final decoded = await _getAuthorizedJson(
      session,
      'TrackHomework/TrackHomeworKById',
      'homework student tracking',
      query: {'homeworkId': homeworkId.toString()},
    );
    return _decodeObjectList(decoded, 'homework student tracking');
  }

  Future<bool> isEmployeeAttendanceLocationRequired(AppSession session) async {
    final decoded = await _getAuthorizedJson(
      session,
      'Login/geolocation',
      'attendance location settings',
    );
    return _decodeBool(decoded, 'attendance location settings');
  }

  Future<List<Map<String, dynamic>>> getAttendanceGeofences(
    AppSession session,
  ) async {
    final decoded = await _getAuthorizedJson(
      session,
      'TeacherQRAttendance/GetAllQRLocations',
      'attendance locations',
    );
    return _decodeObjectList(decoded, 'attendance locations');
  }

  Future<List<Map<String, dynamic>>> getEmployeeAttendanceForDate({
    required AppSession session,
    required DateTime date,
  }) async {
    final decoded = await _getAuthorizedJson(
      session,
      'TeacherQRAttendance/GetAttendanceByDate',
      'today attendance',
      query: {
        'empId': session.employeeId,
        'AttendanceDate': '${_formatDate(date)} 00:00:00',
      },
    );
    return _decodeObjectList(decoded, 'today attendance');
  }

  Future<bool> validateEmployeeAttendanceLocation({
    required AppSession session,
    required Map<String, Object?> request,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'TeacherQRAttendance/ValidateLocation',
      request,
      'attendance location',
    );
    return _decodeBool(decoded, 'attendance location');
  }

  Future<bool> validateEmployeeAttendanceCheckType({
    required AppSession session,
    required Map<String, Object?> request,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'TeacherQRAttendance/ValidateCheckOut',
      request,
      'attendance check',
    );
    return _decodeBool(decoded, 'attendance check');
  }

  Future<Map<String, dynamic>> validateEmployeeBreak({
    required AppSession session,
    required Map<String, Object?> request,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'TeacherQRAttendance/ValidateAttendance',
      request,
      'break validation',
    );
    if (decoded is! Map) {
      throw const SesmaliteApiException(
        'The server returned an invalid break validation response.',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> submitEmployeeAttendance({
    required AppSession session,
    required Map<String, Object?> request,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'TeacherQRAttendance/SubmitAttendenceDetails',
      request,
      'attendance',
    );
    if (decoded is! Map) {
      throw const SesmaliteApiException(
        'The server returned an invalid attendance submission response.',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<List<Map<String, dynamic>>> getMonthlyAttendanceSummary({
    required AppSession session,
    required int month,
    required int year,
  }) async {
    if (month < 1 || month > 12 || year < 1) {
      throw const SesmaliteApiException('Select a valid attendance month.');
    }

    final employeeId = session.employeeId
        .toUpperCase()
        .replaceFirst(RegExp(r'^E'), '')
        .replaceFirst(RegExp(r'^0+'), '');
    final numericEmployeeId = int.tryParse(employeeId);
    if (numericEmployeeId == null || numericEmployeeId < 1) {
      throw const SesmaliteApiException(
        'The signed-in employee ID is not valid for attendance records.',
      );
    }

    final decoded = await _getAuthorizedJson(
      session,
      'TeacherQRAttendance/GetEmpAttendanceSummary',
      'monthly attendance',
      query: {
        'EmpId': numericEmployeeId.toString(),
        'month': month.toString(),
        'year': year.toString(),
      },
    );
    return _decodeObjectList(decoded, 'monthly attendance');
  }

  Future<List<Map<String, dynamic>>> getChatTeachers(AppSession session) async {
    final decoded = await _getAuthorizedJson(
      session,
      'Chat/GetAllTeachers',
      'chat contacts',
    );
    return _decodeObjectList(decoded, 'chat contacts');
  }

  Future<List<Map<String, dynamic>>> getChatGroups(AppSession session) async {
    final allGroups = _decodeObjectList(
      await _getAuthorizedJson(session, 'Chat/GetAllChatGroups', 'chat groups'),
      'chat groups',
    );
    final memberships = await _getAuthorizedJson(
      session,
      'Chat/GetGroupIdsForUser',
      'chat group membership',
      query: {'userId': session.employeeId.toUpperCase()},
    );
    if (memberships is! List) {
      throw const SesmaliteApiException(
        'The server returned invalid chat group membership data.',
      );
    }
    final groupIds = memberships.map((value) => int.tryParse('$value')).toSet();
    final userGroups = allGroups
        .where((group) {
          final id = int.tryParse(_mapValue(group, 'GroupId') ?? '');
          return id != null && groupIds.contains(id);
        })
        .toList(growable: false);

    return Future.wait(
      userGroups.map((group) async {
        final groupId = int.parse(_mapValue(group, 'GroupId')!);
        final lastMessages = _decodeObjectList(
          await _getAuthorizedJson(
            session,
            'Chat/GetLastMessagesOfGroup',
            'group conversation preview',
            query: {'groupId': groupId.toString()},
          ),
          'group conversation preview',
        );
        final result = Map<String, dynamic>.from(group);
        if (lastMessages.isEmpty) {
          _setMapValue(result, 'LastMessage', '');
          _setMapValue(result, 'LastMessageTime', '');
        } else {
          final lastMessage = lastMessages.first;
          for (final field in ['GroupName', 'LastMessage', 'LastMessageTime']) {
            final value = _mapValue(lastMessage, field);
            if (value != null) _setMapValue(result, field, value);
          }
          final encrypted = _mapValue(result, 'LastMessage');
          if (encrypted != null && encrypted.isNotEmpty) {
            _setMapValue(
              result,
              'LastMessage',
              await _decryptChatText(encrypted, 'group conversation preview'),
            );
          }
        }
        return result;
      }),
    );
  }

  Future<List<Map<String, dynamic>>> getGroupMessages({
    required AppSession session,
    required int groupId,
  }) async {
    final decoded = await _getAuthorizedJson(
      session,
      'Chat/GetGroupMessages',
      'group messages',
      query: {'groupId': groupId.toString()},
    );
    final messages = _decodeObjectList(decoded, 'group messages');
    for (final message in messages) {
      final encrypted = _mapValue(message, 'MessageText');
      if (encrypted != null && encrypted.isNotEmpty) {
        _setMapValue(
          message,
          'MessageText',
          await _decryptChatText(encrypted, 'group message'),
        );
      }
    }
    return messages;
  }

  Future<bool> sendGroupMessage({
    required AppSession session,
    required int groupId,
    required String message,
    Stream<List<int>>? fileStream,
    int? fileLength,
    String? fileName,
  }) async {
    final hasAttachment =
        fileStream != null || fileLength != null || fileName != null;
    if (hasAttachment &&
        (fileStream == null || fileLength == null || fileName == null)) {
      throw const SesmaliteApiException(
        'The attachment data is incomplete. Select the file again.',
      );
    }
    final encryptedMessage = await _encryptChatText(message);
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/Chat/SendGroupMessage',
    );
    final request = http.MultipartRequest('POST', endpoint)
      ..headers['Authorization'] = 'Bearer ${session.token}'
      ..fields['SenderId'] = session.employeeId.toUpperCase()
      ..fields['GroupId'] = groupId.toString()
      ..fields['MessageText'] = encryptedMessage;
    if (hasAttachment) {
      final attachmentStream = fileStream!;
      final attachmentLength = fileLength!;
      final attachmentName = fileName!;
      request
        ..fields['fileName'] = attachmentName
        ..files.add(
          http.MultipartFile(
            'fileData',
            attachmentStream,
            attachmentLength,
            filename: attachmentName,
          ),
        );
    }
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not send group message (HTTP ${response.statusCode}).',
        );
      }
      return _decodeObject(response.bodyBytes)['success'] == true;
    } on TimeoutException {
      throw const SesmaliteApiException('Sending the group message timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not send group message: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned an invalid group-message response.',
      );
    }
  }

  Future<void> markGroupMessagesRead({
    required AppSession session,
    required int groupId,
  }) async {
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/Chat/UpdateGroupMessageStatus',
      {
        'receiverId': session.employeeId.toUpperCase(),
        'groupId': groupId.toString(),
        'status': '1',
      },
    );
    try {
      final response = await _client
          .put(endpoint, headers: {'Authorization': 'Bearer ${session.token}'})
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not update group message status (HTTP ${response.statusCode}).',
        );
      }
    } on TimeoutException {
      throw const SesmaliteApiException(
        'Updating group message status timed out.',
      );
    } on http.ClientException catch (error) {
      throw SesmaliteApiException(
        'Could not update group message status: $error',
      );
    }
  }

  Future<int> createChatGroup({
    required AppSession session,
    required String name,
    required List<String> employeeIds,
  }) async {
    final body = await _postAuthorizedJson(session, 'Chat/CreateGroup', {
      'groupName': name,
      'empIds': employeeIds,
    }, 'chat group');
    var value = int.tryParse(body);
    if (value == null && body.isNotEmpty) {
      try {
        final decoded = jsonDecode(body);
        value = decoded is int
            ? decoded
            : decoded is String
            ? int.tryParse(decoded)
            : null;
      } on FormatException {
        value = null;
      }
    }
    if (value == null || value < 1) {
      throw const SesmaliteApiException(
        'The server returned an invalid chat group ID.',
      );
    }
    return value;
  }

  Future<List<Map<String, dynamic>>> getPrivateMessages({
    required AppSession session,
    required String otherUserId,
  }) async {
    final decoded = await _getAuthorizedJson(
      session,
      'Chat/GetPrivateMessages',
      'private messages',
      query: {
        'senderId': session.employeeId.toUpperCase(),
        'receiverId': otherUserId,
      },
    );
    final messages = _decodeObjectList(decoded, 'private messages');
    for (final message in messages) {
      final encrypted = _mapValue(message, 'MessageText');
      if (encrypted != null && encrypted.isNotEmpty) {
        _setMapValue(
          message,
          'MessageText',
          await _decryptChatText(encrypted, 'private message'),
        );
      }
    }
    return messages;
  }

  Future<void> markPrivateMessagesRead({
    required AppSession session,
    required String otherUserId,
  }) async {
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/Chat/UpdatePrivateMessageStatus',
      {
        'senderId': otherUserId,
        'receiverId': session.employeeId.toUpperCase(),
        'status': '1',
      },
    );
    try {
      final response = await _client
          .put(endpoint, headers: {'Authorization': 'Bearer ${session.token}'})
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not update message status (HTTP ${response.statusCode}).',
        );
      }
    } on TimeoutException {
      throw const SesmaliteApiException('Updating message status timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not update message status: $error');
    }
  }

  Future<bool> sendPrivateMessage({
    required AppSession session,
    required String receiverId,
    required String message,
    Stream<List<int>>? fileStream,
    int? fileLength,
    String? fileName,
  }) async {
    final hasAttachment =
        fileStream != null || fileLength != null || fileName != null;
    if (hasAttachment &&
        (fileStream == null || fileLength == null || fileName == null)) {
      throw const SesmaliteApiException(
        'The attachment data is incomplete. Select the file again.',
      );
    }
    final encryptedMessage = await _encryptChatText(message);
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/Chat/SendPrivateMessage',
    );
    final request = http.MultipartRequest('POST', endpoint)
      ..headers['Authorization'] = 'Bearer ${session.token}'
      ..fields['SenderId'] = session.employeeId.toUpperCase()
      ..fields['ReceiverId'] = receiverId
      ..fields['MessageText'] = encryptedMessage;
    if (hasAttachment) {
      final attachmentStream = fileStream!;
      final attachmentLength = fileLength!;
      final attachmentName = fileName!;
      request
        ..fields['fileName'] = attachmentName
        ..files.add(
          http.MultipartFile(
            'fileData',
            attachmentStream,
            attachmentLength,
            filename: attachmentName,
          ),
        );
    }
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not send message (HTTP ${response.statusCode}).',
        );
      }

      return _decodeObject(response.bodyBytes)['success'] == true;
    } on TimeoutException {
      throw const SesmaliteApiException('Sending the message timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not send message: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned an invalid send-message response.',
      );
    }
  }

  Future<String> _encryptChatText(String text) async {
    try {
      return await _chatCipher.encrypt(text);
    } on PlatformException catch (error) {
      throw SesmaliteApiException(
        error.message ?? 'Could not encrypt the chat message.',
      );
    } on MissingPluginException {
      throw const SesmaliteApiException(
        'Chat encryption is unavailable on this platform.',
      );
    }
  }

  Future<String> _decryptChatText(String text, String label) async {
    try {
      return await _chatCipher.decrypt(text);
    } on PlatformException catch (error) {
      throw SesmaliteApiException(error.message ?? 'Could not decrypt $label.');
    } on MissingPluginException {
      throw SesmaliteApiException(
        'Chat decryption is unavailable for $label on this platform.',
      );
    }
  }

  String? _mapValue(Map<String, dynamic> map, String field) {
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

  void _setMapValue(Map<String, dynamic> map, String field, String value) {
    final existingKey = map.keys.firstWhere(
      (key) => key.toLowerCase() == field.toLowerCase(),
      orElse: () => field,
    );
    map[existingKey] = value;
  }

  Future<List<Map<String, dynamic>>> getParentConversation({
    required AppSession session,
    required int queryId,
  }) async {
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/GetDetails/ConversationMessages',
      {'queryID': queryId.toString()},
    );
    try {
      final response = await _client
          .get(endpoint, headers: {'Authorization': 'Bearer ${session.token}'})
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not load conversation (HTTP ${response.statusCode}).',
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) {
        throw const SesmaliteApiException(
          'The server returned an invalid conversation.',
        );
      }
      return decoded
          .whereType<Map>()
          .map((message) => Map<String, dynamic>.from(message))
          .toList(growable: false);
    } on TimeoutException {
      throw const SesmaliteApiException('Loading conversation timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not load conversation: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned invalid conversation data.',
      );
    }
  }

  Future<String> sendParentMessage({
    required AppSession session,
    required String recipientId,
    required String studentId,
    required String message,
    required int queryId,
  }) async {
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/AddDetails/Message',
    );
    try {
      final response = await _client
          .post(
            endpoint,
            headers: {'Authorization': 'Bearer ${session.token}'},
            body: {
              'mesgfrom': session.employeeId,
              'mesgto': recipientId,
              's_id': studentId,
              'mesg': message,
              'q_id': queryId.toString(),
            },
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Message could not be sent (HTTP ${response.statusCode}).',
        );
      }
      final result = _decodeObject(response.bodyBytes)['message']?.toString();
      if (result == null || result.isEmpty) {
        throw const SesmaliteApiException(
          'The server returned no message delivery result.',
        );
      }
      return result;
    } on TimeoutException {
      throw const SesmaliteApiException('Sending the message timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not send message: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned an invalid message response.',
      );
    }
  }

  Future<Object?> getActivityTrackerData({
    required AppSession session,
    required DateTime date,
    required String board,
    required String branch,
  }) async {
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/Admin/GetDailyTransaction',
      {
        'date': _formatDate(date),
        'empID': session.employeeId.toUpperCase(),
        'board': board,
        'branch': branch,
      },
    );
    try {
      final response = await _client
          .get(endpoint, headers: {'Authorization': 'Bearer ${session.token}'})
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not load activity tracker (HTTP ${response.statusCode}).',
        );
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on TimeoutException {
      throw const SesmaliteApiException('Loading activity tracker timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not load activity tracker: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned invalid activity tracker data.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> getBroadcastHistory(
    AppSession session,
  ) async {
    final decoded = await _getAuthorizedJson(
      session,
      'Communication/GetBroadCastMessageHistory',
      'broadcast history',
      query: {'context': session.employeeId},
    );
    return _decodeObjectList(decoded, 'broadcast history');
  }

  Future<List<Map<String, dynamic>>> getBroadcastEmployeeHistory({
    required AppSession session,
    required String messageId,
  }) async {
    final decoded = await _getAuthorizedJson(
      session,
      'Communication/GetBroadCastEmployeeHistory',
      'broadcast recipient history',
      query: {'msgID': messageId},
    );
    return _decodeObjectList(decoded, 'broadcast recipient history');
  }

  Future<List<String>> getBroadcastTeachers({
    required AppSession session,
    required List<String> branches,
    required List<String> boards,
  }) async {
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/Admin/GetTeacherDetails',
    );
    try {
      final response = await _client
          .post(
            endpoint,
            headers: {
              'Authorization': 'Bearer ${session.token}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'branch': branches, 'board': boards}),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not load teachers (HTTP ${response.statusCode}).',
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) {
        throw const SesmaliteApiException(
          'The server returned an invalid teacher list.',
        );
      }
      return decoded
          .map((teacher) => teacher.toString())
          .where((teacher) => teacher.trim().isNotEmpty)
          .toList(growable: false);
    } on TimeoutException {
      throw const SesmaliteApiException('Loading teachers timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not load teachers: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned an invalid teacher list.',
      );
    }
  }

  Future<String> sendBroadcast({
    required AppSession session,
    required String title,
    required String message,
    required List<String> branches,
    required List<String> boards,
    required String role,
    required List<String> employeeIds,
    Map<String, String> attachmentData = const {},
  }) async {
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/Communication/SendBroadCastMessage',
    );
    final body = <String, Object?>{
      'role': role,
      'msgTitle': title,
      'communicationID': session.employeeId,
      'msg': message,
      'branch': branches,
      'board': boards,
      'empdetails': employeeIds,
      'base64Url': attachmentData,
    };
    try {
      final response = await _client
          .post(
            endpoint,
            headers: {
              'Authorization': 'Bearer ${session.token}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not send broadcast (HTTP ${response.statusCode}).',
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final result = decoded is Map
          ? decoded['message']?.toString()
          : decoded is String
          ? decoded
          : null;
      if (result == null || result.trim().isEmpty) {
        throw const SesmaliteApiException(
          'The server returned no broadcast result.',
        );
      }
      return result;
    } on TimeoutException {
      throw const SesmaliteApiException('Sending broadcast timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not send broadcast: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned an invalid broadcast response.',
      );
    }
  }

  Future<Map<String, dynamic>> getTeacherRoles(AppSession session) async {
    final decoded = await _getAuthorizedJson(
      session,
      'TeacherRole/GetTeacherRole',
      'teacher roles',
      query: {'context': session.employeeId},
    );
    if (decoded is! Map) {
      throw const SesmaliteApiException(
        'The server returned invalid teacher role data.',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<List<Map<String, dynamic>>> getMarkExamDescriptions(
    AppSession session,
  ) async {
    final decoded = await _getAuthorizedJson(
      session,
      'marksentry/GetExamDescriptions',
      'exam descriptions',
      query: {'context': session.employeeId},
    );
    return _decodeObjectList(decoded, 'exam descriptions');
  }

  Future<List<String>> getMarkSubjectsForExam({
    required AppSession session,
    required String board,
    required String studentClass,
    required String examDescription,
  }) async {
    final decoded = await _getAuthorizedJson(
      session,
      'marksentry/GetSubjectsForSelectedExamDescription',
      'marks subjects',
      query: {'context': '$board/$studentClass/$examDescription'},
    );
    if (decoded is! List) {
      throw const SesmaliteApiException(
        'The server returned an invalid marks subject list.',
      );
    }
    return decoded
        .map((subject) => subject.toString())
        .where((subject) => subject.trim().isNotEmpty)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> getMarksEntryStudents({
    required AppSession session,
    required Map<String, Object?> filters,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'marksentry/GetMarksEntryStudentList',
      filters,
      'marks student list',
    );
    if (decoded is! Map) {
      throw const SesmaliteApiException(
        'The server returned invalid marks student data.',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> saveMarksEntry({
    required AppSession session,
    required Map<String, Object?> marks,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'marksentry/SaveMarksEntry',
      marks,
      'marks',
    );
    if (decoded is! Map) {
      throw const SesmaliteApiException(
        'The server returned an invalid marks save result.',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> getPtmStudentsAndTopics({
    required AppSession session,
    required String branch,
    required String board,
    required String studentClass,
    required String section,
    required String stage,
    required String month,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'ParentTeacherConference/GetCannedMessagesAndStudentsList',
      {
        'branch': branch,
        'board': board,
        'clas': studentClass,
        'section': section,
        'stage': stage,
        'month': month,
      },
      'PTM student list',
    );
    if (decoded is! Map) {
      throw const SesmaliteApiException(
        'The server returned invalid PTM data.',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<bool> submitPtm({
    required AppSession session,
    required Map<String, Object?> meeting,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'ParentTeacherConference/SubmitMeetingDetails',
      meeting,
      'PTM meeting',
    );
    if (decoded is bool) return decoded;
    if (decoded is String) {
      final normalized = decoded.toLowerCase();
      if (normalized == 'true') return true;
      if (normalized == 'false') return false;
    }
    throw const SesmaliteApiException(
      'The server returned an invalid PTM submission result.',
    );
  }

  Future<List<Map<String, dynamic>>> getPtmHistoryStudents({
    required AppSession session,
    required String branch,
    required String board,
    required String studentClass,
    required String section,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'ParentTeacherConferenceHistory/GetStudentsList',
      {
        'sid': '',
        'branch': branch,
        'board': board,
        'section': section,
        'clas': studentClass,
        'month': '',
      },
      'PTM history students',
    );
    if (decoded is! Map) {
      throw const SesmaliteApiException(
        'The server returned invalid PTM history student data.',
      );
    }
    return _decodeObjectList(decoded['m_Item1'], 'PTM history students');
  }

  Future<List<Map<String, dynamic>>> getPtmHistoryMonths({
    required AppSession session,
    required String studentId,
    required String branch,
    required String board,
    required String studentClass,
    required String section,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'ParentTeacherConferenceHistory/GetPTMMonth',
      {
        'sid': studentId,
        'branch': branch,
        'board': board,
        'section': section,
        'clas': studentClass,
        'month': '',
      },
      'PTM history months',
    );
    return _decodeObjectList(decoded, 'PTM history months');
  }

  Future<Map<String, dynamic>> getPtmHistoryDetails({
    required AppSession session,
    required String studentId,
    required String branch,
    required String board,
    required String studentClass,
    required String section,
    required String month,
  }) async {
    final decoded = await _postAuthorizedJsonData(
      session,
      'ParentTeacherConferenceHistory/PTMDetails',
      {
        'sid': studentId,
        'branch': branch,
        'board': board,
        'section': section,
        'clas': studentClass,
        'month': month,
      },
      'PTM history details',
    );
    if (decoded is! Map) {
      throw const SesmaliteApiException(
        'The server returned invalid PTM history details.',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<List<String>> getIndentMenu(AppSession session) async {
    final decoded = await _getAuthorizedJson(
      session,
      'TeacherRole/GetIndentMenu',
      'indent menu',
      query: {'empid': session.employeeId},
    );
    if (decoded is! List) {
      throw const SesmaliteApiException(
        'The server returned invalid indent menu data.',
      );
    }
    return decoded.map((item) => item.toString()).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> getIndentRequests(
    AppSession session,
  ) async {
    final decoded = await _getAuthorizedJson(
      session,
      'FormDetails/GetAllRequestForUser',
      'indent requests',
      query: {'userid': session.employeeId},
    );
    return _decodeObjectList(decoded, 'indent requests');
  }

  Future<Map<String, String>> getIndentCategories(AppSession session) async {
    final decoded = await _getAuthorizedJson(
      session,
      'CategoryMaster/GetAllCategoryIdName',
      'indent categories',
    );
    return _decodeStringMap(decoded, 'indent categories');
  }

  Future<Map<String, String>> getIndentDepartments({
    required AppSession session,
    required int categoryId,
    required int branchId,
  }) async {
    final decoded = await _getAuthorizedJson(
      session,
      'CategoryMaster/GetAllDepartmentByCategoryIdName',
      'indent departments',
      query: {
        'categoryId': categoryId.toString(),
        'branchId': branchId.toString(),
      },
    );
    return _decodeStringMap(decoded, 'indent departments');
  }

  Future<List<Map<String, dynamic>>> getIndentItems({
    required AppSession session,
    required int categoryId,
    required int departmentId,
  }) async {
    final decoded = await _getAuthorizedJson(
      session,
      'InventoryCategoryItem/GetAllInventoryItemByCategory',
      'indent items',
      query: {
        'categoryid': categoryId.toString(),
        'departmentid': departmentId.toString(),
      },
    );
    return _decodeObjectList(decoded, 'indent items');
  }

  Future<Object?> submitIndentRequest({
    required AppSession session,
    required Map<String, Object?> request,
  }) async {
    return _postAuthorizedJsonData(
      session,
      'FormDetails/RequestRegistration',
      request,
      'indent request',
    );
  }

  Future<Object?> getModuleData(String moduleId, AppSession session) async {
    final route = _moduleEndpoints[moduleId];
    if (route == null) {
      throw const SesmaliteApiException(
        'This module is not connected to a migrated API workflow yet.',
      );
    }
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/${route.path}',
      {route.employeeQuery: session.employeeId},
    );
    final headers = {'Authorization': 'Bearer ${session.token}'};
    try {
      final response = route.method == 'POST'
          ? await _client
                .post(endpoint, headers: headers)
                .timeout(const Duration(seconds: 30))
          : await _client
                .get(endpoint, headers: headers)
                .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not load ${moduleId.replaceAll('_', ' ')} '
          '(HTTP ${response.statusCode}).',
        );
      }

      final body = utf8.decode(response.bodyBytes).trim();
      if (body.isEmpty) return null;
      final decoded = jsonDecode(body);
      if (moduleId == 'notifications' &&
          decoded is List &&
          decoded.isNotEmpty &&
          decoded.first is Map &&
          (decoded.first as Map)['Date_Of_Sent'] == '2000-01-01T00:00:00') {
        return const <Object?>[];
      }
      return decoded;
    } on TimeoutException {
      throw SesmaliteApiException(
        'Loading ${moduleId.replaceAll('_', ' ')} timed out.',
      );
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not load module data: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The server returned data in an unsupported format.',
      );
    }
  }

  Future<String> signInToPayroll({
    required AppSession session,
    required String mobileNumber,
    required String password,
  }) async {
    final employeeId = int.tryParse(
      session.employeeId.replaceAll(RegExp(r'\D'), ''),
    );
    if (employeeId == null) {
      throw const SesmaliteApiException(
        'Your employee ID cannot be used to load payroll records.',
      );
    }

    final endpoint = Uri.https(
      '${session.serverHost}:85',
      '/payrollhrmsseiapi/api/SignIn/LoginVerification',
      {'UserName': mobileNumber, 'password': password},
    );
    try {
      final response = await _client
          .get(endpoint)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Payroll sign-in failed (HTTP ${response.statusCode}).',
        );
      }

      final payload = _decodeObject(response.bodyBytes);
      final token = payload['item2']?.toString();
      if (token == null || token.trim().isEmpty) {
        final message = payload['item1']?.toString();
        throw SesmaliteApiException(
          message == null || message.trim().isEmpty
              ? 'Payroll sign-in failed. Check your mobile number and password.'
              : message,
        );
      }
      return token;
    } on TimeoutException {
      throw const SesmaliteApiException('Payroll sign-in timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not connect to payroll: $error');
    } on FormatException {
      throw const SesmaliteApiException(
        'The payroll server returned an invalid sign-in response.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> getPayrollAccountingYears({
    required AppSession session,
    required String payrollToken,
  }) async {
    final employeeId = _payrollEmployeeId(session);
    final decoded = await _getPayrollJson(
      session: session,
      payrollToken: payrollToken,
      path: 'GenerateSalary/GetSalarySlipAccountingYear',
      query: {'empid': employeeId.toString()},
      label: 'payroll years',
    );
    return _decodeObjectList(decoded, 'payroll years');
  }

  Future<List<Map<String, dynamic>>> getPayrollSalarySlips({
    required AppSession session,
    required String payrollToken,
  }) async {
    final employeeId = _payrollEmployeeId(session);
    final decoded = await _getPayrollJson(
      session: session,
      payrollToken: payrollToken,
      path: 'Generatesalary/GetAllGenerateSalaryByIdForAndroid',
      query: {'empId': employeeId.toString()},
      label: 'salary slips',
    );
    return _decodeObjectList(decoded, 'salary slips');
  }

  int _payrollEmployeeId(AppSession session) {
    final employeeId = int.tryParse(
      session.employeeId.replaceAll(RegExp(r'\D'), ''),
    );
    if (employeeId == null) {
      throw const SesmaliteApiException(
        'Your employee ID cannot be used to load payroll records.',
      );
    }
    return employeeId;
  }

  Future<Object?> _getPayrollJson({
    required AppSession session,
    required String payrollToken,
    required String path,
    required Map<String, String> query,
    required String label,
  }) async {
    final endpoint = Uri.https(
      '${session.serverHost}:85',
      '/payrollhrmsseiapi/api/$path',
      query,
    );
    try {
      final response = await _client
          .get(endpoint, headers: {'Authorization': 'Bearer $payrollToken'})
          .timeout(const Duration(seconds: 40));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not load $label (HTTP ${response.statusCode}).',
        );
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on TimeoutException {
      throw SesmaliteApiException('Loading $label timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not load $label: $error');
    } on FormatException {
      throw SesmaliteApiException(
        'The payroll server returned invalid $label data.',
      );
    }
  }

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<Object?> _getAuthorizedJson(
    AppSession session,
    String path,
    String label, {
    Map<String, String>? query,
  }) async {
    final endpoint = Uri.https(
      session.serverHost,
      '/sesmawebapi/api/$path',
      query,
    );
    try {
      final response = await _client
          .get(endpoint, headers: {'Authorization': 'Bearer ${session.token}'})
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not load $label (HTTP ${response.statusCode}).',
        );
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on TimeoutException {
      throw SesmaliteApiException('Loading $label timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not load $label: $error');
    } on FormatException {
      throw SesmaliteApiException('The server returned invalid $label data.');
    }
  }

  Future<String> _postAuthorizedJson(
    AppSession session,
    String path,
    Map<String, Object?> body,
    String label,
  ) async {
    final endpoint = Uri.https(session.serverHost, '/sesmawebapi/api/$path');
    try {
      final response = await _client
          .post(
            endpoint,
            headers: {
              'Authorization': 'Bearer ${session.token}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not submit $label (HTTP ${response.statusCode}).',
        );
      }
      return utf8.decode(response.bodyBytes).trim();
    } on TimeoutException {
      throw SesmaliteApiException('Submitting $label timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not submit $label: $error');
    }
  }

  Future<Object?> _postAuthorizedJsonData(
    AppSession session,
    String path,
    Map<String, Object?> body,
    String label,
  ) async {
    final endpoint = Uri.https(session.serverHost, '/sesmawebapi/api/$path');
    try {
      final response = await _client
          .post(
            endpoint,
            headers: {
              'Authorization': 'Bearer ${session.token}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 40));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SesmaliteApiException(
          'Could not submit $label (HTTP ${response.statusCode}).',
        );
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on TimeoutException {
      throw SesmaliteApiException('Submitting $label timed out.');
    } on http.ClientException catch (error) {
      throw SesmaliteApiException('Could not submit $label: $error');
    } on FormatException {
      throw SesmaliteApiException('The server returned invalid $label data.');
    }
  }

  List<Map<String, dynamic>> _decodeObjectList(Object? decoded, String label) {
    if (decoded is! List) {
      throw SesmaliteApiException(
        'The server returned an invalid $label response.',
      );
    }
    return decoded
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Map<String, String> _decodeStringMap(Object? decoded, String label) {
    if (decoded is! Map) {
      throw SesmaliteApiException(
        'The server returned an invalid $label response.',
      );
    }
    return decoded.map(
      (key, value) => MapEntry(key.toString(), value?.toString() ?? ''),
    );
  }

  bool _decodeBooleanResponse(String raw, String label) {
    if (raw.isEmpty) return true;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is bool) return decoded;
      if (decoded is String) {
        final value = decoded.toLowerCase();
        if (value == 'true') return true;
        if (value == 'false') return false;
      }
    } on FormatException {
      final value = raw.toLowerCase();
      if (value == 'true') return true;
      if (value == 'false') return false;
    }
    throw SesmaliteApiException(
      'The server returned an invalid $label result.',
    );
  }

  bool _decodeBool(Object? decoded, String label) {
    if (decoded is bool) return decoded;
    if (decoded is String) {
      final value = decoded.toLowerCase();
      if (value == 'true') return true;
      if (value == 'false') return false;
    }
    throw SesmaliteApiException(
      'The server returned an invalid $label response.',
    );
  }

  Map<String, dynamic> _decodeObject(List<int> bodyBytes) {
    final decoded = jsonDecode(utf8.decode(bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected an object.');
    }
    return decoded;
  }

  String _errorMessage(Map<String, dynamic> payload, int statusCode) {
    final description = payload['error_description']?.toString();
    if (description != null && description.trim().isNotEmpty) {
      return description;
    }
    return 'Sign-in failed (HTTP $statusCode).';
  }

  void close() => _client.close();
}

class _ModuleEndpoint {
  const _ModuleEndpoint(this.path, this.employeeQuery, {this.method = 'GET'});

  final String path;
  final String employeeQuery;
  final String method;
}
