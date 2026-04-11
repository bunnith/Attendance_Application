import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/api/app_colors.dart';
import '../../core/models/models.dart';
import '../../core/providers/providers.dart';

// State provider for current week offset (0 = current week, -1 = last week, 1 = next week)
final weekOffsetProvider = StateProvider.autoDispose<int>((ref) => 0);

class SchedulePage extends ConsumerWidget {
  const SchedulePage({Key? key}) : super(key: key);

  String _getWeekStartDate(int offset) {
    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final targetWeek = monday.add(Duration(days: offset * 7));
    return DateFormat('yyyy-MM-dd').format(targetWeek);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weekOffset = ref.watch(weekOffsetProvider);
    final weekStart = _getWeekStartDate(weekOffset);
    final scheduleAsync = ref.watch(myScheduleProvider(weekStart));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        title: const Text('My Schedule', style: AppTextStyles.appBar),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.today, color: Colors.white),
            onPressed: () => ref.read(weekOffsetProvider.notifier).state = 0,
            tooltip: 'Go to Today',
          ),
        ],
      ),
      body: Column(
        children: [
          // Week navigation header
          _WeekNavigator(
            weekOffset: weekOffset,
            onPrevious: () =>
                ref.read(weekOffsetProvider.notifier).state = weekOffset - 1,
            onNext: () =>
                ref.read(weekOffsetProvider.notifier).state = weekOffset + 1,
            onToday: () => ref.read(weekOffsetProvider.notifier).state = 0,
          ),

          // Schedule content
          Expanded(
            child: scheduleAsync.when(
              data: (schedule) => _ScheduleContent(schedule: schedule),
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
                      onPressed: () =>
                          ref.invalidate(myScheduleProvider(weekStart)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekNavigator extends StatelessWidget {
  final int weekOffset;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

  const _WeekNavigator({
    required this.weekOffset,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  String _getWeekLabel() {
    if (weekOffset == 0) return 'This Week';
    if (weekOffset == -1) return 'Last Week';
    if (weekOffset == 1) return 'Next Week';

    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final targetWeek = monday.add(Duration(days: weekOffset * 7));
    return DateFormat('MMM d').format(targetWeek);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left),
            color: AppColors.primary,
          ),
          GestureDetector(
            onTap: weekOffset != 0 ? onToday : null,
            child: Column(
              children: [
                Text(
                  _getWeekLabel(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.darkGrey,
                  ),
                ),
                if (weekOffset != 0)
                  const Text(
                    'Tap to go to today',
                    style: TextStyle(fontSize: 11, color: AppColors.primary),
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }
}

class _ScheduleContent extends StatelessWidget {
  final MyScheduleResponse schedule;

  const _ScheduleContent({required this.schedule});

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        // Trigger refresh via provider invalidation handled in parent
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Schedule info card
            if (schedule.scheduleName != null)
              _ScheduleInfoCard(schedule: schedule),
            const SizedBox(height: 16),

            // Legend
            _Legend(),
            const SizedBox(height: 16),

            // Days list
            ...schedule.days.map((day) => _DayCard(day: day)),
          ],
        ),
      ),
    );
  }
}

class _ScheduleInfoCard extends StatelessWidget {
  final MyScheduleResponse schedule;

  const _ScheduleInfoCard({required this.schedule});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primary.withOpacity(0.8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_today, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Your Schedule',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            schedule.scheduleName ?? 'No Schedule Assigned',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${schedule.weekStart} - ${schedule.weekEnd}',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _legendItem(Colors.green, 'Work Day'),
        _legendItem(Colors.grey, 'Off'),
        _legendItem(Colors.orange, 'Holiday'),
      ],
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _DayCard extends StatelessWidget {
  final ScheduleDay day;

  const _DayCard({required this.day});

  Color get _accentColor {
    if (day.isWorkday) return Colors.green;
    if (day.isHoliday) return Colors.orange;
    return Colors.grey;
  }

  IconData get _icon {
    if (day.isWorkday) return Icons.work;
    if (day.isHoliday) return Icons.celebration;
    return Icons.weekend;
  }

  String get _statusLabel {
    if (day.isWorkday) return 'Work Day';
    if (day.isHoliday) return day.holidayName ?? 'Holiday';
    return 'Off';
  }

  bool get _isToday {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    return day.date == today;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border:
            _isToday ? Border.all(color: AppColors.primary, width: 2) : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            // Day indicator
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: _accentColor.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    day.dayName,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: _accentColor,
                    ),
                  ),
                  Text(
                    day.date.split('-').last, // Day number
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _accentColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),

            // Day details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        day.dayLabel,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppColors.darkGrey,
                        ),
                      ),
                      if (_isToday) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'TODAY',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _statusLabel,
                    style: TextStyle(
                      fontSize: 13,
                      color: _accentColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),

            // Time or icon
            if (day.isWorkday && day.startTime != null && day.endTime != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Text(
                      day.startTime!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                    const Text(
                      'to',
                      style: TextStyle(fontSize: 10, color: Colors.green),
                    ),
                    Text(
                      day.endTime!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                  ],
                ),
              )
            else
              Icon(_icon, color: _accentColor, size: 28),
          ],
        ),
      ),
    );
  }
}
