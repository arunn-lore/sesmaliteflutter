import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sesmalite_flutter/data/chat_message_cipher.dart';
import 'package:sesmalite_flutter/data/sesmalite_api.dart';
import 'package:sesmalite_flutter/data/session_store.dart';

void main() {
  const session = AppSession(
    employeeId: 'T12345',
    role: 'Teacher',
    token: 'test-token',
    serverHost: 'school.example.com',
  );

  group('getModuleData', () {
    final endpoints = <String, (String, String, String)>{
      'notifications': (
        '/sesmawebapi/api/TeachersNotification/GetNotificationList',
        'userId',
        'GET',
      ),
      'homework': (
        '/sesmawebapi/api/TrackHomework/GetHomeworkList',
        'empId',
        'GET',
      ),
      'assignments': (
        '/sesmawebapi/api/AssignmentAndProject/GetAllAssignments',
        'empID',
        'GET',
      ),
      'profile': (
        '/sesmawebapi/api/TeacherProfileDetails/GetTeacherProfileDetails',
        'context',
        'GET',
      ),
      'lms': ('/sesmawebapi/api/LeaveApplication/LeaveCount', 'empID', 'POST'),
      'parent_communication': (
        '/sesmawebapi/api/GetDetails/QueryMessages',
        'teacherID',
        'GET',
      ),
    };

    for (final entry in endpoints.entries) {
      test('uses HTTPS and authentication for ${entry.key}', () async {
        final client = MockClient((request) async {
          expect(request.url.scheme, 'https');
          expect(request.url.host, session.serverHost);
          expect(request.url.path, entry.value.$1);
          expect(
            request.url.queryParameters[entry.value.$2],
            session.employeeId,
          );
          expect(request.method, entry.value.$3);
          expect(request.headers['Authorization'], 'Bearer ${session.token}');
          return http.Response(jsonEncode({'result': 'ok'}), 200);
        });
        final api = SesmaliteApi(client: client);

        final result = await api.getModuleData(entry.key, session);

        expect(result, {'result': 'ok'});
        api.close();
      });
    }

    test(
      'converts the Android empty-notifications sentinel to an empty list',
      () async {
        final client = MockClient(
          (_) async => http.Response(
            jsonEncode([
              {'Date_Of_Sent': '2000-01-01T00:00:00'},
            ]),
            200,
          ),
        );
        final api = SesmaliteApi(client: client);

        expect(await api.getModuleData('notifications', session), isEmpty);
        api.close();
      },
    );

    test('preserves appointment records and related student data', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'm_Item1': [
              {'appointment': 'parent'},
            ],
            'm_Item2': [
              {'student': 'related'},
            ],
          }),
          200,
        ),
      );
      final api = SesmaliteApi(client: client);

      expect(await api.getModuleData('appointments', session), {
        'm_Item1': [
          {'appointment': 'parent'},
        ],
        'm_Item2': [
          {'student': 'related'},
        ],
      });
      api.close();
    });

    test('rejects modules without a mapped endpoint', () async {
      final api = SesmaliteApi(
        client: MockClient((_) async {
          fail('No request should be sent for an unmapped module.');
        }),
      );

      await expectLater(
        api.getModuleData('chat', session),
        throwsA(isA<SesmaliteApiException>()),
      );
      api.close();
    });
  });

  test(
    'submits check-in/out to the HTTPS API with the signed-in sender',
    () async {
      final client = MockClient((request) async {
        expect(request.url.scheme, 'https');
        expect(request.url.path, '/sesmawebapi/api/AddDetails/CheckInOut');
        expect(request.method, 'POST');
        expect(request.headers['Authorization'], 'Bearer ${session.token}');
        expect(request.bodyFields, {
          'sID': 'S100',
          'type': 'Checked In',
          'time': '08:15 AM',
          'sender': session.employeeId,
        });
        return http.Response(
          jsonEncode({'message': 'Broadcasted Successfully'}),
          200,
        );
      });
      final api = SesmaliteApi(client: client);

      final result = await api.submitCheckInOut(
        session: session,
        studentId: 'S100',
        type: 'Checked In',
        time: '08:15 AM',
      );

      expect(result, 'Broadcasted Successfully');
      api.close();
    },
  );

  test('uses the profile-verified payroll API over HTTPS', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.url.authority, '${session.serverHost}:85');
      expect(request.url.path, contains('/payrollhrmsseiapi/api/'));
      if (request.url.path.endsWith('/SignIn/LoginVerification')) {
        expect(request.url.queryParameters['UserName'], '9876543210');
        expect(request.url.queryParameters['password'], 'payroll-secret');
        return http.Response(jsonEncode({'item2': 'payroll-token'}), 200);
      }

      expect(request.headers['Authorization'], 'Bearer payroll-token');
      if (request.url.path.endsWith('/GetSalarySlipAccountingYear')) {
        expect(request.url.queryParameters['empid'], '12345');
        return http.Response(
          jsonEncode([
            {'accountingYearId': 7, 'accountingYear': '2025-2026'},
          ]),
          200,
        );
      }
      expect(request.url.path, endsWith('/GetAllGenerateSalaryByIdForAndroid'));
      expect(request.url.queryParameters['empId'], '12345');
      return http.Response(
        jsonEncode([
          {
            'item1': {
              'accountingYearId': 7,
              'month': 3,
              'salarySlipStatus': 'Published',
            },
            'item2': {'Basic': 1000},
            'item3': {'Tax': 100},
          },
        ]),
        200,
      );
    });
    final api = SesmaliteApi(client: client);

    final token = await api.signInToPayroll(
      session: session,
      mobileNumber: '9876543210',
      password: 'payroll-secret',
    );
    final years = await api.getPayrollAccountingYears(
      session: session,
      payrollToken: token,
    );
    final slips = await api.getPayrollSalarySlips(
      session: session,
      payrollToken: token,
    );

    expect(token, 'payroll-token');
    expect(years.single['accountingYearId'], 7);
    expect(slips.single['item1']['salarySlipStatus'], 'Published');
    api.close();
  });

  test('loads broadcast history and recipient status over HTTPS', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      if (request.url.path ==
          '/sesmawebapi/api/Communication/GetBroadCastMessageHistory') {
        expect(request.url.queryParameters['context'], session.employeeId);
        return http.Response(
          jsonEncode([
            {'MsgID': '42', 'msgTitle': 'Reminder'},
          ]),
          200,
        );
      }
      expect(
        request.url.path,
        '/sesmawebapi/api/Communication/GetBroadCastEmployeeHistory',
      );
      expect(request.url.queryParameters['msgID'], '42');
      return http.Response(
        jsonEncode([
          {'empID': 'E102', 'status': 'Delivered'},
        ]),
        200,
      );
    });
    final api = SesmaliteApi(client: client);

    final history = await api.getBroadcastHistory(session);
    final recipients = await api.getBroadcastEmployeeHistory(
      session: session,
      messageId: '42',
    );

    expect(history.single['msgTitle'], 'Reminder');
    expect(recipients.single['status'], 'Delivered');
    api.close();
  });

  test(
    'loads broadcast teacher options with branch and board filters',
    () async {
      final client = MockClient((request) async {
        expect(request.url.scheme, 'https');
        expect(request.url.path, '/sesmawebapi/api/Admin/GetTeacherDetails');
        expect(request.headers['Authorization'], 'Bearer ${session.token}');
        expect(jsonDecode(request.body), {
          'branch': ['M'],
          'board': ['STATE'],
        });
        return http.Response(jsonEncode(['E102 - Teacher Example']), 200);
      });
      final api = SesmaliteApi(client: client);

      final teachers = await api.getBroadcastTeachers(
        session: session,
        branches: ['M'],
        boards: ['STATE'],
      );

      expect(teachers, ['E102 - Teacher Example']);
      api.close();
    },
  );

  test(
    'sends broadcast payload over HTTPS with the current employee ID',
    () async {
      final client = MockClient((request) async {
        expect(request.url.scheme, 'https');
        expect(
          request.url.path,
          '/sesmawebapi/api/Communication/SendBroadCastMessage',
        );
        expect(request.method, 'POST');
        expect(request.headers['Authorization'], 'Bearer ${session.token}');
        expect(jsonDecode(request.body), {
          'role': 'Principal',
          'msgTitle': 'Schedule',
          'communicationID': session.employeeId,
          'msg': 'Updated schedule attached.',
          'branch': ['M'],
          'board': ['STATE'],
          'empdetails': ['E102'],
          'base64Url': {'schedule.pdf': 'AQID'},
        });
        return http.Response(jsonEncode({'message': 'Broadcast sent'}), 200);
      });
      final api = SesmaliteApi(client: client);

      final result = await api.sendBroadcast(
        session: session,
        title: 'Schedule',
        message: 'Updated schedule attached.',
        branches: ['M'],
        boards: ['STATE'],
        role: 'Principal',
        employeeIds: ['E102'],
        attachmentData: {'schedule.pdf': 'AQID'},
      );

      expect(result, 'Broadcast sent');
      api.close();
    },
  );

  test('loads teacher roles, exam descriptions, and class subjects', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      if (request.url.path == '/sesmawebapi/api/TeacherRole/GetTeacherRole') {
        expect(request.url.queryParameters['context'], session.employeeId);
        return http.Response(
          jsonEncode({
            'm_Item4': {'roleID': '5'},
            'm_Item5': {'roleID': '0'},
          }),
          200,
        );
      }
      if (request.url.path ==
          '/sesmawebapi/api/marksentry/GetExamDescriptions') {
        expect(request.url.queryParameters['context'], session.employeeId);
        return http.Response(
          jsonEncode([
            {
              'board': '1',
              'examClass': '5',
              'testDesriptions': ['FA-1'],
            },
          ]),
          200,
        );
      }
      expect(
        request.url.path,
        '/sesmawebapi/api/marksentry/GetSubjectsForSelectedExamDescription',
      );
      expect(request.url.queryParameters['context'], '1/5/FA-1');
      return http.Response(jsonEncode(['S20:Mathematics']), 200);
    });
    final api = SesmaliteApi(client: client);

    final roles = await api.getTeacherRoles(session);
    final exams = await api.getMarkExamDescriptions(session);
    final subjects = await api.getMarkSubjectsForExam(
      session: session,
      board: '1',
      studentClass: '5',
      examDescription: 'FA-1',
    );

    expect(roles['m_Item4'], {'roleID': '5'});
    expect(exams.single['examClass'], '5');
    expect(subjects, ['S20:Mathematics']);
    api.close();
  });

  test('loads marks students and saves the native marks payload', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      if (request.url.path ==
          '/sesmawebapi/api/marksentry/GetMarksEntryStudentList') {
        expect(jsonDecode(request.body), {
          'branch': 'B',
          'board': '1',
          'clas': '5',
          'section': 'A',
          'gender': 'Mixed',
          'subject': 'Mathematics',
          'subject_id': 'S20',
          'testDesc': 'FA-1',
          'role': '5',
        });
        return http.Response(
          jsonEncode({
            'errorMessage': 'null',
            'isAttendanceValid': 'true',
            'marksEntryStudentDetails': [
              {
                'id': '1001',
                'name': 'Student One',
                'isRTE': 'false',
                'attendance': '1',
                'marks': 'null',
              },
            ],
          }),
          200,
        );
      }
      expect(request.url.path, '/sesmawebapi/api/marksentry/SaveMarksEntry');
      expect(jsonDecode(request.body), {
        'board': 1,
        'role': 5,
        'examDesc': 'FA-1',
        'studentClass': '5',
        'studentWithMarks': [
          {
            'id': 1001,
            'attendance': 1.0,
            'isBlocked': 0,
            'marks': ['S20:Mathematics:18'],
          },
        ],
      });
      return http.Response(jsonEncode({'response': '200'}), 200);
    });
    final api = SesmaliteApi(client: client);

    final students = await api.getMarksEntryStudents(
      session: session,
      filters: {
        'branch': 'B',
        'board': '1',
        'clas': '5',
        'section': 'A',
        'gender': 'Mixed',
        'subject': 'Mathematics',
        'subject_id': 'S20',
        'testDesc': 'FA-1',
        'role': '5',
      },
    );
    final result = await api.saveMarksEntry(
      session: session,
      marks: {
        'board': 1,
        'role': 5,
        'examDesc': 'FA-1',
        'studentClass': '5',
        'studentWithMarks': [
          {
            'id': 1001,
            'attendance': 1.0,
            'isBlocked': 0,
            'marks': ['S20:Mathematics:18'],
          },
        ],
      },
    );

    expect(students['marksEntryStudentDetails'], hasLength(1));
    expect(result['response'], '200');
    api.close();
  });

  test('loads PTM students and topics and submits the native meeting payload', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      if (request.url.path ==
          '/sesmawebapi/api/ParentTeacherConference/GetCannedMessagesAndStudentsList') {
        expect(jsonDecode(request.body), {
          'branch': 'Mico Layout',
          'board': 'STATE',
          'clas': '5',
          'section': 'A',
          'stage': 'STUDENT',
          'month': 'Dec',
        });
        return http.Response(
          jsonEncode({
            'm_Item1': [
              {
                'listName': 'Reading',
                'order': 1,
                'isRequired': true,
                'cannedMessagesList': ['Reads fluently'],
              },
            ],
            'm_Item2': [
              {'studentId': 1001, 'studentName': 'Student One'},
            ],
            'm_Item3': '',
          }),
          200,
        );
      }
      expect(
        request.url.path,
        '/sesmawebapi/api/ParentTeacherConference/SubmitMeetingDetails',
      );
      expect(jsonDecode(request.body), {
        'studentId': 1001,
        'currentStd': '5',
        'currentSection': 'A',
        'currentBranch': 'M',
        'currentBoard': 1,
        'currentTeacher': session.employeeId,
        'updatedBy': session.employeeId,
        'stage': 'STUDENT',
        'month': 'Dec',
        'selectedTopics': [
          {
            'listName': 'Reading',
            'order': 1,
            'cannedMessagesList': ['Reads fluently'],
          },
        ],
      });
      return http.Response('true', 200);
    });
    final api = SesmaliteApi(client: client);

    final response = await api.getPtmStudentsAndTopics(
      session: session,
      branch: 'Mico Layout',
      board: 'STATE',
      studentClass: '5',
      section: 'A',
      stage: 'STUDENT',
      month: 'Dec',
    );
    final submitted = await api.submitPtm(
      session: session,
      meeting: {
        'studentId': 1001,
        'currentStd': '5',
        'currentSection': 'A',
        'currentBranch': 'M',
        'currentBoard': 1,
        'currentTeacher': session.employeeId,
        'updatedBy': session.employeeId,
        'stage': 'STUDENT',
        'month': 'Dec',
        'selectedTopics': [
          {
            'listName': 'Reading',
            'order': 1,
            'cannedMessagesList': ['Reads fluently'],
          },
        ],
      },
    );

    expect(response['m_Item2'], hasLength(1));
    expect(submitted, isTrue);
    api.close();
  });

  test('loads PTM history students, months, and preview details', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      final body = jsonDecode(request.body);
      if (request.url.path ==
          '/sesmawebapi/api/ParentTeacherConferenceHistory/GetStudentsList') {
        expect(body, {
          'sid': '',
          'branch': 'M',
          'board': 'STATE',
          'section': 'A',
          'clas': '5',
          'month': '',
        });
        return http.Response(
          jsonEncode({
            'm_Item1': [
              {'studentId': 1001, 'studentName': 'Student One'},
            ],
          }),
          200,
        );
      }
      if (request.url.path ==
          '/sesmawebapi/api/ParentTeacherConferenceHistory/GetPTMMonth') {
        expect(body, {
          'sid': '1001',
          'branch': 'M',
          'board': 'STATE',
          'section': 'A',
          'clas': '5',
          'month': '',
        });
        return http.Response(
          jsonEncode([
            {'Month': 'Dec', 'AcademicYear': '2026-27'},
          ]),
          200,
        );
      }
      expect(
        request.url.path,
        '/sesmawebapi/api/ParentTeacherConferenceHistory/PTMDetails',
      );
      expect(body, {
        'sid': '1001',
        'branch': 'M',
        'board': 'STATE',
        'section': 'A',
        'clas': '5',
        'month': 'Dec',
      });
      return http.Response(
        jsonEncode({
          'studentId': 1001,
          'isAbsent': 'N',
          'attendeeName': 'Parent One',
        }),
        200,
      );
    });
    final api = SesmaliteApi(client: client);

    final students = await api.getPtmHistoryStudents(
      session: session,
      branch: 'M',
      board: 'STATE',
      studentClass: '5',
      section: 'A',
    );
    final months = await api.getPtmHistoryMonths(
      session: session,
      studentId: '1001',
      branch: 'M',
      board: 'STATE',
      studentClass: '5',
      section: 'A',
    );
    final details = await api.getPtmHistoryDetails(
      session: session,
      studentId: '1001',
      branch: 'M',
      board: 'STATE',
      studentClass: '5',
      section: 'A',
      month: 'Dec',
    );

    expect(students.single['studentName'], 'Student One');
    expect(months.single['AcademicYear'], '2026-27');
    expect(details['attendeeName'], 'Parent One');
    api.close();
  });

  test('loads indent forms and submits the native request payload over HTTPS', () async {
    final requestPayload = {
      'requestid': 0,
      'requestdate': '-',
      'requestname': '-',
      'categoryid': 4,
      'branch': {'1': 'MICO Layout'},
      'department': {'8': 'Maintenance'},
      'category': {'4': 'Supplies'},
      'deptid': 8,
      'branchid': 1,
      'branchname': 'MICO Layout',
      'purpose': 'Replace classroom supplies',
      'createdby': session.employeeId,
      'status': 'Pending',
      'tot_estimate_amt': 150.0,
      'tot_qty': 2,
      'remarks': 'Urgent',
      'attachments': '',
      'base64Url': <String, String>{},
      'ItemDTO': [
        {
          'item_id': 9,
          'itemname': 'Whiteboard marker',
          'deptid': 8,
          'requestedqty': 2,
          'estimate_amt': 150.0,
          'item_status': 'Pending',
          'item_remarks': '-',
        },
      ],
    };
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      switch (request.url.path) {
        case '/sesmawebapi/api/TeacherRole/GetIndentMenu':
          expect(request.url.queryParameters['empid'], session.employeeId);
          return http.Response(jsonEncode(['material_view']), 200);
        case '/sesmawebapi/api/FormDetails/GetAllRequestForUser':
          expect(request.url.queryParameters['userid'], session.employeeId);
          return http.Response(
            jsonEncode([
              {'requestid': 3},
            ]),
            200,
          );
        case '/sesmawebapi/api/CategoryMaster/GetAllCategoryIdName':
          return http.Response(jsonEncode({'4': 'Supplies'}), 200);
        case '/sesmawebapi/api/CategoryMaster/GetAllDepartmentByCategoryIdName':
          expect(request.url.queryParameters, {
            'categoryId': '4',
            'branchId': '1',
          });
          return http.Response(jsonEncode({'8': 'Maintenance'}), 200);
        case '/sesmawebapi/api/InventoryCategoryItem/GetAllInventoryItemByCategory':
          expect(request.url.queryParameters, {
            'categoryid': '4',
            'departmentid': '8',
          });
          return http.Response(
            jsonEncode([
              {'item_id': 9, 'item_name': 'Whiteboard marker'},
            ]),
            200,
          );
        case '/sesmawebapi/api/FormDetails/RequestRegistration':
          expect(request.method, 'POST');
          expect(jsonDecode(request.body), requestPayload);
          return http.Response(jsonEncode({'ok': true}), 200);
        default:
          fail('Unexpected indent endpoint: ${request.url.path}');
      }
    });
    final api = SesmaliteApi(client: client);

    expect(await api.getIndentMenu(session), ['material_view']);
    expect((await api.getIndentRequests(session)).single['requestid'], 3);
    expect(await api.getIndentCategories(session), {'4': 'Supplies'});
    expect(
      await api.getIndentDepartments(
        session: session,
        categoryId: 4,
        branchId: 1,
      ),
      {'8': 'Maintenance'},
    );
    expect(
      (await api.getIndentItems(
        session: session,
        categoryId: 4,
        departmentId: 8,
      )).single['item_id'],
      9,
    );
    expect(
      await api.submitIndentRequest(session: session, request: requestPayload),
      {'ok': true},
    );
    api.close();
  });

  test('loads the authorized student directory and server clock', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      if (request.url.path ==
          '/sesmawebapi/api/GetDetails/GetSpecialMeStudents') {
        return http.Response(
          jsonEncode([
            {'id': 'S100', 'name': 'Student One'},
          ]),
          200,
        );
      }
      expect(request.url.path, '/sesmawebapi/api/GetDetails/GetDateTime');
      return http.Response(
        jsonEncode({'serverdate': '2026-12-04', 'servertime': '14:05:00'}),
        200,
      );
    });
    final api = SesmaliteApi(client: client);

    final students = await api.getSpecialMeStudents(session);
    final serverTime = await api.getServerDateTime(session);

    expect(students, [
      {'id': 'S100', 'name': 'Student One'},
    ]);
    expect(serverTime, {'serverdate': '2026-12-04', 'servertime': '14:05:00'});
    api.close();
  });

  test(
    'loads leave balances and transaction history for the employee',
    () async {
      final client = MockClient((request) async {
        expect(request.url.scheme, 'https');
        expect(request.url.queryParameters['empid'], '123');
        expect(request.headers['Authorization'], 'Bearer ${session.token}');
        if (request.url.path ==
            '/sesmawebapi/api/LeaveMaster/GetLeaveSummaryById') {
          return http.Response(
            jsonEncode([
              {'EmpId': 123, 'LeaveTypeName': 'Annual', 'AvailableLeave': 4.5},
            ]),
            200,
          );
        }
        expect(
          request.url.path,
          '/sesmawebapi/api/LeaveMaster/GetLeaveTransactionById',
        );
        return http.Response(
          jsonEncode([
            {'EmpId': 123, 'Status': 'Pending'},
          ]),
          200,
        );
      });
      final api = SesmaliteApi(client: client);

      final balances = await api.getLeaveBalances(
        session: session,
        employeeId: 123,
      );
      final history = await api.getLeaveTransactions(
        session: session,
        employeeId: 123,
      );

      expect(balances.single['AvailableLeave'], 4.5);
      expect(history.single['Status'], 'Pending');
      api.close();
    },
  );

  test('loads homework assignments and student submission tracking', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      if (request.url.path ==
          '/sesmawebapi/api/TrackHomework/GetHomeworkList') {
        expect(request.url.queryParameters['empId'], session.employeeId);
        return http.Response(
          jsonEncode([
            {
              'homeworkId': 31,
              'homework': 'Read chapter 4',
              'dateOfHomeWork': '2026-12-03T00:00:00',
            },
          ]),
          200,
        );
      }
      expect(
        request.url.path,
        '/sesmawebapi/api/TrackHomework/TrackHomeworKById',
      );
      expect(request.url.queryParameters['homeworkId'], '31');
      return http.Response(
        jsonEncode([
          {
            'sID': 101,
            'studentName': 'Student One',
            'isSubmitted': true,
            'dateOfSubmit': '2026-12-03T12:15:00',
          },
        ]),
        200,
      );
    });
    final api = SesmaliteApi(client: client);

    final assignments = await api.getHomeworkAssignments(session);
    final students = await api.getHomeworkStudentTracking(
      session: session,
      homeworkId: 31,
    );

    expect(assignments.single['homework'], 'Read chapter 4');
    expect(students.single['isSubmitted'], isTrue);
    api.close();
  });

  test('loads monthly attendance using the normalized employee ID', () async {
    const employeeSession = AppSession(
      employeeId: 'E00123',
      role: 'Teacher',
      token: 'attendance-token',
      serverHost: 'school.example.com',
    );
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(
        request.url.path,
        '/sesmawebapi/api/TeacherQRAttendance/GetEmpAttendanceSummary',
      );
      expect(request.url.queryParameters, {
        'EmpId': '123',
        'month': '12',
        'year': '2026',
      });
      expect(
        request.headers['Authorization'],
        'Bearer ${employeeSession.token}',
      );
      return http.Response(
        jsonEncode([
          {
            'SummaryId': 7,
            'DateOfAttendance': '2026-12-03T00:00:00',
            'AttendanceStatus': 'Present',
            'LoginTime': '08:30:00',
          },
        ]),
        200,
      );
    });
    final api = SesmaliteApi(client: client);

    final result = await api.getMonthlyAttendanceSummary(
      session: employeeSession,
      month: 12,
      year: 2026,
    );

    expect(result.single['AttendanceStatus'], 'Present');
    api.close();
  });

  test('rejects attendance lookup for nonnumeric employee IDs', () async {
    final api = SesmaliteApi(
      client: MockClient((_) async {
        fail('Invalid employee IDs must not trigger an API request.');
      }),
    );

    await expectLater(
      api.getMonthlyAttendanceSummary(session: session, month: 12, year: 2026),
      throwsA(isA<SesmaliteApiException>()),
    );
    api.close();
  });

  test('loads and validates employee attendance actions over HTTPS', () async {
    final requestBody = {
      'empID': session.employeeId,
      'board': 1,
      'branch': 'Main',
      '_class': '1',
      'section': '',
      'current_Lati_Longi': '12.9,77.6',
      'checkType': 'checkIN',
      'attendance_Status': 1,
      'locationAddress': 'Main campus',
      'otherReason': null,
    };
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      switch (request.url.path) {
        case '/sesmawebapi/api/Login/geolocation':
          return http.Response('true', 200);
        case '/sesmawebapi/api/TeacherQRAttendance/GetAllQRLocations':
          return http.Response(
            jsonEncode([
              {'location_name': 'Main campus'},
            ]),
            200,
          );
        case '/sesmawebapi/api/TeacherQRAttendance/GetAttendanceByDate':
          expect(request.url.queryParameters, {
            'empId': session.employeeId,
            'AttendanceDate': '2026-12-03 00:00:00',
          });
          return http.Response(
            jsonEncode([
              {'slNo': 1, 'check_type': 'checkIN'},
            ]),
            200,
          );
        case '/sesmawebapi/api/TeacherQRAttendance/ValidateLocation':
        case '/sesmawebapi/api/TeacherQRAttendance/ValidateCheckOut':
          expect(request.method, 'POST');
          expect(jsonDecode(request.body), requestBody);
          return http.Response('true', 200);
        case '/sesmawebapi/api/TeacherQRAttendance/ValidateAttendance':
          expect(jsonDecode(request.body), requestBody);
          return http.Response(
            jsonEncode({'m_Item1': true, 'm_Item2': true}),
            200,
          );
        case '/sesmawebapi/api/TeacherQRAttendance/SubmitAttendenceDetails':
          expect(jsonDecode(request.body), {
            ...requestBody,
            'current_Lati_Longi': '12.9,77.6',
          });
          return http.Response(
            jsonEncode({
              'm_Item1': {'checkType': 'checkIN'},
            }),
            200,
          );
        default:
          fail('Unexpected attendance endpoint ${request.url.path}');
      }
    });
    final api = SesmaliteApi(client: client);

    expect(await api.isEmployeeAttendanceLocationRequired(session), isTrue);
    expect(
      (await api.getAttendanceGeofences(session)).single['location_name'],
      'Main campus',
    );
    expect(
      (await api.getEmployeeAttendanceForDate(
        session: session,
        date: DateTime(2026, 12, 3),
      )).single['slNo'],
      1,
    );
    expect(
      await api.validateEmployeeAttendanceLocation(
        session: session,
        request: requestBody,
      ),
      isTrue,
    );
    expect(
      await api.validateEmployeeAttendanceCheckType(
        session: session,
        request: requestBody,
      ),
      isTrue,
    );
    expect(
      await api.validateEmployeeBreak(session: session, request: requestBody),
      {'m_Item1': true, 'm_Item2': true},
    );
    expect(
      await api.submitEmployeeAttendance(
        session: session,
        request: requestBody,
      ),
      {
        'm_Item1': {'checkType': 'checkIN'},
      },
    );
    api.close();
  });

  test('loads recent private chats and staff contacts', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      if (request.url.path ==
          '/sesmawebapi/api/Chat/GetLastMessagesOfPrivate') {
        expect(request.url.queryParameters['loginuserId'], session.employeeId);
        return http.Response(
          jsonEncode([
            {
              'UserId': 'T12346',
              'FullName': 'Second Teacher',
              'LastMessage': 'encrypted:Preview',
            },
          ]),
          200,
        );
      }
      expect(request.url.path, '/sesmawebapi/api/Chat/GetAllTeachers');
      return http.Response(
        jsonEncode([
          {'uid': 'T12346', 'fullname': 'Second Teacher'},
        ]),
        200,
      );
    });
    final api = SesmaliteApi(
      client: client,
      chatCipher: const _TestChatCipher(),
    );

    final recent = await api.getRecentChats(session);
    final contacts = await api.getChatTeachers(session);

    expect(recent.single['UserId'], 'T12346');
    expect(recent.single['LastMessage'], 'Preview');
    expect(contacts.single['uid'], 'T12346');
    api.close();
  });

  test('loads and decrypts only the signed-in user group previews', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      if (request.url.path == '/sesmawebapi/api/Chat/GetAllChatGroups') {
        return http.Response(
          jsonEncode([
            {'GroupId': 10, 'GroupName': 'Staff'},
            {'GroupId': 11, 'GroupName': 'Other'},
          ]),
          200,
        );
      }
      if (request.url.path == '/sesmawebapi/api/Chat/GetGroupIdsForUser') {
        expect(request.url.queryParameters['userId'], session.employeeId);
        return http.Response(jsonEncode([10]), 200);
      }
      expect(request.url.path, '/sesmawebapi/api/Chat/GetLastMessagesOfGroup');
      expect(request.url.queryParameters['groupId'], '10');
      return http.Response(
        jsonEncode([
          {
            'GroupId': 10,
            'GroupName': 'Staff',
            'LastMessage': 'encrypted:Reminder',
            'LastMessageTime': '12:00',
          },
        ]),
        200,
      );
    });
    final api = SesmaliteApi(
      client: client,
      chatCipher: const _TestChatCipher(),
    );

    final groups = await api.getChatGroups(session);

    expect(groups, hasLength(1));
    expect(groups.single['GroupName'], 'Staff');
    expect(groups.single['LastMessage'], 'Reminder');
    api.close();
  });

  test('loads, marks read, and sends encrypted group messages', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      if (request.method == 'GET') {
        expect(request.url.path, '/sesmawebapi/api/Chat/GetGroupMessages');
        expect(request.url.queryParameters['groupId'], '10');
        return http.Response(
          jsonEncode([
            {
              'GMId': 5,
              'SenderName': 'Teacher',
              'SenderId': 'T12346',
              'GroupId': 10,
              'MessageText': 'encrypted:Hello group',
              'SentAt': '2026-12-04T12:00:00',
            },
          ]),
          200,
        );
      }
      if (request.method == 'PUT') {
        expect(
          request.url.path,
          '/sesmawebapi/api/Chat/UpdateGroupMessageStatus',
        );
        expect(request.url.queryParameters, {
          'receiverId': session.employeeId,
          'groupId': '10',
          'status': '1',
        });
        return http.Response('', 204);
      }
      expect(request.url.path, '/sesmawebapi/api/Chat/SendGroupMessage');
      expect(
        request.headers['Content-Type'],
        startsWith('multipart/form-data; boundary='),
      );
      expect(request.body, contains('name="SenderId"'));
      expect(request.body, contains(session.employeeId));
      expect(request.body, contains('name="GroupId"'));
      expect(request.body, contains('10'));
      expect(request.body, contains('encrypted:Reply'));
      expect(request.body, contains('name="fileName"'));
      expect(request.body, contains('notes.txt'));
      expect(request.body, contains('name="fileData"; filename="notes.txt"'));
      expect(request.body, contains('TEST-FILE'));
      return http.Response(
        jsonEncode({'success': true, 'message': 'Sent'}),
        200,
      );
    });
    final api = SesmaliteApi(
      client: client,
      chatCipher: const _TestChatCipher(),
    );

    final messages = await api.getGroupMessages(session: session, groupId: 10);
    await api.markGroupMessagesRead(session: session, groupId: 10);
    final sent = await api.sendGroupMessage(
      session: session,
      groupId: 10,
      message: 'Reply',
      fileStream: Stream.value(utf8.encode('TEST-FILE')),
      fileLength: 9,
      fileName: 'notes.txt',
    );

    expect(messages.single['MessageText'], 'Hello group');
    expect(sent, isTrue);
    api.close();
  });

  test('creates groups with the native request body', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.url.path, '/sesmawebapi/api/Chat/CreateGroup');
      expect(request.method, 'POST');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      expect(jsonDecode(request.body), {
        'groupName': 'Staff',
        'empIds': ['T12346', 'T12345'],
      });
      return http.Response('42', 200);
    });
    final api = SesmaliteApi(client: client);

    final groupId = await api.createChatGroup(
      session: session,
      name: 'Staff',
      employeeIds: const ['T12346', 'T12345'],
    );

    expect(groupId, 42);
    api.close();
  });

  test('sends and reads private chat messages with authentication', () async {
    var requestCount = 0;
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      if (request.method == 'GET') {
        expect(request.url.path, '/sesmawebapi/api/Chat/GetPrivateMessages');
        expect(request.url.queryParameters, {
          'senderId': session.employeeId,
          'receiverId': 'T12346',
        });
        return http.Response(
          jsonEncode([
            {
              'Id': 4,
              'SenderId': 'T12346',
              'ReceiverId': session.employeeId,
              'MessageText': 'encrypted:Hello',
            },
          ]),
          200,
        );
      }
      if (request.method == 'PUT') {
        expect(
          request.url.path,
          '/sesmawebapi/api/Chat/UpdatePrivateMessageStatus',
        );
        expect(request.url.queryParameters['status'], '1');
        return http.Response('', 204);
      }
      expect(request.url.path, '/sesmawebapi/api/Chat/SendPrivateMessage');
      expect(
        request.headers['Content-Type'],
        startsWith('multipart/form-data; boundary='),
      );
      expect(request.body, contains('name="SenderId"'));
      expect(request.body, contains(session.employeeId));
      expect(request.body, contains('name="ReceiverId"'));
      expect(request.body, contains('T12346'));
      expect(request.body, contains('name="MessageText"'));
      expect(request.body, contains('encrypted:Reply'));
      expect(request.body, contains('name="fileName"'));
      expect(request.body, contains('notes.txt'));
      expect(request.body, contains('name="fileData"; filename="notes.txt"'));
      expect(request.body, contains('TEST-FILE'));
      requestCount++;
      return http.Response(
        jsonEncode({'success': true, 'message': 'Sent'}),
        200,
      );
    });
    final api = SesmaliteApi(
      client: client,
      chatCipher: const _TestChatCipher(),
    );

    final messages = await api.getPrivateMessages(
      session: session,
      otherUserId: 'T12346',
    );
    await api.markPrivateMessagesRead(session: session, otherUserId: 'T12346');
    final sent = await api.sendPrivateMessage(
      session: session,
      receiverId: 'T12346',
      message: 'Reply',
      fileStream: Stream.value(utf8.encode('TEST-FILE')),
      fileLength: 9,
      fileName: 'notes.txt',
    );

    expect(messages.single['MessageText'], 'Hello');
    expect(sent, isTrue);
    expect(requestCount, 1);
    api.close();
  });

  test('submits leave applications with the Android JSON shape', () async {
    final requestBody = <String, Object?>{
      'EmpId': 123,
      'LeaveTypeId': 2,
      'LeaveDuration': 1.0,
      'Status': 'Pending',
    };
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(
        request.url.path,
        '/sesmawebapi/api/LeaveMaster/LeaveTransactionRegistration',
      );
      expect(request.method, 'POST');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      expect(request.headers['Content-Type'], 'application/json');
      expect(jsonDecode(request.body), requestBody);
      return http.Response('true', 200);
    });
    final api = SesmaliteApi(client: client);

    final result = await api.applyForLeave(
      session: session,
      request: requestBody,
    );

    expect(result, isTrue);
    api.close();
  });

  test('cancels a leave request through the transaction endpoint', () async {
    final requestBody = <String, Object?>{
      'EmpId': 123,
      'LeaveId': 7,
      'Status': 'Cancelled',
    };
    final client = MockClient((request) async {
      expect(
        request.url.path,
        '/sesmawebapi/api/LeaveMaster/UpdateLeaveTransaction',
      );
      expect(request.method, 'POST');
      expect(jsonDecode(request.body), requestBody);
      return http.Response(jsonEncode('true'), 200);
    });
    final api = SesmaliteApi(client: client);

    final result = await api.cancelLeave(
      session: session,
      request: requestBody,
    );

    expect(result, isTrue);
    api.close();
  });

  test('loads a parent conversation using its query ID', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(
        request.url.path,
        '/sesmawebapi/api/GetDetails/ConversationMessages',
      );
      expect(request.url.queryParameters['queryID'], '17');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      return http.Response(
        jsonEncode([
          {
            'messageID': '1',
            'message': 'Hello',
            'messagefrom': 'P100',
            'messagetime': '09:15 AM',
            'queryID': 17,
          },
        ]),
        200,
      );
    });
    final api = SesmaliteApi(client: client);

    final result = await api.getParentConversation(
      session: session,
      queryId: 17,
    );

    expect(result.single['message'], 'Hello');
    api.close();
  });

  test('sends a parent message with the Android form fields', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.url.path, '/sesmawebapi/api/AddDetails/Message');
      expect(request.method, 'POST');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      expect(request.bodyFields, {
        'mesgfrom': session.employeeId,
        'mesgto': 'P100',
        's_id': 'S100',
        'mesg': 'Thank you',
        'q_id': '17',
      });
      return http.Response(
        jsonEncode({'message': 'Inserted Successfully'}),
        200,
      );
    });
    final api = SesmaliteApi(client: client);

    final result = await api.sendParentMessage(
      session: session,
      recipientId: 'P100',
      studentId: 'S100',
      message: 'Thank you',
      queryId: 17,
    );

    expect(result, 'Inserted Successfully');
    api.close();
  });

  test('loads activity tracker data with the selected filters', () async {
    final client = MockClient((request) async {
      expect(request.url.scheme, 'https');
      expect(request.url.path, '/sesmawebapi/api/Admin/GetDailyTransaction');
      expect(request.url.queryParameters, {
        'date': '2026-02-12',
        'empID': session.employeeId,
        'board': '3',
        'branch': 'B',
      });
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      return http.Response(
        jsonEncode({'m_Item1': {}, 'm_Item2': {}, 'm_Item3': 'Working'}),
        200,
      );
    });
    final api = SesmaliteApi(client: client);

    final result = await api.getActivityTrackerData(
      session: session,
      date: DateTime(2026, 2, 12),
      board: '3',
      branch: 'B',
    );

    expect(result, {'m_Item1': {}, 'm_Item2': {}, 'm_Item3': 'Working'});
    api.close();
  });
}

class _TestChatCipher implements ChatMessageCipher {
  const _TestChatCipher();

  @override
  Future<String> decrypt(String text) async {
    if (!text.startsWith('encrypted:')) {
      throw const FormatException('Expected an encrypted message.');
    }
    return text.substring('encrypted:'.length);
  }

  @override
  Future<String> encrypt(String text) async => 'encrypted:$text';
}
