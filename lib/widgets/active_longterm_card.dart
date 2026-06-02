import 'package:flutter/material.dart';
import 'package:pedalhub/config/supabase_config.dart';
import '../models/borrowing_session_model.dart';
import '../screens/semestral/active_longterm_ride_screen.dart';

class ActiveSemestralCard extends StatelessWidget {
  final BorrowingSessionModel session;

  const ActiveSemestralCard({Key? key, required this.session})
    : super(key: key);

  bool get _isReturnedTerminated => session.status == 'returned_terminated';
  bool get _isTerminated =>
      session.status == 'terminated' ||
      session.status == 'for_termination' ||
      session.status == 'forwarded_discipline' ||
      session.status == 'forwarded_hrmo' ||
      session.status == 'missing_bike';
  bool get _isOverdue => session.status == 'overdue';
  @override
  Widget build(BuildContext context) {
    // Fully done — don't render
    if (session.status == 'ride_completed' || session.status == 'completed') {
      return const SizedBox.shrink();
    }

    final daysSinceStart = DateTime.now().difference(session.startTime).inDays;
    final isParked = session.isParked;

    // Gradient based on status
    final List<Color> gradientColors;
    if (_isReturnedTerminated) {
      gradientColors = [const Color(0xFF1C1917), const Color(0xFF292524)];
    } else if (_isTerminated) {
      gradientColors = [const Color(0xFF450A0A), const Color(0xFF7F1D1D)];
    } else if (_isOverdue) {
      gradientColors = [const Color(0xFF7F1D1D), const Color(0xFFDC2626)];
    } else {
      gradientColors = [const Color(0xFFA72608), const Color(0xFFD32F0F)];
    }

    // Status label + icon
    final String statusLabel;
    final Color statusDotColor;
    final IconData statusIcon;

    if (_isReturnedTerminated) {
      statusLabel = 'RETURNED';
      statusDotColor = Colors.grey;
      statusIcon = Icons.check_circle_outline_rounded;
    } else if (session.status == 'missing_bike') {
      statusLabel = 'MISSING';
      statusDotColor = Colors.red.shade200;
      statusIcon = Icons.search_off_rounded;
    } else if (session.status == 'forwarded_discipline') {
      statusLabel = 'FORWARDED';
      statusDotColor = Colors.orange.shade200;
      statusIcon = Icons.gavel_rounded;
    } else if (_isTerminated) {
      statusLabel = 'TERMINATED';
      statusDotColor = Colors.red.shade200;
      statusIcon = Icons.block_rounded;
    } else if (_isOverdue) {
      statusLabel = 'OVERDUE';
      statusDotColor = Colors.orange;
      statusIcon = Icons.warning_amber_rounded;
    } else if (isParked) {
      statusLabel = 'PARKED';
      statusDotColor = Colors.orange;
      statusIcon = Icons.local_parking_rounded;
    } else {
      statusLabel = 'ACTIVE';
      statusDotColor = Colors.greenAccent;
      statusIcon = Icons.directions_bike_rounded;
    }

    // Action hint text
    final String actionHint;
    if (_isReturnedTerminated) {
      actionHint = 'Proceed to Discipline/HRMO to resolve liability';
    } else if (session.status == 'missing_bike') {
      actionHint = 'Bike flagged as missing — report to Discipline Office';
    } else if (session.status == 'forwarded_discipline') {
      actionHint = 'Case forwarded — proceed to Discipline Office';
    } else if (_isTerminated) {
      actionHint = 'Return bike immediately — account flagged';
    } else if (_isOverdue) {
      actionHint = 'Return bike to GSO immediately';
    } else if (isParked) {
      actionHint = 'Tap to unlock your parked bike';
    } else {
      actionHint = 'Tap to park or view ride details';
    }

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ActiveLongTermRideScreen(
              sessionId: session.id,
              bikeNumber: session.bikeNumber ?? 'Loading...',
              applicationId: session.applicationId ?? 0,
              userId: SupabaseConfig.client.auth.currentUser!.id,
            ),
          ),
        );
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: gradientColors[0].withOpacity(0.35),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              Positioned(
                top: -30,
                right: -20,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.07),
                  ),
                ),
              ),
              Positioned(
                bottom: -25,
                left: -15,
                child: Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.05),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Header ─────────────────────────────────────────
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            statusIcon,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Semestral Bike',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _isReturnedTerminated
                                      ? Colors.white.withOpacity(0.15)
                                      : _isTerminated || _isOverdue
                                      ? Colors.red.withOpacity(0.3)
                                      : isParked
                                      ? Colors.orange.withOpacity(0.85)
                                      : Colors.white.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (!_isReturnedTerminated &&
                                        !_isTerminated)
                                      Container(
                                        width: 6,
                                        height: 6,
                                        margin: const EdgeInsets.only(right: 5),
                                        decoration: BoxDecoration(
                                          color: statusDotColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    Text(
                                      statusLabel,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: _isReturnedTerminated
                                            ? Colors.white70
                                            : _isTerminated
                                            ? Colors.red.shade200
                                            : _isOverdue
                                            ? Colors.orange.shade200
                                            : isParked
                                            ? Colors.white
                                            : Colors.greenAccent,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // ── Bike number panel ──────────────────────────────
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.25),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'YOUR BIKE',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white.withOpacity(0.7),
                                  letterSpacing: 1,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                session.bikeNumber ?? 'Bike #${session.bikeId}',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Icon(
                            Icons.pedal_bike_rounded,
                            color: Colors.white.withOpacity(0.35),
                            size: 42,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // ── Stats row ──────────────────────────────────────
                    Row(
                      children: [
                        Expanded(
                          child: _statBox(
                            icon: Icons.calendar_today_rounded,
                            label: 'Days Active',
                            value: '$daysSinceStart',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _statBox(
                            icon: Icons.schedule_rounded,
                            label: 'Return By',
                            value: _isReturnedTerminated || _isTerminated
                                ? 'Overdue'
                                : '5:00 PM',
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // ── Action hint ────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isReturnedTerminated
                                ? Icons.account_balance_rounded
                                : _isTerminated
                                ? Icons.warning_amber_rounded
                                : _isOverdue
                                ? Icons.assignment_return_rounded
                                : isParked
                                ? Icons.lock_open_rounded
                                : Icons.local_parking_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              actionHint,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withOpacity(0.9),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: Colors.white.withOpacity(0.7),
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statBox({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.white.withOpacity(0.8), size: 18),
          const SizedBox(height: 5),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Colors.white.withOpacity(0.75),
            ),
          ),
        ],
      ),
    );
  }
}
