import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/app_colors.dart';
import '../../core/models/models.dart';
import '../../core/providers/providers.dart';

class MonthlyReportsPage extends ConsumerWidget {
  const MonthlyReportsPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(attendanceHistoryProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        title: const Text('Attendance History', style: AppTextStyles.appBar),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: () => ref.invalidate(attendanceHistoryProvider),
          ),
        ],
      ),
      body: historyAsync.when(
        data: (result) {
          if (result.data.isEmpty) {
            return Center(
              child: Text('No attendance history yet.',
                  style: TextStyle(color: Colors.grey[500], fontSize: 15)),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: result.data.length,
            itemBuilder: (_, i) => _HistoryCard(record: result.data[i]),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(e.toString(),
                  style: const TextStyle(color: AppColors.error),
                  textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => ref.invalidate(attendanceHistoryProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final AttendanceRecord record;
  const _HistoryCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final isPresent = (record.status ?? '').toLowerCase() == 'present';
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
        ],
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(record.date,
              style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: AppColors.darkGrey)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isPresent
                  ? Colors.green.withOpacity(0.15)
                  : Colors.red.withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(record.status ?? '---',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isPresent ? Colors.green[700] : Colors.red[700])),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Check In',
                    style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                const SizedBox(height: 3),
                Text(record.checkInTime ?? '---',
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.darkGrey)),
              ])),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Check Out',
                    style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                const SizedBox(height: 3),
                Text(record.checkOutTime ?? '---',
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.darkGrey)),
              ])),
          Column(children: [
            Text('Hours',
                style: TextStyle(fontSize: 11, color: Colors.grey[500])),
            const SizedBox(height: 3),
            Text(record.totalHours != null ? '${record.totalHours}h' : '---',
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: AppColors.primary)),
          ]),
        ]),
        if (record.method != null) ...[
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerLeft,
              child: Text('via ${record.method}',
                  style: TextStyle(fontSize: 11, color: Colors.grey[500]))),
        ],
      ]),
    );
  }
}
