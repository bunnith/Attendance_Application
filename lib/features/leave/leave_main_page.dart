import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/api/app_colors.dart';
import '../../core/models/models.dart';
import '../../core/providers/providers.dart';
import '../../core/services/employee_service.dart';

// ── Leave Main ──
class LeaveMainPage extends StatelessWidget {
  const LeaveMainPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        title: const Text('Leave Management', style: AppTextStyles.appBar),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _card(context,
                title: 'LEAVE APPLICATION',
                subtitle: 'Apply for a new leave',
                icon: Icons.event_available,
                color: AppColors.primary,
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const LeaveRequestPage()))),
            const SizedBox(height: 20),
            _card(context,
                title: 'LEAVE DETAILS',
                subtitle: 'View approved and pending leaves',
                icon: Icons.history,
                color: AppColors.primaryLight,
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const LeavesHistoryPage()))),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext ctx,
      {required String title,
      required String subtitle,
      required IconData icon,
      required Color color,
      required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4))
            ]),
        child: Row(children: [
          Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16)),
              child: Icon(icon, color: color, size: 34)),
          const SizedBox(width: 20),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: color)),
                const SizedBox(height: 4),
                Text(subtitle,
                    style: TextStyle(fontSize: 13, color: Colors.grey[600]))
              ])),
          Icon(Icons.arrow_forward_ios, color: Colors.grey[400], size: 18),
        ]),
      ),
    );
  }
}

// ── Leave Request Form ──
class LeaveRequestPage extends ConsumerStatefulWidget {
  const LeaveRequestPage({Key? key}) : super(key: key);
  @override
  ConsumerState<LeaveRequestPage> createState() => _LeaveRequestPageState();
}

class _LeaveRequestPageState extends ConsumerState<LeaveRequestPage> {
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  String _selectedType = '';
  final _reasonCtrl = TextEditingController();
  bool _isSubmitting = false;
  final _types = ['', 'annual', 'sick', 'emergency', 'unpaid'];
  final _typeLabels = {
    'annual': 'Annual Leave',
    'sick': 'Sick Leave',
    'emergency': 'Emergency Leave',
    'unpaid': 'Unpaid Leave'
  };

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _selectedType.isNotEmpty && _reasonCtrl.text.trim().isNotEmpty;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);
    try {
      final service = ref.read(employeeServiceProvider);
      await service.submitLeave(
        type: _selectedType,
        startDate: DateFormat('yyyy-MM-dd').format(_fromDate),
        endDate: DateFormat('yyyy-MM-dd').format(_toDate),
        reason: _reasonCtrl.text.trim(),
      );
      if (mounted) {
        showDialog(
            context: context,
            builder: (_) => AlertDialog(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  content:
                      const Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_circle,
                        color: AppColors.success, size: 60),
                    SizedBox(height: 12),
                    Text('Request Submitted!',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () {
                          Navigator.pop(context);
                          Navigator.pop(context);
                          ref.invalidate(leavesProvider);
                        },
                        child: const Text('OK'))
                  ],
                ));
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString()), backgroundColor: AppColors.error));
    }
    if (mounted) setState(() => _isSubmitting = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
          backgroundColor: AppColors.primary,
          title: const Text('Leave Request', style: AppTextStyles.appBar),
          centerTitle: true,
          leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.pop(context))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.07),
                    blurRadius: 12,
                    offset: const Offset(0, 4))
              ]),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Leave Request Form',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            const Text('From Date',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 6),
            _dateTile(_fromDate, () async {
              final d = await showDatePicker(
                  context: context,
                  initialDate: _fromDate,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365)));
              if (d != null) setState(() => _fromDate = d);
            }),
            const SizedBox(height: 16),
            const Text('To Date',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 6),
            _dateTile(_toDate, () async {
              final d = await showDatePicker(
                  context: context,
                  initialDate: _toDate,
                  firstDate: _fromDate,
                  lastDate: DateTime.now().add(const Duration(days: 365)));
              if (d != null) setState(() => _toDate = d);
            }),
            const SizedBox(height: 16),
            const Text('Leave Type',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
                value: _selectedType,
                decoration: _inputDec(),
                hint: const Text('Select leave type'),
                items: _types
                    .map((t) => DropdownMenuItem(
                        value: t,
                        child: Text(
                            t.isEmpty ? 'Select...' : _typeLabels[t] ?? t)))
                    .toList(),
                onChanged: (v) => setState(() => _selectedType = v ?? '')),
            const SizedBox(height: 16),
            const Text('Reason',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 6),
            TextFormField(
                controller: _reasonCtrl,
                maxLines: 3,
                onChanged: (_) => setState(() {}),
                decoration:
                    _inputDec().copyWith(hintText: 'Enter your reason...')),
            const SizedBox(height: 28),
            SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor:
                          _canSubmit ? AppColors.primary : Colors.grey,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14))),
                  onPressed: (_canSubmit && !_isSubmitting) ? _submit : null,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Text('Submit Request',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.white)),
                )),
          ]),
        ),
      ),
    );
  }

  Widget _dateTile(DateTime date, VoidCallback onTap) => GestureDetector(
      onTap: onTap,
      child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey[300]!)),
          child: Row(children: [
            const Icon(Icons.calendar_today,
                size: 18, color: AppColors.primary),
            const SizedBox(width: 10),
            Text(DateFormat('dd MMM yyyy').format(date),
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w500))
          ])));

  InputDecoration _inputDec() => InputDecoration(
      filled: true,
      fillColor: Colors.grey[50],
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[300]!)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[300]!)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12));
}

