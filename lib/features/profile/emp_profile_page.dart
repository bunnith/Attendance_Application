import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/app_colors.dart';
import '../../core/models/models.dart';
import '../../core/providers/providers.dart';
import '../../core/services/auto_attendance_service.dart';
import '../../core/services/battery_aware_service.dart';
import 'edit_profile_page.dart';

class EmpProfilePage extends ConsumerWidget {
  const EmpProfilePage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    if (user == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return _ProfileBody(user: user);
  }
}

class _ProfileBody extends ConsumerWidget {
  final AppUser user;
  const _ProfileBody({required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SingleChildScrollView(
      child: Column(
        children: [
          // ── Header ──
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(30),
                bottomRight: Radius.circular(30),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(20, 32, 20, 36),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 48,
                  backgroundColor: Colors.white,
                  backgroundImage:
                      user.profilePhoto != null && user.profilePhoto!.isNotEmpty
                          ? NetworkImage(user.profilePhoto!)
                          : null,
                  child: user.profilePhoto == null || user.profilePhoto!.isEmpty
                      ? Text(
                          user.initials,
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                Text(
                  user.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  user.role.toUpperCase(),
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  user.email,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.75),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Info Section ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _infoRow(Icons.business, 'Company', user.companyName),
                  _divider(),
                  _infoRow(
                      Icons.group_outlined, 'Department', user.departmentName),
                  _divider(),
                  _infoRow(Icons.phone_outlined, 'Phone', user.phone ?? '---'),
                  _divider(),
                  _infoRow(Icons.badge_outlined, 'Role', user.role),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // ── Contact Buttons ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _contactButton(Icons.phone, Colors.blue, 'Call', () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Calling ${user.phone}...')),
                  );
                }),
                _contactButton(
                    Icons.email_outlined, Colors.grey.shade600, 'Email', () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Emailing ${user.email}...')),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // ── Edit Profile Button ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _actionButton(
              label: 'Edit Profile',
              icon: Icons.edit_outlined,
              color: AppColors.primary,
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => EditProfilePage(user: user),
                  ),
                );
                ref.read(authProvider.notifier).refreshUser();
              },
            ),
          ),
          const SizedBox(height: 20),

          // ── Auto Attendance Settings ──
          if (user.canUseAutoGeofence) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _AutoAttendanceCard(user: user),
            ),
            const SizedBox(height: 20),
          ],

          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary, size: 20),
          const SizedBox(width: 14),
          Text(label,
              style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 13,
                  fontWeight: FontWeight.w500)),
          const Spacer(),
          Text(value,
              style: const TextStyle(
                  color: AppColors.darkGrey,
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _divider() => Divider(height: 1, indent: 50, color: Colors.grey[200]);

  Widget _contactButton(
      IconData icon, Color color, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(children: [
        Container(
          width: 54,
          height: 54,
          decoration:
              BoxDecoration(shape: BoxShape.circle, color: color, boxShadow: [
            BoxShadow(
                color: color.withOpacity(0.3),
                blurRadius: 8,
                offset: const Offset(0, 4))
          ]),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
        const SizedBox(height: 6),
        Text(label,
            style: const TextStyle(fontSize: 12, color: AppColors.darkGrey)),
      ]),
    );
  }

  Widget _actionButton(
      {required String label,
      required IconData icon,
      required Color color,
      required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [color, color.withOpacity(0.75)]),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: color.withOpacity(0.3),
                blurRadius: 8,
                offset: const Offset(0, 4))
          ],
        ),
        child:
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600)),
          Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 18)),
        ]),
      ),
    );
  }
}

/// Card widget for Auto Attendance settings
class _AutoAttendanceCard extends StatefulWidget {
  final AppUser user;
  const _AutoAttendanceCard({required this.user});

  @override
  State<_AutoAttendanceCard> createState() => _AutoAttendanceCardState();
}

class _AutoAttendanceCardState extends State<_AutoAttendanceCard> {
  late bool _isEnabled;
  bool _isLoading = false;
  AutoAttendanceStatus? _status;

  @override
  void initState() {
    super.initState();
    _isEnabled = AutoAttendanceService.instance.isEnabled ||
        AutoAttendanceService.instance.isPausedForBattery;

    // Listen to status changes
    AutoAttendanceService.instance.onStatusChange.listen((status) {
      if (mounted) {
        setState(() {
          _status = status;
          _isEnabled = status.isActive || status.isPausedForBattery;
        });
      }
    });
  }

  Future<void> _toggleAutoAttendance() async {
    setState(() => _isLoading = true);

    try {
      await AutoAttendanceService.instance.toggle(widget.user);
      setState(() {
        _isEnabled = AutoAttendanceService.instance.isEnabled ||
            AutoAttendanceService.instance.isPausedForBattery;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final batteryService = BatteryAwareService.instance;
    final isPaused = AutoAttendanceService.instance.isPausedForBattery;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.location_on_outlined,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Auto Attendance',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.darkGrey,
                        ),
                      ),
                      Text(
                        'Check in/out automatically at office',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isLoading)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Switch(
                    value: _isEnabled,
                    onChanged: (_) => _toggleAutoAttendance(),
                    activeColor: AppColors.primary,
                  ),
              ],
            ),
          ),

          // Status info
          if (_isEnabled) ...[
            Divider(height: 1, color: Colors.grey[200]),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Status row
                  _statusRow(
                    'Status',
                    isPaused ? 'Paused (low battery)' : 'Active',
                    isPaused ? Colors.orange : Colors.green,
                  ),
                  const SizedBox(height: 8),

                  // Battery row
                  _statusRow(
                    'Battery',
                    '${batteryService.batteryLevel}% (${batteryService.currentPowerMode.name})',
                    _getBatteryColor(batteryService.batteryLevel),
                  ),
                  const SizedBox(height: 8),

                  // Locations row
                  _statusRow(
                    'Locations',
                    '${_status?.locationsCount ?? 0} office(s) monitored',
                    Colors.blue,
                  ),
                ],
              ),
            ),

            // Info message
            if (isPaused)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.battery_alert, color: Colors.orange, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Auto attendance will resume when battery is charged above 15%',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.orange[800],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],

          // Permission info when disabled
          if (!_isEnabled)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                'Enable to automatically check in when you arrive at office and check out when you leave.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statusRow(String label, String value, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: Colors.grey[600],
          ),
        ),
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.darkGrey,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Color _getBatteryColor(int level) {
    if (level > 50) return Colors.green;
    if (level > 20) return Colors.orange;
    return Colors.red;
  }
}
