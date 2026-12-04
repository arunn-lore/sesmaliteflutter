import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sesmalite_flutter/data/sesmalite_api.dart';
import 'package:sesmalite_flutter/data/session_store.dart';
import 'package:sesmalite_flutter/screens/leave_management_screen.dart';

void main() {
  const session = AppSession(
    employeeId: 'E000123',
    role: 'Teacher',
    token: 'leave-token',
    serverHost: 'school.example.com',
  );

  testWidgets('shows own balances and newest leave requests first', (
    tester,
  ) async {
    final api = SesmaliteApi(
      client: MockClient((request) async {
        if (request.url.path ==
            '/sesmawebapi/api/LeaveMaster/GetLeaveSummaryById') {
          expect(request.url.queryParameters['empid'], '123');
          return http.Response(
            jsonEncode([
              {
                'EmpId': 123,
                'LeaveTypeName': 'Annual',
                'AvailableLeave': 4.5,
                'AvailedLeave': 2.5,
                'CarryOverBalance': 1,
                'CalenderYear': '2026',
              },
              {
                'EmpId': 999,
                'LeaveTypeName': 'Other employee private balance',
                'AvailableLeave': 99,
                'CalenderYear': '2026',
              },
            ]),
            200,
          );
        }
        if (request.url.path ==
            '/sesmawebapi/api/LeaveMaster/GetLeaveTransactionById') {
          return http.Response(
            jsonEncode([
              {
                'LeaveId': 1,
                'LeaveTypeName': 'Older request',
                'LeaveFrom': '2020-05-01T00:00:00',
                'LeaveTo': '2020-05-01T00:00:00',
                'LeaveDuration': 1,
                'CreatedOn': '2020-04-20T10:00:00',
                'Status': 'Pending',
              },
              {
                'LeaveId': 2,
                'LeaveTypeName': 'Newest request',
                'LeaveFrom': '2099-12-10T00:00:00',
                'LeaveTo': '2099-12-11T00:00:00',
                'LeaveDuration': 2,
                'CreatedOn': '2026-12-03T10:00:00',
                'Status': 'Approved',
              },
            ]),
            200,
          );
        }
        fail('Unexpected leave endpoint ${request.url.path}');
      }),
    );
    addTearDown(api.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LeaveManagementScreen(session: session, api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Annual'), findsOneWidget);
    expect(find.text('Other employee private balance'), findsNothing);
    expect(find.text('4.5 days left'), findsOneWidget);
    expect(find.text('Used 2.5 of 7 · Carry over 1'), findsOneWidget);
    expect(find.text('10 Dec 2099 — 11 Dec 2099'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Newest request')).dy,
      lessThan(tester.getTopLeft(find.text('Older request')).dy),
    );

    await tester.tap(find.text('Newest request'));
    await tester.pumpAndSettle();
    expect(find.text('Applied on'), findsOneWidget);
    expect(find.text('03 Dec 2026'), findsOneWidget);
    expect(find.text('Cancel request'), findsOneWidget);

    await tester.tap(find.text('Newest request'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Older request'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel request'), findsNothing);
  });

  testWidgets('requires a date before submitting a leave request', (
    tester,
  ) async {
    final api = SesmaliteApi(
      client: MockClient((request) async {
        if (request.url.path ==
            '/sesmawebapi/api/LeaveMaster/GetLeaveSummaryById') {
          return http.Response(
            jsonEncode([
              {
                'EmpId': 123,
                'LeaveTypeId': 2,
                'LeaveTypeName': 'Annual',
                'AvailableLeave': 4.5,
                'CalenderYear': '2026',
              },
            ]),
            200,
          );
        }
        if (request.url.path ==
            '/sesmawebapi/api/LeaveMaster/GetLeaveTransactionById') {
          return http.Response('[]', 200);
        }
        fail('Unexpected leave endpoint ${request.url.path}');
      }),
    );
    addTearDown(api.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LeaveManagementScreen(session: session, api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annual (available 4.5)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit leave request'));
    await tester.pumpAndSettle();

    expect(find.text('Select the leave date or date range.'), findsOneWidget);
  });
}