// ── Leave History ──
class LeavesHistoryPage extends ConsumerStatefulWidget {
  const LeavesHistoryPage({Key? key}) : super(key: key);
  @override
  ConsumerState<LeavesHistoryPage> createState() => _LeavesHistoryPageState();
}

class _LeavesHistoryPageState extends ConsumerState<LeavesHistoryPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final leavesAsync = ref.watch(leavesProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
          backgroundColor: AppColors.primary,
          title: const Text('Leave Details', style: AppTextStyles.appBar),
          centerTitle: true,
          leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.pop(context)),
          actions: [
            IconButton(
                icon: const Icon(Icons.refresh, color: Colors.white),
                onPressed: () => ref.invalidate(leavesProvider))
          ],
          bottom: TabBar(
              controller: _tabs,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white60,
              indicatorColor: Colors.white,
              tabs: const [Tab(text: 'Approved'), Tab(text: 'Pending')])),
      body: leavesAsync.when(
        data: (result) {
          final approved =
              result.data.where((l) => l.status == 'approved').toList();
          final pending =
              result.data.where((l) => l.status != 'approved').toList();
          return TabBarView(controller: _tabs, children: [
            _LeaveList(items: approved, ref: ref),
            _LeaveList(items: pending, ref: ref),
          ]);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(e.toString(),
              style: const TextStyle(color: AppColors.error),
              textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ElevatedButton(
              onPressed: () => ref.invalidate(leavesProvider),
              child: const Text('Retry'))
        ])),
      ),
    );
  }
}

class _LeaveList extends StatelessWidget {
  final List<LeaveRequest> items;
  final WidgetRef ref;
  const _LeaveList({required this.items, required this.ref});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty)
      return Center(
          child: Text('No leaves to display.',
              style: TextStyle(color: Colors.grey[500])));
    return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        itemBuilder: (_, i) => _LeaveCard(item: items[i], ref: ref));
  }
}

class _LeaveCard extends StatelessWidget {
  final LeaveRequest item;
  final WidgetRef ref;
  const _LeaveCard({required this.item, required this.ref});

  Color get _statusColor {
    switch (item.status) {
      case 'approved':
        return Colors.green;
      case 'pending':
        return Colors.orange;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 8,
                offset: const Offset(0, 3))
          ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(item.type.toUpperCase(),
              style: const TextStyle(
                  color: Colors.blue,
                  fontWeight: FontWeight.bold,
                  fontSize: 16)),
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                  color: _statusColor, borderRadius: BorderRadius.circular(12)),
              child: Text(item.status.toUpperCase(),
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12)))
        ]),
        const SizedBox(height: 8),
        Text('${item.startDate}  –  ${item.endDate}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        if (item.reason != null) ...[
          const SizedBox(height: 4),
          Text(item.reason!,
              style: TextStyle(color: Colors.grey[700], fontSize: 13))
        ],
        if (item.status == 'pending') ...[
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  onPressed: () async {
                    try {
                      await ref
                          .read(employeeServiceProvider)
                          .cancelLeave(item.id);
                      ref.invalidate(leavesProvider);
                    } catch (e) {
                      if (context.mounted)
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(e.toString()),
                            backgroundColor: AppColors.error));
                    }
                  },
                  child: const Text('Cancel',
                      style: TextStyle(color: Colors.red))))
        ],
      ]),
    );
  }
}
