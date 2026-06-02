import 'package:flutter/material.dart';
import 'dart:async';
import '../models/borrowing_session_model.dart';

class ActiveRideCard extends StatefulWidget {
  final BorrowingSessionModel session;

  const ActiveRideCard({Key? key, required this.session}) : super(key: key);

  @override
  State<ActiveRideCard> createState() => _ActiveRideCardState();
}

class _ActiveRideCardState extends State<ActiveRideCard> {
  Timer? _timer;
  Duration _rideDuration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _updateDuration();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _updateDuration();
    });
  }

  void _updateDuration() {
    setState(() {
      _rideDuration = DateTime.now().difference(widget.session.startTime);
    });
  }

  String _formatDuration(Duration d) {
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(d.inHours)}:${pad(d.inMinutes.remainder(60))}:${pad(d.inSeconds.remainder(60))}';
  }

  String _getExpiryTime() {
    if (widget.session.qrCodeExpiresAt == null) return 'N/A';
    final remaining = widget.session.qrCodeExpiresAt!.difference(
      DateTime.now(),
    );
    if (remaining.isNegative) return 'Expired';
    return '${remaining.inMinutes}m ${remaining.inSeconds.remainder(60)}s';
  }

  @override
  Widget build(BuildContext context) {
    // Don't render if ride is already completed
    if (widget.session.status == 'ride_completed')
      return const SizedBox.shrink();

    final isParked = widget.session.isParked;
    final isQRGenerated = widget.session.status == 'qr_generated';
    // Choose gradient based on state
    final List<Color> gradientColors;
    if (isParked) {
      gradientColors = [const Color(0xFFE65100), const Color(0xFFFF8F00)];
    } else if (isQRGenerated) {
      gradientColors = [const Color(0xFFC62828), const Color(0xFFE53935)];
    } else {
      gradientColors = [const Color(0xFF1B5E20), const Color(0xFF2E7D32)];
    }

    final cardColor = gradientColors[0];

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: cardColor.withOpacity(0.35),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            // Decorative circle in top-right
            Positioned(
              top: -24,
              right: -24,
              child: Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.07),
                ),
              ),
            ),
            Positioned(
              bottom: -30,
              left: -20,
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.05),
                ),
              ),
            ),

            // Content
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Header ──────────────────────────────────────────
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          isParked
                              ? Icons.local_parking_rounded
                              : isQRGenerated
                              ? Icons.qr_code_rounded
                              : Icons.pedal_bike_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isParked
                                  ? 'Bike Parked'
                                  : isQRGenerated
                                  ? 'QR Code Ready'
                                  : 'Active Ride',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              widget.session.sessionType == 'short_term'
                                  ? 'Short-term borrowing'
                                  : 'Semestral borrowing',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withOpacity(0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Live indicator dot
                      if (!isQRGenerated)
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Colors.greenAccent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'LIVE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.white.withOpacity(0.9),
                                letterSpacing: 1,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),

                  const SizedBox(height: 18),
                  Divider(color: Colors.white.withOpacity(0.2), height: 1),
                  const SizedBox(height: 16),

                  // ── Stats ────────────────────────────────────────────
                  if (isQRGenerated) ...[
                    _statRow(
                      icon: Icons.timer_outlined,
                      label: 'Expires in',
                      value: _getExpiryTime(),
                    ),
                    const SizedBox(height: 10),
                    _statRow(
                      icon: Icons.info_outline_rounded,
                      label: 'Scan at docking station to start',
                      value: '',
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: _statBox(
                            icon: Icons.access_time_rounded,
                            label: 'Duration',
                            value: _formatDuration(_rideDuration),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _statBox(
                            icon: Icons.route_rounded,
                            label: 'Distance',
                            value:
                                '${widget.session.totalDistanceKm.toStringAsFixed(2)} km',
                          ),
                        ),
                      ],
                    ),
                    if (widget.session.destinationAddress != null) ...[
                      const SizedBox(height: 10),
                      _statRow(
                        icon: Icons.location_on_rounded,
                        label: 'Destination',
                        value: widget.session.destinationAddress!,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Colors.white.withOpacity(0.8), size: 14),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.white.withOpacity(0.75),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, color: Colors.white.withOpacity(0.8), size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withOpacity(0.75),
                ),
              ),
              if (value.isNotEmpty)
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
