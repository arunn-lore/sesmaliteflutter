import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sesmalite_flutter/data/sesmalite_api.dart';
import 'package:sesmalite_flutter/data/session_store.dart';
import 'package:sesmalite_flutter/screens/employee_attendance_dashboard.dart';

void main() {
  testWidgets('shows clock and break actions from today attendance', (
    tester,
  ) async {
    const session = AppSession(
      employeeId: 'T12345',
      role: 'Teacher',
      token: 'attendance-token',
      serverHost: 'school.example.com',
    );
    final api = SesmaliteApi(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/sesmawebapi/api/TeacherQRAttendance/GetAttendanceByDate':
            return http.Response(
              jsonEncode([
                {
                  'slNo': 1,
                  'attendance_Status': '1',
                  'check_type': 'checkIN',
                  'check_Time': '2026-12-03T08:30:00',
                },
                {
                  'slNo': 2,
                  'attendance_Status': '2',
                  'check_type': 'checkOUT',
                  'check_Time': '2026-12-03T12:30:00',
                },
              ]),
              200,
            );
          case '/sesmawebapi/api/TeacherProfileDetails/GetTeacherProfileDetails':
            return http.Response(
              jsonEncode({
                'empName': 'Taylor Teacher',
                'branch': 'Branch One',
                'desg': 'Teacher',
                'department': 'Science',
              }),
              200,
            );
          case '/sesmawebapi/api/TeacherQRAttendance/GetAllQRLocations':
            return http.Response('[]', 200);
          default:
            fail('Unexpected attendance endpoint ${request.url.path}');
        }
      }),
    );
    addTearDown(api.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EmployeeAttendanceDashboard(session: session, api: api),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Taylor Teacher'), findsOneWidget);
    expect(find.textContaining('Branch One'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Clock out'), findsOneWidget);
    expect(find.text('Resume lunch'), findsOneWidget);
  });
}
