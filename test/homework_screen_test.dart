import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sesmalite_flutter/data/sesmalite_api.dart';
import 'package:sesmalite_flutter/data/session_store.dart';
import 'package:sesmalite_flutter/screens/homework_screen.dart';

void main() {
  testWidgets('shows homework and submitted versus pending students', (
    tester,
  ) async {
    const session = AppSession(
      employeeId: 'T12345',
      role: 'Teacher',
      token: 'homework-token',
      serverHost: 'school.example.com',
    );
    final api = SesmaliteApi(
      client: MockClient((request) async {
        if (request.url.path ==
            '/sesmawebapi/api/TrackHomework/GetHomeworkList') {
          return http.Response(
            jsonEncode([
              {
                'homeworkId': 31,
                'homework': 'Read chapter four',
                'dateOfHomeWork': '2026-12-03T00:00:00',
              },
            ]),
            200,
          );
        }
        if (request.url.path ==
            '/sesmawebapi/api/TrackHomework/TrackHomeworKById') {
          return http.Response(
            jsonEncode([
              {
                'sID': 101,
                'studentName': 'Student Alpha',
                'isSubmitted': true,
                'dateOfSubmit': '2026-12-04T12:15:00',
              },
              {
                'sID': 102,
                'studentName': 'Student Beta',
                'isSubmitted': false,
                'dateOfSubmit': null,
              },
            ]),
            200,
          );
        }
        fail('Unexpected homework endpoint ${request.url.path}');
      }),
    );
    addTearDown(api.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeworkScreen(session: session, api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Read chapter four'), findsOneWidget);
    expect(find.text('Student Alpha'), findsOneWidget);
    expect(find.textContaining('Submitted 04-12-2026'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Student Beta'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Student Beta'), findsOneWidget);
    expect(find.textContaining('Not submitted'), findsOneWidget);
  });
}
