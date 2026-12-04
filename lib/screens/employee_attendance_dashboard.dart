import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';

class EmployeeAttendanceDashboard extends StatefulWidget {
  const EmployeeAttendanceDashboard({
    super.key,
    required this.session,
    required this.api,
  });

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<EmployeeAttendanceDashboard> createState() =>
      _EmployeeAttendanceDashboardState();
}

class _EmployeeAttendanceDashboardState
    extends State<EmployeeAttendanceDashboard> {
  List<Map<String, dynamic>> _today = const [];
  List<Map<String, dynamic>> _geofences = const [];
  Map<String, dynamic> _profile = const {};
  bool _loading = true;
  bool _busy = false;
  String? _attendanceError;
  String? _profileError;
  String? _geofenceError;
  String _locationLabel = 'Location not checked';

  @override
  void initState() {
    super.initState();
    unawaited(_loadDashboard());
    unawaited(_loadProfile());
    unawaited(_loadGeofences());
  }

  Future<void> _loadDashboard() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _attendanceError = null;
      });
    }
    try {
      final records = await widget.api.getEmployeeAttendanceForDate(
        session: widget.session,
        date: DateTime.now(),
      );
      if (!mounted) return;
      records.sort(
        (a, b) =>
            (_intField(a, 'slNo') ?? 0).compareTo(_intField(b, 'slNo') ?? 0),
      );
      setState(() => _today = records);
    } on SesmaliteApiException catch (error) {
      if (mounted) setState(() => _attendanceError = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadProfile() async {
    try {
      final data = await widget.api.getModuleData('profile', widget.session);
      if (!mounted) return;
      final profile = _firstMap(data);
      if (profile == null) {
        setState(() => _profileError = 'Employee profile is unavailable.');
      } else {
        setState(() {
          _profile = profile;
          _profileError = null;
        });
      }
    } on SesmaliteApiException catch (error) {
      if (mounted) setState(() => _profileError = error.message);
    }
  }

  Future<void> _loadGeofences() async {
    try {
      final locations = await widget.api.getAttendanceGeofences(widget.session);
      if (mounted) {
        setState(() {
          _geofences = locations;
          _geofenceError = null;
        });
      }
    } on SesmaliteApiException catch (error) {
      if (mounted) setState(() => _geofenceError = error.message);
    }
  }

  Future<void> _refresh() async {
    await Future.wait([_loadDashboard(), _loadProfile(), _loadGeofences()]);
  }

  List<Map<String, dynamic>> _matching(String status, String checkType) =>
      _today
          .where((record) {
            return _field(record, 'attendance_Status')?.toLowerCase() ==
                    status.toLowerCase() &&
                _field(record, 'check_type')?.toLowerCase() ==
                    checkType.toLowerCase();
          })
          .toList(growable: false);

  Map<String, dynamic>? _latest(String status, String checkType) {
    final matches = _matching(status, checkType);
    return matches.isEmpty ? null : matches.last;
  }

  Map<String, dynamic>? get _clockIn => _latest('1', 'checkIN');
  Map<String, dynamic>? get _clockOut => _latest('1', 'checkOUT');
  Map<String, dynamic>? get _lunchOut => _latest('2', 'checkOUT');
  Map<String, dynamic>? get _lunchIn => _latest('2', 'checkIN');

  Map<String, dynamic>? get _openOtherBreak {
    final outs = _matching('3', 'checkOUT');
    final ins = _matching('3', 'checkIN');
    if (outs.isEmpty) return null;
    final lastOut = outs.last;
    final outIndex = _intField(lastOut, 'slNo') ?? 0;
    final hasLaterIn = ins.any(
      (record) => (_intField(record, 'slNo') ?? 0) > outIndex,
    );
    return hasLaterIn ? null : lastOut;
  }

  Future<void> _clockAction() async {
    if (_clockIn != null && _clockOut != null) {
      _showMessage('Today’s attendance is already complete.');
      return;
    }
    await _beginAction(
      reasonType: 1,
      checkType: _clockIn == null ? 'checkIN' : 'checkOUT',
    );
  }

  Future<void> _lunchAction() async {
    if (_lunchOut != null && _lunchIn != null) {
      _showMessage('Today’s lunch break is already complete.');
      return;
    }
    await _beginAction(
      reasonType: 2,
      checkType: _lunchOut == null ? 'checkOUT' : 'checkIN',
    );
  }

  Future<void> _otherBreakAction() async {
    final openBreak = _openOtherBreak;
    if (openBreak != null) {
      await _beginAction(
        reasonType: 3,
        checkType: 'checkIN',
        reason: _field(openBreak, 'reason') ?? 'Others',
      );
      return;
    }

    final reason = await _askOtherReason();
    if (!mounted || reason == null) return;
    await _beginAction(reasonType: 3, checkType: 'checkOUT', reason: reason);
  }

  Future<String?> _askOtherReason() async {
    final controller = TextEditingController();
    String? error;
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Other break'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Enter a reason before starting this break.'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: 'Reason',
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isEmpty) {
                  setDialogState(() => error = 'Enter a reason.');
                } else {
                  Navigator.pop(context, value);
                }
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return reason;
  }

  Future<void> _beginAction({
    required int reasonType,
    required String checkType,
    String? reason,
  }) async {
    if (_profileError != null || _profile.isEmpty) {
      _showMessage(
        _profileError ?? 'Employee profile is still loading. Try again.',
      );
      return;
    }
    final branch = _field(_profile, 'branch')?.trim() ?? '';
    if (branch.isEmpty) {
      _showMessage('Your branch is missing from your employee profile.');
      return;
    }

    setState(() => _busy = true);
    try {
      final location = await _getActionLocation();
      final request = _attendanceRequest(
        branch: branch,
        checkType: checkType,
        reasonType: reasonType,
        reason: reason,
        location: location,
      );

      if (reasonType == 1) {
        final valid = await widget.api.validateEmployeeAttendanceCheckType(
          session: widget.session,
          request: request,
        );
        if (!valid) {
          throw const SesmaliteApiException(
            'Please complete the required attendance check-in first.',
          );
        }
      } else {
        final result = await widget.api.validateEmployeeBreak(
          session: widget.session,
          request: request,
        );
        final canProceed = _boolField(result, 'm_Item1');
        final sequenceValid = _boolField(result, 'm_Item2');
        if (!canProceed || !sequenceValid) {
          throw SesmaliteApiException(
            reasonType == 2 && canProceed && !sequenceValid
                ? 'Complete your lunch check-out before checking back in.'
                : reasonType == 3 && canProceed && !sequenceValid
                ? 'Complete your previous other break before starting another.'
                : 'The server could not validate this break. Please try again.',
          );
        }
      }

      final actionName = checkType == 'checkIN' ? 'check in' : 'check out';
      final activityName = switch (reasonType) {
        1 => 'attendance',
        2 => 'lunch break',
        _ => 'other break',
      };
      final withoutLocation = location.latitudeLongitude == null;
      final confirmed = await _confirmAction(
        actionName,
        activityName,
        withoutLocation,
      );
      if (!confirmed || !mounted) return;

      final response = await widget.api.submitEmployeeAttendance(
        session: widget.session,
        request: {
          ...request,
          'current_Lati_Longi': location.latitudeLongitude ?? 'null',
        },
      );
      final result = _mapField(response, 'm_Item1');
      if (result == null) {
        throw const SesmaliteApiException(
          'The server did not confirm the attendance update.',
        );
      }
      final resultType = _field(result, 'checkType') ?? checkType;
      final resultStatus = _field(result, 'attendance_Status') ?? activityName;
      final resultTime = _formatAttendanceTime(_field(result, 'checkTime'));
      final resultDate = _field(result, 'checkDate') ?? '';
      if (mounted) {
        await _showResult(resultType, resultStatus, resultTime, resultDate);
      }
      await _loadDashboard();
    } on _AttendanceCancelled {
      return;
    } on SesmaliteApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } on LocationServiceDisabledException {
      if (mounted) {
        _showMessage(
          'Location services are off. Enable Location Services and try again.',
        );
      }
    } on PermissionDeniedException {
      if (mounted) {
        _showMessage(
          'Location permission is needed to mark attendance at this location.',
        );
      }
    } on TimeoutException {
      if (mounted) {
        _showMessage('Could not get a location fix. Please try again.');
      }
    } catch (error) {
      if (mounted) _showMessage('Could not mark attendance: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<_AttendanceLocation> _getActionLocation() async {
    final required = await widget.api.isEmployeeAttendanceLocationRequired(
      widget.session,
    );
    if (!mounted) throw const _AttendanceCancelled();
    if (!required) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Mark without location?'),
          content: const Text(
            'Location is not required by your school. Continue without attaching your current location?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        throw const _AttendanceCancelled();
      }
      return const _AttendanceLocation();
    }

    if (!await Geolocator.isLocationServiceEnabled()) {
      if (!mounted) throw const _AttendanceCancelled();
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Location is off'),
          content: const Text(
            'Turn on Location Services to mark attendance at school premises.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Open Settings'),
            ),
          ],
        ),
      );
      if (openSettings == true) await Geolocator.openLocationSettings();
      throw const _AttendanceCancelled();
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      if (!mounted) throw const _AttendanceCancelled();
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Location permission needed'),
          content: const Text(
            'Allow location access in Settings to mark attendance at school premises.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Open Settings'),
            ),
          ],
        ),
      );
      if (openSettings == true) await Geolocator.openAppSettings();
      throw const _AttendanceCancelled();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      throw const PermissionDeniedException(
        'Location permission is unavailable.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 25),
      ),
    );
    if (position.accuracy > 50) {
      throw TimeoutException('Location accuracy is too low.');
    }
    final coordinates =
        '${position.latitude.toStringAsFixed(6)},'
        '${position.longitude.toStringAsFixed(6)}';
    final locationLabel = _geofenceName(position.latitude, position.longitude);
    final accepted = await widget.api.validateEmployeeAttendanceLocation(
      session: widget.session,
      request: _attendanceRequest(
        branch: _field(_profile, 'branch') ?? '',
        checkType: '',
        reasonType: null,
        reason: null,
        location: _AttendanceLocation(
          latitudeLongitude: coordinates,
          address: locationLabel,
        ),
      ),
    );
    if (!accepted) {
      throw const SesmaliteApiException(
        'Your current location is outside the permitted school premises.',
      );
    }
    if (mounted) setState(() => _locationLabel = locationLabel);
    return _AttendanceLocation(
      latitudeLongitude: coordinates,
      address: locationLabel,
    );
  }

  String _geofenceName(double latitude, double longitude) {
    for (final fence in _geofences) {
      final lat1 = _doubleField(fence, 'latitude1');
      final lat2 = _doubleField(fence, 'latitude2');
      final lng1 = _doubleField(fence, 'longitude1');
      final lng2 = _doubleField(fence, 'longitude2');
      if (lat1 == null || lat2 == null || lng1 == null || lng2 == null) {
        continue;
      }
      if (latitude >= _min(lat1, lat2) &&
          latitude <= _max(lat1, lat2) &&
          longitude >= _min(lng1, lng2) &&
          longitude <= _max(lng1, lng2)) {
        return _field(fence, 'location_name') ?? 'School premises';
      }
    }
    return 'Verified location';
  }

  Map<String, Object?> _attendanceRequest({
    required String branch,
    required String checkType,
    required int? reasonType,
    required String? reason,
    required _AttendanceLocation location,
  }) {
    return {
      'empID': widget.session.employeeId,
      'board': int.tryParse(_field(_profile, 'board') ?? '') ?? 1,
      'branch': branch,
      '_class': _field(_profile, 'class') ?? '1',
      'section': _field(_profile, 'section') ?? '',
      'current_Lati_Longi': location.latitudeLongitude,
      'checkType': checkType.isEmpty ? null : checkType,
      'attendance_Status': reasonType,
      'locationAddress': location.address,
      'otherReason': reason,
    };
  }

  Future<bool> _confirmAction(
    String action,
    String activity,
    bool withoutLocation,
  ) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Confirm $activity'),
            content: Text(
              'Are you sure you want to $action for $activity'
              '${withoutLocation ? ' without location' : ''}?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('No'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Yes'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _showResult(
    String checkType,
    String status,
    String time,
    String date,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(
          Icons.check_circle_outline_rounded,
          color: Color(0xFF21845D),
          size: 38,
        ),
        title: const Text('Attendance updated'),
        content: Text(
          'Your ${checkType == 'checkIN' ? 'check-in' : 'check-out'} '
          'for $status was marked at $time${date.isEmpty ? '' : ' on $date'}.',
          textAlign: TextAlign.center,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _today.isEmpty && _attendanceError == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_attendanceError != null && _today.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                color: AppTheme.muted,
                size: 40,
              ),
              const SizedBox(height: 12),
              Text(_attendanceError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _loadDashboard,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final clockedIn = _clockIn != null;
    final clockedOut = _clockOut != null;
    final lunchStarted = _lunchOut != null;
    final lunchFinished = _lunchIn != null;
    final openBreak = _openOtherBreak;
    final otherBreaks = _matching('3', 'checkOUT');

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 26),
        children: [
          _employeeHeader(),
          if (_busy) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
            const SizedBox(height: 5),
            const Text(
              'Validating and saving attendance…',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.muted, fontSize: 12),
            ),
          ],
          if (_attendanceError != null) ...[
            const SizedBox(height: 12),
            _InlineWarning(message: _attendanceError!),
          ],
          if (_geofenceError != null) ...[
            const SizedBox(height: 12),
            _InlineWarning(
              message:
                  'Could not load school location labels ($_geofenceError). The server will still validate attendance location.',
            ),
          ],
          const SizedBox(height: 15),
          _locationCard(),
          const SizedBox(height: 15),
          _clockCard(clockedIn, clockedOut),
          const SizedBox(height: 13),
          _breakCard(
            title: 'Lunch break',
            icon: Icons.restaurant_outlined,
            outTime: _lunchOut == null
                ? null
                : _formatAttendanceTime(_field(_lunchOut!, 'check_Time')),
            inTime: _lunchIn == null
                ? null
                : _formatAttendanceTime(_field(_lunchIn!, 'check_Time')),
            buttonLabel: lunchFinished
                ? 'Completed'
                : lunchStarted
                ? 'Resume lunch'
                : 'Start lunch',
            completed: lunchFinished,
            onPressed: () => _lunchAction(),
          ),
          const SizedBox(height: 13),
          _breakCard(
            title: 'Other breaks',
            icon: Icons.free_breakfast_outlined,
            outTime: openBreak == null
                ? null
                : _formatAttendanceTime(_field(openBreak, 'check_Time')),
            inTime: null,
            buttonLabel: openBreak == null ? 'Start break' : 'End break',
            completed: false,
            onPressed: () => _otherBreakAction(),
          ),
          if (otherBreaks.isNotEmpty) ...[
            const SizedBox(height: 10),
            _otherBreakHistory(otherBreaks),
          ],
          if (_profileError != null) ...[
            const SizedBox(height: 12),
            _InlineWarning(message: _profileError!),
          ],
        ],
      ),
    );
  }

  Widget _employeeHeader() {
    final name =
        _field(_profile, 'empName') ??
        _field(_profile, 'employeeName') ??
        widget.session.employeeId;
    final title = [
      _field(_profile, 'desg'),
      _field(_profile, 'department'),
    ].whereType<String>().where((value) => value.trim().isNotEmpty).join(' · ');
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF207FC1), Color(0xFF17659B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            backgroundColor: Colors.white,
            child: Icon(Icons.badge_outlined, color: AppTheme.primary),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (title.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFDCEFFA),
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 3),
                Text(
                  '${_field(_profile, 'branch') ?? widget.session.employeeId}'
                  ' · ${_formatHeaderDate(DateTime.now())}',
                  style: const TextStyle(
                    color: Color(0xFFE9F5FC),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          StreamBuilder<DateTime>(
            stream: Stream<DateTime>.periodic(
              const Duration(seconds: 1),
              (_) => DateTime.now(),
            ),
            initialData: DateTime.now(),
            builder: (context, snapshot) => Text(
              _formatClock(snapshot.data ?? DateTime.now()),
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _locationCard() => Card(
    child: ListTile(
      leading: const CircleAvatar(
        backgroundColor: Color(0xFFEAF3FB),
        child: Icon(Icons.location_on_outlined, color: AppTheme.primary),
      ),
      title: const Text(
        'Attendance location',
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
      subtitle: Text(
        _locationLabel,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        tooltip: 'Refresh location display',
        onPressed: _refreshLocationLabel,
        icon: const Icon(Icons.refresh_rounded),
      ),
    ),
  );

  Future<void> _refreshLocationLabel() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _showMessage('Location services are off.');
        return;
      }
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _showMessage('Location is checked only when you mark attendance.');
        return;
      }
      final location = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (mounted) {
        setState(
          () => _locationLabel = _geofenceName(
            location.latitude,
            location.longitude,
          ),
        );
      }
    } on Exception catch (error) {
      if (mounted) _showMessage('Could not refresh location: $error');
    }
  }

  Widget _clockCard(bool clockedIn, bool clockedOut) {
    final label = !clockedIn
        ? 'Clock in'
        : clockedOut
        ? 'Clocked out'
        : 'Clock out';
    final canMark = !clockedOut;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Daily attendance',
              style: TextStyle(
                color: AppTheme.ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _TimeValue(
                    label: 'Clock in',
                    value: _clockIn == null
                        ? '--:--'
                        : _formatAttendanceTime(
                            _field(_clockIn!, 'check_Time'),
                          ),
                  ),
                ),
                Expanded(
                  child: _TimeValue(
                    label: 'Clock out',
                    value: _clockOut == null
                        ? '--:--'
                        : _formatAttendanceTime(
                            _field(_clockOut!, 'check_Time'),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy || !canMark ? null : _clockAction,
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      clockedIn ? Icons.logout_rounded : Icons.login_rounded,
                    ),
              label: Text(_busy ? 'Please wait…' : label),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _breakCard({
    required String title,
    required IconData icon,
    required String? outTime,
    required String? inTime,
    required String buttonLabel,
    required bool completed,
    required VoidCallback onPressed,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 15),
        child: Column(
          children: [
            Row(
              children: [
                Icon(icon, color: AppTheme.primary),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (completed)
                  const Icon(
                    Icons.check_circle,
                    color: Color(0xFF21845D),
                    size: 19,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _TimeValue(label: 'Out', value: outTime ?? '--:--'),
                ),
                Expanded(
                  child: _TimeValue(label: 'In', value: inTime ?? '--:--'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _busy || completed ? null : onPressed,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(42),
              ),
              child: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }

  Widget _otherBreakHistory(List<Map<String, dynamic>> breaks) {
    final checkIns = _matching('3', 'checkIN');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Break history',
              style: TextStyle(
                color: AppTheme.ink,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            for (var index = 0; index < breaks.length; index++)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.free_breakfast_outlined,
                  color: AppTheme.muted,
                ),
                title: Text(_field(breaks[index], 'reason') ?? 'Other break'),
                subtitle: Text(
                  'Out ${_formatAttendanceTime(_field(breaks[index], 'check_Time'))}'
                  ' · In ${index < checkIns.length ? _formatAttendanceTime(_field(checkIns[index], 'check_Time')) : '--:--'}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TimeValue extends StatelessWidget {
  const _TimeValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
      const SizedBox(height: 3),
      Text(
        value,
        style: const TextStyle(
          color: AppTheme.ink,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _InlineWarning extends StatelessWidget {
  const _InlineWarning({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF3E8),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Text(
      message,
      style: const TextStyle(color: Color(0xFF77411F), fontSize: 12),
    ),
  );
}

class _AttendanceLocation {
  const _AttendanceLocation({this.latitudeLongitude, this.address});

  final String? latitudeLongitude;
  final String? address;
}

class _AttendanceCancelled implements Exception {
  const _AttendanceCancelled();
}

Map<String, dynamic>? _firstMap(Object? value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  if (value is List) {
    for (final child in value) {
      final map = _firstMap(child);
      if (map != null) return map;
    }
  }
  return null;
}

Map<String, dynamic>? _mapField(Map<String, dynamic> map, String field) {
  for (final entry in map.entries) {
    if (entry.key.toLowerCase() == field.toLowerCase() && entry.value is Map) {
      return Map<String, dynamic>.from(entry.value as Map);
    }
  }
  return null;
}

String? _field(Map<String, dynamic> map, String field) {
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

int? _intField(Map<String, dynamic> map, String field) =>
    int.tryParse(_field(map, field) ?? '');

double? _doubleField(Map<String, dynamic> map, String field) =>
    double.tryParse(_field(map, field) ?? '');

bool _boolField(Map<String, dynamic> map, String field) {
  final value = _field(map, field)?.toLowerCase();
  return value == 'true' || value == '1';
}

double _min(double first, double second) => first < second ? first : second;
double _max(double first, double second) => first > second ? first : second;

String _formatClock(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  return '$hour:${date.minute.toString().padLeft(2, '0')} '
      '${date.hour >= 12 ? 'PM' : 'AM'}';
}

String _formatHeaderDate(DateTime date) {
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${weekdays[date.weekday - 1]}, ${date.day} '
      '${months[date.month - 1]} ${date.year}';
}

String _formatAttendanceTime(String? raw) {
  if (raw == null || raw.isEmpty || raw.startsWith('00:00:00')) return '--:--';
  final parsed = DateTime.tryParse(raw);
  final time = parsed == null ? raw : '${parsed.hour}:${parsed.minute}';
  final parts = time.split(':');
  if (parts.length < 2) return raw;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return raw;
  final displayHour = hour % 12 == 0 ? 12 : hour % 12;
  return '$displayHour:${minute.toString().padLeft(2, '0')} '
      '${hour >= 12 ? 'PM' : 'AM'}';
}
