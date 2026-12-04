import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/sesmalite_api.dart';
import '../data/session_store.dart';
import '../theme/app_theme.dart';

class IndentsScreen extends StatefulWidget {
  const IndentsScreen({super.key, required this.session, required this.api});

  final AppSession session;
  final SesmaliteApi api;

  @override
  State<IndentsScreen> createState() => _IndentsScreenState();
}

class _IndentsScreenState extends State<IndentsScreen> {
  static const _branches = {'1': 'MICO Layout', '2': 'Bilekahalli'};

  final _purpose = TextEditingController();
  final _remarks = TextEditingController();
  final _amount = TextEditingController();
  List<Map<String, dynamic>> _requests = const [];
  List<Map<String, dynamic>> _items = const [];
  Map<String, String> _categories = const {};
  Map<String, String> _departments = const {};
  Map<String, String> _attachment = const {};
  String _branchId = '1';
  String? _categoryId;
  String? _departmentId;
  String _requestType = 'Material request';
  String? _error;
  bool _loading = true;
  bool _loadingItems = false;
  bool _submitting = false;
  final Map<String, int> _quantities = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _purpose.dispose();
    _remarks.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait([
        widget.api.getIndentRequests(widget.session),
        widget.api.getIndentCategories(widget.session),
      ]);
      if (!mounted) return;
      final requests = values[0] as List<Map<String, dynamic>>;
      final categories = values[1] as Map<String, String>;
      setState(() {
        _requests = requests;
        _categories = categories;
        _categoryId = categories.isEmpty ? null : categories.keys.first;
        _loading = false;
      });
      if (_categoryId != null) await _loadDepartments();
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _loadDepartments() async {
    final categoryId = int.tryParse(_categoryId ?? '');
    final branchId = int.tryParse(_branchId);
    if (categoryId == null || branchId == null) return;
    setState(() {
      _departments = const {};
      _departmentId = null;
      _items = const [];
      _quantities.clear();
      _loadingItems = true;
      _error = null;
    });
    try {
      final departments = await widget.api.getIndentDepartments(
        session: widget.session,
        categoryId: categoryId,
        branchId: branchId,
      );
      if (!mounted) return;
      setState(() {
        _departments = departments;
        _departmentId = departments.isEmpty ? null : departments.keys.first;
        _loadingItems = false;
      });
      if (_departmentId != null) await _loadItems();
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loadingItems = false;
      });
    }
  }

  Future<void> _loadItems() async {
    final categoryId = int.tryParse(_categoryId ?? '');
    final departmentId = int.tryParse(_departmentId ?? '');
    if (categoryId == null || departmentId == null) return;
    setState(() {
      _loadingItems = true;
      _items = const [];
      _quantities.clear();
      _error = null;
    });
    try {
      final items = await widget.api.getIndentItems(
        session: widget.session,
        categoryId: categoryId,
        departmentId: departmentId,
      );
      if (!mounted) return;
      setState(() {
        _items = items;
        _loadingItems = false;
      });
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loadingItems = false;
      });
    }
  }

  Future<void> _pickAttachment() async {
    try {
      final file = await FilePicker.pickFile();
      if (file == null) return;
      final encoded = await base64.encoder.bind(file.readAsByteStream()).join();
      if (!mounted) return;
      setState(() => _attachment = {file.name: encoded});
    } on PlatformException catch (error) {
      if (mounted) {
        _showMessage(error.message ?? 'Could not open the file picker.');
      }
    } on SesmaliteApiException catch (error) {
      _showMessage(error.message);
    }
  }

  double get _totalAmount {
    var total = 0.0;
    for (final item in _items) {
      final id = _value(item, 'item_id');
      total += (_doubleValue(item, 'unitprice') ?? 0) * (_quantities[id] ?? 0);
    }
    return total;
  }

  int get _totalQuantity =>
      _quantities.values.fold(0, (sum, value) => sum + value);

  Future<void> _submit() async {
    final categoryId = int.tryParse(_categoryId ?? '');
    final departmentId = int.tryParse(_departmentId ?? '');
    final branchId = int.tryParse(_branchId);
    final purpose = _purpose.text.trim();
    final permissionRequest = _requestType == 'Permission / reimbursement';
    if (categoryId == null || departmentId == null || branchId == null) {
      _showMessage('Select a category and department.');
      return;
    }
    if (purpose.isEmpty) {
      _showMessage('Enter the request purpose.');
      return;
    }
    if (!permissionRequest && _totalQuantity == 0) {
      _showMessage('Add at least one item to the request.');
      return;
    }
    final estimate = permissionRequest
        ? (double.tryParse(_amount.text.trim()) ?? 0)
        : _totalAmount;
    if (permissionRequest && (_amount.text.trim().isEmpty || estimate <= 0)) {
      _showMessage('Enter a valid reimbursement amount.');
      return;
    }
    final branchName = _branches[_branchId]!;
    final departmentName = _departments[_departmentId]!;
    final categoryName = _categories[_categoryId]!;
    final request = <String, Object?>{
      'requestid': 0,
      'requestdate': '-',
      'requestname': '-',
      'categoryid': categoryId,
      'branch': {branchId: branchName},
      'department': {departmentId: departmentName},
      'category': {categoryId: categoryName},
      'deptid': departmentId,
      'branchid': branchId,
      'branchname': branchName,
      'purpose': purpose,
      'createdby': widget.session.employeeId,
      'status': 'Pending',
      'tot_estimate_amt': estimate,
      'remarks': _remarks.text.trim(),
      'attachments': _attachment.isEmpty ? '' : _attachment.keys.first,
      'base64Url': _attachment,
    };
    if (permissionRequest) {
    } else {
      request['tot_qty'] = _totalQuantity;
      request['ItemDTO'] = [
        for (final item in _items)
          if ((_quantities[_value(item, 'item_id')] ?? 0) > 0)
            {
              'item_id': _intValue(item, 'item_id') ?? 0,
              'itemname': _value(item, 'item_name'),
              'deptid': departmentId,
              'requestedqty': _quantities[_value(item, 'item_id')]!,
              'estimate_amt':
                  (_doubleValue(item, 'unitprice') ?? 0) *
                  _quantities[_value(item, 'item_id')]!,
              'item_status': 'Pending',
              'item_remarks': '-',
            },
      ];
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await widget.api.submitIndentRequest(
        session: widget.session,
        request: request,
      );
      if (result == null) {
        throw const SesmaliteApiException(
          'The server did not confirm the request submission.',
        );
      }
      if (!mounted) return;
      _purpose.clear();
      _remarks.clear();
      _amount.clear();
      setState(() {
        _attachment = const {};
        _quantities.clear();
        _submitting = false;
      });
      _showMessage('Request submitted.');
      await _load();
    } on SesmaliteApiException catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showMessage(error.message);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'My requests'),
              Tab(text: 'New request'),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ),
          Expanded(
            child: TabBarView(
              children: [_buildRequestHistory(), _buildRequestForm()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestHistory() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_requests.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            SizedBox(height: 130),
            Center(
              child: Text(
                'No requests found.',
                style: TextStyle(color: AppTheme.muted),
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: _requests.length,
        itemBuilder: (context, index) {
          final request = _requests[index];
          final status = _value(request, 'status');
          final category = _nestedValue(request, 'category');
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ExpansionTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(
                category.isEmpty
                    ? 'Request #${_value(request, 'requestid')}'
                    : category,
              ),
              subtitle: Text(
                '${_value(request, 'requestdate')}  ·  ${status.isEmpty ? 'Unknown' : status}',
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              children: [
                _historyRow('Purpose', _value(request, 'purpose')),
                _historyRow('Branch', _nestedValue(request, 'branch')),
                _historyRow('Department', _nestedValue(request, 'department')),
                _historyRow('Quantity', _value(request, 'tot_qty')),
                _historyRow('Estimate', _value(request, 'tot_estimate_amt')),
                if (_value(request, 'remarks').isNotEmpty)
                  _historyRow('Remarks', _value(request, 'remarks')),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _historyRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(top: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: const TextStyle(
              color: AppTheme.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(child: Text(value.isEmpty ? '-' : value)),
      ],
    ),
  );

  Widget _buildRequestForm() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        DropdownButtonFormField<String>(
          initialValue: _requestType,
          decoration: const InputDecoration(labelText: 'Request type'),
          items: const [
            DropdownMenuItem(
              value: 'Material request',
              child: Text('Material request'),
            ),
            DropdownMenuItem(
              value: 'Permission / reimbursement',
              child: Text('Permission / reimbursement'),
            ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _requestType = value);
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _branchId,
          decoration: const InputDecoration(labelText: 'Branch'),
          items: [
            for (final branch in _branches.entries)
              DropdownMenuItem(value: branch.key, child: Text(branch.value)),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _branchId = value);
              _loadDepartments();
            }
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _categories.containsKey(_categoryId)
              ? _categoryId
              : null,
          decoration: const InputDecoration(labelText: 'Category'),
          items: [
            for (final category in _categories.entries)
              DropdownMenuItem(
                value: category.key,
                child: Text(category.value),
              ),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _categoryId = value);
              _loadDepartments();
            }
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _departments.containsKey(_departmentId)
              ? _departmentId
              : null,
          decoration: const InputDecoration(labelText: 'Department'),
          items: [
            for (final department in _departments.entries)
              DropdownMenuItem(
                value: department.key,
                child: Text(department.value),
              ),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _departmentId = value);
              if (_requestType == 'Material request') _loadItems();
            }
          },
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _purpose,
          decoration: const InputDecoration(
            labelText: 'Purpose',
            alignLabelWithHint: true,
          ),
          minLines: 2,
          maxLines: 4,
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _remarks,
          decoration: const InputDecoration(
            labelText: 'Remarks (optional)',
            alignLabelWithHint: true,
          ),
          minLines: 2,
          maxLines: 4,
        ),
        if (_requestType == 'Permission / reimbursement') ...[
          const SizedBox(height: 10),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            decoration: const InputDecoration(
              labelText: 'Estimated amount',
              prefixText: '₹ ',
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _pickAttachment,
            icon: const Icon(Icons.attach_file),
            label: Text(
              _attachment.isEmpty
                  ? 'Attach supporting document'
                  : _attachment.keys.first,
            ),
          ),
        ] else ...[
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Available items',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              if (_loadingItems)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (!_loadingItems && _items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'No items are available for this category and department.',
                style: TextStyle(color: AppTheme.muted),
              ),
            ),
          for (final item in _items) _itemCard(item),
          if (_totalQuantity > 0)
            Card(
              child: ListTile(
                title: Text('$_totalQuantity item(s)'),
                subtitle: Text(
                  'Estimated total: ${_totalAmount.toStringAsFixed(2)}',
                ),
                leading: const Icon(Icons.shopping_cart_outlined),
              ),
            ),
        ],
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _submitting ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send_outlined),
          label: Text(_submitting ? 'Submitting...' : 'Submit request'),
        ),
      ],
    );
  }

  Widget _itemCard(Map<String, dynamic> item) {
    final id = _value(item, 'item_id');
    final quantity = _quantities[id] ?? 0;
    final unitPrice = _doubleValue(item, 'unitprice') ?? 0;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: ListTile(
        title: Text(_value(item, 'item_name')),
        subtitle: Text(
          'Unit price: ${unitPrice.toStringAsFixed(2)}'
          '${_value(item, 'remarks').isEmpty ? '' : '\n${_value(item, 'remarks')}'}',
        ),
        isThreeLine: _value(item, 'remarks').isNotEmpty,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Remove one',
              onPressed: quantity == 0
                  ? null
                  : () => setState(() => _quantities[id] = quantity - 1),
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text('$quantity'),
            IconButton(
              tooltip: 'Add one',
              onPressed: () => setState(() => _quantities[id] = quantity + 1),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
      ),
    );
  }
}

String _value(Map<String, dynamic> map, String key) {
  for (final entry in map.entries) {
    if (entry.key.toLowerCase() == key.toLowerCase()) {
      return entry.value?.toString() ?? '';
    }
  }
  return '';
}

int? _intValue(Map<String, dynamic> map, String key) =>
    int.tryParse(_value(map, key));

double? _doubleValue(Map<String, dynamic> map, String key) =>
    double.tryParse(_value(map, key));

String _nestedValue(Map<String, dynamic> map, String key) {
  Object? value;
  for (final entry in map.entries) {
    if (entry.key.toLowerCase() == key.toLowerCase()) {
      value = entry.value;
      break;
    }
  }
  if (value is Map) {
    return value.values.map((item) => item.toString()).join(', ');
  }
  return value?.toString() ?? '';
}
