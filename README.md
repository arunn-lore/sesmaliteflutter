# Sesmalite Flutter

Flutter companion app for Sesmalite. API requests use HTTPS and authenticated
sessions. Android and iOS share the Flutter UI and API layer.

## Development

From this directory:

```shell
flutter pub get
flutter analyze
flutter test
```

Build Android with `flutter build apk --debug`.

Build iOS on macOS with Xcode installed using `flutter build ios --no-codesign`.
The iOS Xcode target uses Swift Package Manager for Flutter plugins; CocoaPods
is not required.

The Message Broadcast workflow includes sent-message history, audience filters
for branch/board/role and individual teachers, optional file attachment, and
recipient delivery status.

Marks Entry supports class- and subject-teacher assignments, exam/subject
selection, student attendance and absent/RTE indicators, and saving marks.

Homework Tracker displays assignment details and monitors student submission
status, with filters for submitted and pending work.

Leave Management shows employee leave balances, usage and carry-over, and a
newest-first transaction history. Employees can apply for single-day,
half-day, or date-range leave with balance validation, and cancel eligible
future pending or approved requests.

Parent-Teacher Conference supports student evaluations, meeting submissions,
and per-student history with month-by-month preview details.

Employee Attendance provides daily clock-in/out, lunch and other-break
tracking with server-side location validation, plus a month calendar and daily
attendance summaries. iOS requests location only while an employee is marking
attendance and only when the school requires it.

The iOS build stages the existing native chat-crypto key accessor into the
signed app bundle at build time so chat messages remain compatible with the
native client. The key is not duplicated in Flutter or Swift source. Keep the
Flutter project in the Sesmalite repository layout for this build step to find
`app/src/main/java/extras/CryptoUtils.kt`.

iOS App Transport Security remains enabled; the app's API clients use HTTPS.
Camera access is requested for QR scanning; location is requested only while
marking employee attendance when required by the school.
