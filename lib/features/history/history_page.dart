import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/app_colors.dart';
import '../../core/models/models.dart';
import '../../core/providers/providers.dart';

class HistoryPage extends ConsumerWidget {
  const HistoryPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(attendanceHistoryProvider);

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(attendanceHistoryProvider),
      child: historyAsync.when(
        data: (result) {
          if (result.data.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history, size: 64, color: Colors.grey[300]),
                  const SizedBox(height: 12),
                  Text(
                    'No attendance history yet',
                    style: TextStyle(color: Colors.grey[500], fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your attendance records will appear here',
                    style: TextStyle(color: Colors.grey[400], fontSize: 13),
                  ),
                ],
              ),
            );
          }

          // Group records by month
          final groupedRecords = _groupByMonth(result.data);

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: groupedRecords.length,
            itemBuilder: (_, index) {
              final entry = groupedRecords.entries.elementAt(index);
              return _MonthSection(
                monthLabel: entry.key,
                records: entry.value,
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: AppColors.error),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  e.toString(),
                  style: const TextStyle(color: AppColors.error),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => ref.invalidate(attendanceHistoryProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Map<String, List<AttendanceRecord>> _groupByMonth(
      List<AttendanceRecord> records) {
    final Map<String, List<AttendanceRecord>> grouped = {};

    for (final record in records) {
      // Parse date and get month-year label
      final parts = record.date.split('-');
      if (parts.length >= 2) {
        final year = parts[0];
        final month = int.tryParse(parts[1]) ?? 1;
        final monthNames = [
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
          'December'
        ];
        final label = '${monthNames[month - 1]} $year';

        grouped.putIfAbsent(label, () => []);
        grouped[label]!.add(record);
      }
    }

    return grouped;
  }
}

class _MonthSection extends StatelessWidget {
  final String monthLabel;
  final List<AttendanceRecord> records;

  const _MonthSection({
    required this.monthLabel,
    required this.records,
  });

  @override
  Widget build(BuildContext context) {
    // Calculate summary
    final presentCount =
        records.where((r) => r.status?.toLowerCase() == 'present').length;
    final totalHours = records
        .where((r) => r.totalHours != null)
        .fold(0.0, (sum, r) => sum + r.totalHours!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Month header with summary
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                monthLabel,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: AppColors.primary,
                ),
              ),
              Row(
                children: [
                  _summaryChip(
                      Icons.check_circle, '$presentCount days', Colors.green),
                  const SizedBox(width: 8),
                  _summaryChip(Icons.access_time,
                      '${totalHours.toStringAsFixed(1)}h', AppColors.primary),
                ],
              ),
            ],
          ),
        ),

        // Records
        ...records.map((record) => _HistoryCard(record: record)),

        const SizedBox(height: 16),
      ],
    );
  }

  Widget _summaryChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final AttendanceRecord record;

  const _HistoryCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final status = record.status?.toLowerCase() ?? '';
    final isPresent = status == 'present';
    final isLate = status == 'late';
    final isAbsent = status == 'absent';

    Color statusColor = Colors.grey;
    if (isPresent) statusColor = Colors.green;
    if (isLate) statusColor = Colors.orange;
    if (isAbsent) statusColor = Colors.red;

    // Parse day from date
    final dateParts = record.date.split('-');
    final day = dateParts.length >= 3 ? dateParts[2] : '--';
    final dayOfWeek = _getDayOfWeek(record.date);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Date indicator
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  day,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
                Text(
                  dayOfWeek,
                  style: TextStyle(
                    fontSize: 10,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Time info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _timeBlock(
                        'In', record.checkInTime ?? '--:--', Colors.green),
                    const SizedBox(width: 16),
                    _timeBlock(
                        'Out', record.checkOutTime ?? '--:--', Colors.red),
                  ],
                ),
                if (record.method != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'via ${record.method}',
                    style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                  ),
                ],
              ],
            ),
          ),

          // Status & hours
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  record.status ?? 'Unknown',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
              if (record.totalHours != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${record.totalHours!.toStringAsFixed(1)}h',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _timeBlock(String label, String time, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 10, color: Colors.grey[500]),
        ),
        Text(
          time,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  String _getDayOfWeek(String date) {
    try {
      final parts = date.split('-');
      if (parts.length >= 3) {
        final dt = DateTime(
          int.parse(parts[0]),
          int.parse(parts[1]),
          int.parse(parts[2]),
        );
        const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        return days[dt.weekday - 1];
      }
    } catch (_) {}
    return '';
  }
}
