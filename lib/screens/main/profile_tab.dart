import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import '../profile/edit_profile_screen.dart';
import '../profile/report_history.dart';
import '../profile/ride_history_version2.dart';
import '../profile/help_support.dart';
import '../../screens/startup_screen.dart';
import '../dev_map_testing_screen.dart'; // adjust path if needed

class ProfileTab extends StatefulWidget {
  const ProfileTab({Key? key}) : super(key: key);

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  RealtimeChannel? _userChannel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final userId = SupabaseConfig.client.auth.currentUser?.id;
      if (userId != null) _subscribeToUserChanges(userId);
    });
  }

  @override
  void dispose() {
    _userChannel?.unsubscribe();
    super.dispose();
  }

  void _subscribeToUserChanges(String userId) {
    _userChannel = SupabaseConfig.client
        .channel('profile_tab_user_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'users',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: userId,
          ),
          callback: (_) {
            if (mounted) setState(() {});
          },
        )
        .subscribe();
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final user = authProvider.currentUser;

    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F4),
      body: CustomScrollView(
        slivers: [
          // ── Hero App Bar ───────────────────────────────────────────────
          SliverAppBar(
            expandedHeight: 260,
            pinned: true,
            backgroundColor: const Color(0xFFA72608),
            automaticallyImplyLeading: false,
            flexibleSpace: FlexibleSpaceBar(
              background: _buildHeroSection(user),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(0),
              child: Container(
                height: 24,
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F7F4),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(24),
                    topRight: Radius.circular(24),
                  ),
                ),
              ),
            ),
          ),

          // ── Body Content ───────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Edit Profile Button
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => EditProfileScreen()),
                      ),
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: const Text(
                        'Edit Profile',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFA72608),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // ── Personal Information ─────────────────────────────
                  _buildSectionLabel('Personal Information'),
                  const SizedBox(height: 12),
                  _buildInfoGroup([
                    _InfoItem(Icons.email_rounded, 'Email', user.email),
                    _InfoItem(
                      Icons.cake_rounded,
                      'Birthday',
                      user.birthday != null
                          ? '${user.birthday!.day}/${user.birthday!.month}/${user.birthday!.year}'
                          : 'Not set',
                    ),
                    _InfoItem(
                      Icons.person_rounded,
                      'Age',
                      user.age != null ? '${user.age} years old' : 'Not set',
                    ),
                    _InfoItem(
                      Icons.favorite_rounded,
                      'Civil Status',
                      user.civilStatus ?? 'Not set',
                    ),
                    if (user.userType == 'student')
                      _InfoItem(
                        Icons.school_rounded,
                        'Program',
                        user.program ?? 'Not set',
                      ),
                    if (user.userType == 'personnel') ...[
                      _InfoItem(
                        Icons.work_rounded,
                        'Field of Work',
                        user.fieldOfWork ?? 'Not set',
                      ),
                      _InfoItem(
                        Icons.work_history_rounded,
                        'Employment Start',
                        user.startDate != null
                            ? '${user.startDate!.day}/${user.startDate!.month}/${user.startDate!.year}'
                            : 'Not set',
                      ),
                    ],
                    _InfoItem(
                      Icons.location_on_rounded,
                      'Location',
                      user.locationAddress ?? 'Not set',
                    ),
                    _InfoItem(
                      Icons.location_city_rounded,
                      'Campus',
                      user.campus ?? 'Not set',
                    ),
                  ]),
                  const SizedBox(height: 12),

                  // ── Termination Record ───────────────────────────────
                  FutureBuilder<Map<String, dynamic>?>(
                    key: ValueKey('termination_${user.id}'),
                    future: SupabaseConfig.client
                        .from('users')
                        .select(
                          'termination_count, termination_status, rejection_count',
                        )
                        .eq('id', user.id)
                        .maybeSingle(),
                    builder: (context, snapshot) {
                      final count =
                          (snapshot.data?['termination_count'] as int?) ?? 0;
                      final status =
                          snapshot.data?['termination_status'] as String?;
                      final rejectionCount =
                          (snapshot.data?['rejection_count'] as int?) ?? 0;
                      if (count == 0 && rejectionCount == 0)
                        return const SizedBox.shrink();
                      final isPermanent = status == 'permanently_terminated';
                      final isSuspended = status == 'suspended_1_semester';

                      final color = isPermanent
                          ? Colors.red.shade700
                          : Colors.orange.shade700;
                      final bgColor = isPermanent
                          ? Colors.red.shade50
                          : Colors.orange.shade50;
                      final borderColor = isPermanent
                          ? Colors.red.shade300
                          : Colors.orange.shade300;

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor, width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: color.withOpacity(0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: color.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    isPermanent
                                        ? Icons.block_rounded
                                        : Icons.warning_amber_rounded,
                                    color: color,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isPermanent
                                            ? 'Permanently Banned'
                                            : 'Termination Record',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: color,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Termination count: $count of 2',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: color.withOpacity(0.85),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            // Progress bar showing 1/2 or 2/2
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: count / 2,
                                minHeight: 6,
                                backgroundColor: color.withOpacity(0.15),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  color,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              isPermanent
                                  ? 'Your bike borrowing privileges have been permanently revoked. '
                                        'Please contact the university administration.'
                                  : isSuspended
                                  ? 'You are currently suspended. You may apply again after your suspension ends.'
                                  : count == 1
                                  ? 'Warning: One more termination will result in a permanent ban.'
                                  : '',
                              style: TextStyle(
                                fontSize: 12,
                                color: color.withOpacity(0.9),
                                height: 1.5,
                              ),
                            ),

                            // ── Rejection Record ──────────────────
                            if (rejectionCount > 0) ...[
                              const SizedBox(height: 16),
                              const Divider(height: 1),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: Colors.red.shade700.withOpacity(
                                        0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      rejectionCount >= 2
                                          ? Icons.block_rounded
                                          : Icons.warning_amber_rounded,
                                      color: Colors.red.shade700,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          rejectionCount >= 2
                                              ? 'Permanently Banned (Rejections)'
                                              : 'Application Rejection Record',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.red.shade700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Rejection count: $rejectionCount of 2',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.red.shade700
                                                .withOpacity(0.85),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: rejectionCount / 2,
                                  minHeight: 6,
                                  backgroundColor: Colors.red.shade700
                                      .withOpacity(0.15),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.red.shade700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                rejectionCount >= 2
                                    ? 'You have been permanently banned from all bike borrowing due to 2 application rejections.'
                                    : '⚠️ Warning: 1 more rejection will result in a permanent ban from all bike borrowing.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.red.shade700.withOpacity(0.9),
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 28),

                  // ── Account Actions ──────────────────────────────────
                  _buildSectionLabel('Account'),
                  const SizedBox(height: 12),
                  _buildActionsGroup(context, authProvider),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Hero Section ──────────────────────────────────────────────────────────

  Widget _buildHeroSection(dynamic user) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF7F1205), Color(0xFFA72608)],
        ),
      ),
      child: Stack(
        children: [
          // Decorative circles
          Positioned(
            right: -40,
            top: -10,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.05),
              ),
            ),
          ),
          Positioned(
            left: -30,
            bottom: 30,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.05),
              ),
            ),
          ),
          // Content
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Avatar
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withOpacity(0.5),
                        width: 3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.25),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: CircleAvatar(
                      radius: 48,
                      backgroundColor: Colors.white,
                      backgroundImage: user.profilePicUrl != null
                          ? NetworkImage(user.profilePicUrl!)
                          : null,
                      child: user.profilePicUrl == null
                          ? Icon(
                              Icons.person_rounded,
                              size: 48,
                              color: const Color(0xFFA72608).withOpacity(0.6),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    user.fullName,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildHeroChip(
                        icon: user.userType == 'student'
                            ? Icons.school_rounded
                            : Icons.work_rounded,
                        label: user.userType == 'student' ? 'Student' : 'Staff',
                      ),
                      if (user.email.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        _buildHeroChip(
                          icon: Icons.alternate_email_rounded,
                          label: user.email.length > 22
                              ? '${user.email.substring(0, 22)}…'
                              : user.email,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroChip({required IconData icon, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ── Section Label ─────────────────────────────────────────────────────────

  Widget _buildSectionLabel(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: Color(0xFF9CA3AF),
        letterSpacing: 0.8,
      ),
    );
  }

  // ── Info Group ────────────────────────────────────────────────────────────

  Widget _buildInfoGroup(List<_InfoItem> items) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: List.generate(items.length, (i) {
          final item = items[i];
          final isLast = i == items.length - 1;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFFA72608).withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        item.icon,
                        color: const Color(0xFFA72608),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.label,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF9CA3AF),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.value,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF111827),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (!isLast)
                Divider(
                  height: 1,
                  indent: 68,
                  endIndent: 16,
                  color: Colors.grey.shade100,
                ),
            ],
          );
        }),
      ),
    );
  }

  // ── Actions Group ─────────────────────────────────────────────────────────

  Widget _buildActionsGroup(BuildContext context, AuthProvider authProvider) {
    final actions = [
      _ActionItem(
        icon: Icons.history_rounded,
        label: 'Borrowing History',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => RideHistoryScreen()),
        ),
      ),
      _ActionItem(
        icon: Icons.report_rounded,
        label: 'Report History',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ReportHistoryScreen()),
        ),
      ),
      _ActionItem(
        icon: Icons.help_outline_rounded,
        label: 'Help & Support',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => HelpSupportScreen()),
        ),
      ),
    ];

    return Column(
      children: [
        // Normal actions
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: List.generate(actions.length, (i) {
              final item = actions[i];
              final isLast = i == actions.length - 1;
              return Column(
                children: [
                  InkWell(
                    onTap: item.onTap,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: const Color(0xFFA72608).withOpacity(0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              item.icon,
                              color: const Color(0xFFA72608),
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              item.label,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF111827),
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: Colors.grey.shade400,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!isLast)
                    Divider(
                      height: 1,
                      indent: 68,
                      endIndent: 16,
                      color: Colors.grey.shade100,
                    ),
                ],
              );
            }),
          ),
        ),
        const SizedBox(height: 12),

        // ── DEV ONLY ────────────────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DevMapTestingScreen()),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.purple.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.developer_mode_rounded,
                      color: Colors.purple,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '[DEV] Map Testing',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.purple,
                          ),
                        ),
                        Text(
                          'GPS & GSM accuracy testing',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: Colors.grey.shade400,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Logout — separate destructive card
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  title: const Text(
                    'Log Out',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  content: const Text('Are you sure you want to log out?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFA72608),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('Log Out'),
                    ),
                  ],
                ),
              );

              if (confirm == true) {
                await authProvider.signOut();
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => StartupScreen()),
                  (route) => false,
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626).withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.logout_rounded,
                      color: Color(0xFFDC2626),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Text(
                      'Log Out',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: Colors.grey.shade400,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Data classes ──────────────────────────────────────────────────────────────

class _InfoItem {
  final IconData icon;
  final String label;
  final String value;
  const _InfoItem(this.icon, this.label, this.value);
}

class _ActionItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });
}
