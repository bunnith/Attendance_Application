import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api/app_colors.dart';
import '../core/providers/providers.dart';
import 'dashboard/emp_dash_home.dart';
import 'profile/emp_profile_page.dart';
import 'reports/reports_main_page.dart';
import 'leave/leave_main_page.dart';
import 'geo_punch/geo_punch_page.dart';
import 'overtime/overtime_page.dart';
import 'schedule/schedule_page.dart';
import 'history/history_page.dart';

enum DrawerSection {
  home,
  profile,
  geoPunch,
  leaves,
  reports,
  overtime,
  schedule,
  history
}

final drawerSectionProvider =
    StateProvider<DrawerSection>((ref) => DrawerSection.home);

class EmpMainPage extends ConsumerWidget {
  const EmpMainPage({Key? key}) : super(key: key);

  String _titleFor(DrawerSection s) {
    switch (s) {
      case DrawerSection.home:
        return 'Home';
      case DrawerSection.profile:
        return 'Profile';
      case DrawerSection.geoPunch:
        return 'Check In';
      case DrawerSection.leaves:
        return 'Leaves';
      case DrawerSection.reports:
        return 'Reports';
      case DrawerSection.overtime:
        return 'Overtime';
      case DrawerSection.schedule:
        return 'Schedule';
      case DrawerSection.history:
        return 'History';
    }
  }

  Widget _pageFor(DrawerSection s) {
    switch (s) {
      case DrawerSection.home:
        return const EmpDashHome();
      case DrawerSection.profile:
        return const EmpProfilePage();
      case DrawerSection.geoPunch:
        return const GeoPunchPage();
      case DrawerSection.leaves:
        return const LeaveMainPage();
      case DrawerSection.reports:
        return const ReportsMainPage();
      case DrawerSection.overtime:
        return const OvertimePage();
      case DrawerSection.schedule:
        return const SchedulePage();
      case DrawerSection.history:
        return const HistoryPage();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(drawerSectionProvider);
    final user = ref.watch(authProvider).user;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        title: Text(_titleFor(section), style: AppTextStyles.appBar),
        centerTitle: true,
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu, color: Colors.white),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        actions: [
          if (section == DrawerSection.home)
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: () {
                ref.invalidate(todayAttendanceProvider);
              },
            ),
        ],
      ),
      drawer: _buildDrawer(context, ref, user),
      body: _pageFor(section),
    );
  }

  Widget _buildDrawer(BuildContext context, WidgetRef ref, user) {
    final section = ref.watch(drawerSectionProvider);

    void navigate(DrawerSection s) {
      ref.read(drawerSectionProvider.notifier).state = s;
      Navigator.pop(context);
    }

    return Drawer(
      child: Column(
        children: [
          UserAccountsDrawerHeader(
            decoration: const BoxDecoration(color: AppColors.primary),
            accountName: Text(user?.name ?? '---',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            accountEmail: Text(user?.email ?? '---'),
            currentAccountPicture: CircleAvatar(
              backgroundColor: Colors.white,
              child: Text(
                user?.initials ?? 'E',
                style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 22),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _tile(context, Icons.home_outlined, 'Home', DrawerSection.home,
                    section, navigate),
                _tile(context, Icons.person_outline, 'Profile',
                    DrawerSection.profile, section, navigate),
                _tile(context, Icons.login_outlined, 'Check In',
                    DrawerSection.geoPunch, section, navigate),
                _tile(context, Icons.event_available_outlined, 'Leaves',
                    DrawerSection.leaves, section, navigate),
                _tile(context, Icons.bar_chart, 'Reports',
                    DrawerSection.reports, section, navigate),
                _tile(context, Icons.schedule, 'Overtime',
                    DrawerSection.overtime, section, navigate),
                _tile(context, Icons.calendar_today_outlined, 'Schedule',
                    DrawerSection.schedule, section, navigate),
                _tile(context, Icons.history, 'History', DrawerSection.history,
                    section, navigate),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.logout, color: Colors.red),
                  title: const Text('Log Out',
                      style: TextStyle(
                          color: Colors.red, fontWeight: FontWeight.w600)),
                  onTap: () => _confirmLogout(context, ref),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'v1.0.0 • ${user?.companyName ?? "Employee Portal"}',
              style: TextStyle(color: Colors.grey[400], fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    IconData icon,
    String title,
    DrawerSection target,
    DrawerSection current,
    void Function(DrawerSection) navigate, {
    Color? color,
  }) {
    final sel = current == target;
    final tileColor = color ?? AppColors.primary;
    return ListTile(
      leading: Icon(icon, color: sel ? tileColor : Colors.grey[600]),
      title: Text(title,
          style: TextStyle(
            color: sel ? tileColor : AppColors.darkGrey,
            fontWeight: sel ? FontWeight.bold : FontWeight.normal,
            fontSize: 15,
          )),
      selected: sel,
      selectedTileColor: tileColor.withOpacity(0.08),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      onTap: () => navigate(target),
    );
  }

  void _confirmLogout(BuildContext context, WidgetRef ref) {
    Navigator.pop(context);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Confirm Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () {
              Navigator.pop(context);
              ref.read(authProvider.notifier).logout();
            },
            child: const Text('Logout', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
