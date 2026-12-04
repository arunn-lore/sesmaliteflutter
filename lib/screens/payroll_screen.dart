import 'package:flutter/material.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';

class PayrollScreen extends StatefulWidget {
  const PayrollScreen({super.key, required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends State<PayrollScreen> {
  final _formKey = GlobalKey<FormState>();
  final _mobileController = TextEditingController();
  final _passwordController = TextEditingController();
  List<Map<String, dynamic>> _years = const [];
  List<Map<String, dynamic>> _slips = const [];
  Map<String, dynamic>? _selectedYear;
  bool _loading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _mobileController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final profile = await widget.api.getModuleData('profile', widget.session);
      final mobile = _mobileController.text.replaceAll(RegExp(r'\D'), '');
      final registeredMobiles = _profileMobiles(profile);
      if (registeredMobiles.isEmpty) {
        throw const SesmaliteApiException(
          'A registered mobile number could not be found in your employee profile.',
        );
      }
      if (!registeredMobiles.contains(mobile)) {
        throw const SesmaliteApiException(
          'Use a mobile number registered in your employee profile.',
        );
      }

      final payrollToken = await widget.api.signInToPayroll(
        session: widget.session,
        mobileNumber: mobile,
        password: _passwordController.text,
      );
      final years = await widget.api.getPayrollAccountingYears(
        session: widget.session,
        payrollToken: payrollToken,
      );
      final slips = await widget.api.getPayrollSalarySlips(
        session: widget.session,
        payrollToken: payrollToken,
      );
      if (years.isEmpty) {
        throw const SesmaliteApiException(
          'No payroll accounting years were found for this account.',
        );
      }
      if (!mounted) return;
      setState(() {
        _years = years;
        _slips = slips;
        _selectedYear = years.last;
      });
      _passwordController.clear();
    } on SesmaliteApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> _profileMobiles(Object? value) {
    final numbers = <String>{};
    void visit(Object? item) {
      if (item is Map) {
        for (final entry in item.entries) {
          final key = entry.key.toString().toLowerCase().replaceAll(
            RegExp('[^a-z0-9]'),
            '',
          );
          final isPhoneField =
              key.contains('phone') ||
              key.contains('mobile') ||
              key.contains('phnnumber') ||
              key.contains('contactno');
          if (isPhoneField && entry.value != null) {
            final number = entry.value.toString().replaceAll(RegExp(r'\D'), '');
            if (number.length == 10) numbers.add(number);
          }
          if (entry.value is Map || entry.value is List) visit(entry.value);
        }
      } else if (item is List) {
        for (final child in item) {
          visit(child);
        }
      }
    }

    visit(value);
    return numbers.toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    if (_years.isEmpty) return _buildLoginForm();
    final months = _monthsForSelectedYear();
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      children: [
        _PayrollSummaryCard(
          employeeId: widget.session.employeeId,
          year: _selectedYear,
          slips: months.where((entry) => entry.slip != null).length,
        ),
        const SizedBox(height: 17),
        DropdownButtonFormField<int>(
          initialValue: _intValue(_selectedYear, 'accountingYearId'),
          decoration: const InputDecoration(
            labelText: 'Accounting year',
            prefixIcon: Icon(Icons.calendar_month_outlined),
          ),
          items: [
            for (final year in _years)
              DropdownMenuItem(
                value: _intValue(year, 'accountingYearId'),
                child: Text(_stringValue(year, 'accountingYear') ?? 'Year'),
              ),
          ],
          onChanged: (id) {
            final year = _years
                .where((item) => _intValue(item, 'accountingYearId') == id)
                .firstOrNull;
            if (year != null) setState(() => _selectedYear = year);
          },
        ),
        const SizedBox(height: 17),
        const Text(
          'Monthly salary slips',
          style: TextStyle(
            color: AppTheme.ink,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        for (final entry in months)
          Card(
            margin: const EdgeInsets.only(bottom: 9),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: entry.slip == null
                    ? const Color(0xFFF0F2F4)
                    : const Color(0xFFE5F3EF),
                child: Icon(
                  entry.slip == null
                      ? Icons.description_outlined
                      : Icons.receipt_long_rounded,
                  color: entry.slip == null
                      ? AppTheme.muted
                      : const Color(0xFF2C8C77),
                ),
              ),
              title: Text(entry.label),
              subtitle: Text(
                entry.slip == null
                    ? 'No published slip'
                    : 'Published · Net ${_currency(_summaryNumber(entry.slip!, 'netSalary'))}',
              ),
              trailing: entry.slip == null
                  ? const Icon(Icons.lock_outline, color: AppTheme.muted)
                  : const Icon(Icons.chevron_right_rounded),
              onTap: entry.slip == null
                  ? null
                  : () => _showSlipDetails(context, entry.label, entry.slip!),
            ),
          ),
      ],
    );
  }

  Widget _buildLoginForm() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 44,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Payroll sign in',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      'Use the mobile number registered on your employee profile and your payroll password.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _mobileController,
                      keyboardType: TextInputType.phone,
                      maxLength: 10,
                      decoration: const InputDecoration(
                        labelText: 'Registered mobile number',
                        prefixIcon: Icon(Icons.phone_outlined),
                        counterText: '',
                      ),
                      validator: (value) {
                        final mobile =
                            value?.replaceAll(RegExp(r'\D'), '') ?? '';
                        return mobile.length == 10
                            ? null
                            : 'Enter a valid 10-digit mobile number';
                      },
                    ),
                    const SizedBox(height: 13),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Payroll password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) => value == null || value.isEmpty
                          ? 'Enter your payroll password'
                          : null,
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _errorMessage!,
                        style: const TextStyle(
                          color: AppTheme.coral,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _loading ? null : _signIn,
                      child: _loading
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Sign in to payroll'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<_PayrollMonth> _monthsForSelectedYear() {
    final yearId = _intValue(_selectedYear, 'accountingYearId');
    final rawYear = _stringValue(_selectedYear, 'accountingYear') ?? '';
    final yearMatch = RegExp(r'\d{4}').firstMatch(rawYear);
    final startYear = yearMatch == null
        ? null
        : int.tryParse(yearMatch.group(0)!);
    if (yearId == null || startYear == null) return const [];

    return List.generate(12, (index) {
      final month = ((index + 2) % 12) + 1;
      final actualYear = month >= 3 ? startYear : startYear + 1;
      final slip = _slips.where((item) {
        final summary = _summary(item);
        return _intValue(summary, 'accountingYearId') == yearId &&
            _intValue(summary, 'month') == month &&
            _stringValue(summary, 'salarySlipStatus')?.toLowerCase() ==
                'published';
      }).firstOrNull;
      return _PayrollMonth(
        label: '${_monthNames[month]} $actualYear',
        slip: slip,
      );
    });
  }

  void _showSlipDetails(
    BuildContext context,
    String month,
    Map<String, dynamic> slip,
  ) {
    final summary = _summary(slip);
    final earnings = _mapValue(slip, 'item2') ?? const <String, dynamic>{};
    final deductions = _mapValue(slip, 'item3') ?? const <String, dynamic>{};
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.85,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              Text(
                'Salary slip · $month',
                style: const TextStyle(
                  color: AppTheme.ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              _AmountRow(
                label: 'Gross salary',
                amount: _summaryNumber(slip, 'grossSalary'),
              ),
              _AmountRow(
                label: 'Total deductions',
                amount: _summaryNumber(slip, 'totalDeduction'),
              ),
              _AmountRow(
                label: 'Net salary',
                amount: _summaryNumber(slip, 'netSalary'),
                emphasize: true,
              ),
              const SizedBox(height: 16),
              _BreakdownSection(title: 'Earnings', values: earnings),
              const SizedBox(height: 10),
              _BreakdownSection(title: 'Deductions', values: deductions),
              const SizedBox(height: 14),
              Text(
                'Present days: ${_value(summary, 'totalPresentDays') ?? '—'}',
                style: const TextStyle(color: AppTheme.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _monthNames = [
  '',
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

Object? _value(Map<String, dynamic>? map, String key) {
  if (map == null) return null;
  for (final entry in map.entries) {
    if (entry.key.toLowerCase() == key.toLowerCase()) return entry.value;
  }
  return null;
}

String? _stringValue(Map<String, dynamic>? map, String key) {
  return _value(map, key)?.toString();
}

int? _intValue(Map<String, dynamic>? map, String key) =>
    int.tryParse(_stringValue(map, key) ?? '');

Map<String, dynamic>? _mapValue(Map<String, dynamic> map, String key) {
  final value = _value(map, key);
  return value is Map ? Map<String, dynamic>.from(value) : null;
}

Map<String, dynamic>? _summary(Map<String, dynamic> slip) =>
    _mapValue(slip, 'item1');

double _summaryNumber(Map<String, dynamic> slip, String key) {
  final value = _value(_summary(slip), key);
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

String _currency(double value) => '₹${value.toStringAsFixed(2)}';

class _PayrollMonth {
  const _PayrollMonth({required this.label, required this.slip});

  final String label;
  final Map<String, dynamic>? slip;
}

class _PayrollSummaryCard extends StatelessWidget {
  const _PayrollSummaryCard({
    required this.employeeId,
    required this.year,
    required this.slips,
  });

  final String employeeId;
  final Map<String, dynamic>? year;
  final int slips;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2C8C77), Color(0xFF216F60)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_rounded,
            color: Colors.white,
            size: 34,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  employeeId,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_stringValue(year, 'accountingYear') ?? ''} · $slips published slips',
                  style: const TextStyle(
                    color: Color(0xFFE2F4EF),
                    fontSize: 13,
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

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.amount,
    this.emphasize = false,
  });

  final String label;
  final double amount;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: emphasize ? AppTheme.ink : AppTheme.muted,
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
          ),
          Text(
            _currency(amount),
            style: TextStyle(
              color: emphasize ? AppTheme.primary : AppTheme.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _BreakdownSection extends StatelessWidget {
  const _BreakdownSection({required this.title, required this.values});

  final String title;
  final Map<String, dynamic> values;

  @override
  Widget build(BuildContext context) {
    final entries = values.entries.where((entry) => entry.value != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppTheme.ink,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        if (values.isEmpty)
          const Text(
            'No details available',
            style: TextStyle(color: AppTheme.muted),
          )
        else
          for (final entry in entries)
            _AmountRow(
              label: entry.key,
              amount: entry.value is num
                  ? (entry.value as num).toDouble()
                  : double.tryParse(entry.value.toString()) ?? 0,
            ),
      ],
    );
  }
}
