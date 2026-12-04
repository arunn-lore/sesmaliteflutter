import 'package:flutter_test/flutter_test.dart';
import 'package:sesmalite_flutter/models/app_module.dart';

void main() {
  test('module access follows server permissions', () {
    final attendance = appModules.singleWhere(
      (module) => module.id == 'attendance',
    );

    expect(attendance.isAllowed(['ATTENDANCE']), isTrue);
    expect(attendance.isAllowed(['lms']), isFalse);
  });

  test('common account modules remain available without a menu permission',
      () {
    final notifications = appModules.singleWhere(
      (module) => module.id == 'notifications',
    );

    expect(notifications.isAllowed(const []), isTrue);
  });
}
