import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/api/app_colors.dart';
import '../../core/providers/providers.dart';

class EmpDashHome extends ConsumerWidget {
  const EmpDashHome({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final attendanceAsync = ref.watch(todayAttendanceProvider);
    final formattedDate =
        DateFormat('EEEE, d MMMM yyyy').format(DateTime.now());

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final exit = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('Confirm Exit'),
            content: const Text('Are you sure you want to exit?'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('No')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary),
                onPressed: () {
                  Navigator.pop(context, true);
                  SystemNavigator.pop();
                },
                child: const Text('Yes', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
        if (exit == true) SystemNavigator.pop();
      },
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(todayAttendanceProvider);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            children: [
              _buildHeader(user?.name, user?.companyName, formattedDate),
              const SizedBox(height: 16),
              attendanceAsync.when(
                data: (a) => _buildAttendanceRow(
                  inTime: a.inTime,
                  inTiming: a.inTimingLabel,
                  status: a.status,
                  outTime: a.outTime,
                  outTiming: a.outTimingLabel,
                ),
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(),
                ),
                error: (e, _) => _buildAttendanceRow(
                  inTime: '---',
                  inTiming: null,
                  status: '---',
                  outTime: '---',
                  outTiming: null,
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(String? name, String? subtitle, String date) {
    final initials = (name ?? 'E')
        .split(' ')
        .map((e) => e.isNotEmpty ? e[0] : '')
        .take(2)
        .join()
        .toUpperCase();
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.only(
            bottomLeft: Radius.circular(28), bottomRight: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 8,
                    offset: const Offset(0, 4))
              ],
            ),
            child: Center(
                child: Text(initials,
                    style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary))),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name ?? '---',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(subtitle ?? '---',
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.85), fontSize: 13)),
                const SizedBox(height: 2),
                Text(date,
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.75), fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceRow({
    required String inTime,
    String? inTiming,
    required String status,
    required String outTime,
    String? outTiming,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _infoCard(
            label: 'IN',
            value: inTime,
            accent: AppColors.success,
            timing: inTiming,
            timingColor: _getInTimingColor(inTiming),
          ),
          const SizedBox(width: 12),
          _infoCard(
            label: 'Status',
            value: status,
            accent: AppColors.primary,
          ),
          const SizedBox(width: 12),
          _infoCard(
            label: 'OUT',
            value: outTime,
            accent: AppColors.error,
            timing: outTiming,
            timingColor: _getOutTimingColor(outTiming),
          ),
        ],
      ),
    );
  }

  /// Get color for check-in timing badge
  Color? _getInTimingColor(String? timing) {
    switch (timing) {
      case 'Early':
        return Colors.green;
      case 'On Time':
        return Colors.blue;
      case 'Late':
        return Colors.red;
      default:
        return null;
    }
  }

  /// Get color for check-out timing badge
  Color? _getOutTimingColor(String? timing) {
    switch (timing) {
      case 'Early':
        return Colors.orange;
      case 'Over':
        return Colors.purple;
      default:
        return null;
    }
  }

  Widget _infoCard({
    required String label,
    required String value,
    required Color accent,
    String? timing,
    Color? timingColor,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.07),
                blurRadius: 8,
                offset: const Offset(0, 3))
          ],
        ),
        child: Column(
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[600],
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(value,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.bold, color: accent),
                textAlign: TextAlign.center),
            // Show timing badge if available
            if (timing != null && timingColor != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: timingColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  timing,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: timingColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
