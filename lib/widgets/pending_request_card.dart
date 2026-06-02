import 'package:flutter/material.dart';
import '../config/supabase_config.dart';
import '../screens/borrowing/short_term_review_screen.dart';

class PendingRequestCard extends StatelessWidget {
  final String userId;

  const PendingRequestCard({Key? key, required this.userId}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _fetchPendingOrApprovedRequest(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox.shrink();
        }
        if (snapshot.hasError || !snapshot.hasData || snapshot.data == null) {
          return const SizedBox.shrink();
        }

        final request = snapshot.data!;
        final status = request['status'] as String;
        if (status != 'pending' && status != 'approved') {
          return const SizedBox.shrink();
        }

        final isApproved = status == 'approved';
        final destination =
            request['destination_name'] as String? ?? 'No destination';
        final duration =
            request['selected_duration_minutes']?.toString() ?? '—';

        final List<Color> gradientColors = isApproved
            ? [const Color(0xFF1B5E20), const Color(0xFF388E3C)]
            : [const Color(0xFFE65100), const Color(0xFFF57C00)];

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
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
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                // Decorative blobs
                Positioned(
                  top: -20,
                  right: -20,
                  child: Container(
                    width: 90,
                    height: 90,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.08),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -25,
                  left: -15,
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.06),
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Header ────────────────────────────────────
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              isApproved
                                  ? Icons.check_circle_rounded
                                  : Icons.pending_rounded,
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
                                  isApproved
                                      ? 'Request Approved!'
                                      : 'Request Under Review',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isApproved
                                      ? 'Tap to complete face verification'
                                      : 'Waiting for SDO approval',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.white.withOpacity(0.85),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Status pill
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              isApproved ? 'APPROVED' : 'PENDING',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: isApproved
                                    ? Colors.greenAccent
                                    : Colors.amberAccent,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),
                      Divider(color: Colors.white.withOpacity(0.2), height: 1),
                      const SizedBox(height: 12),

                      // ── Trip details ──────────────────────────────
                      Row(
                        children: [
                          _tripDetail(
                            icon: Icons.location_on_rounded,
                            value: destination,
                            flex: 3,
                          ),
                          const SizedBox(width: 10),
                          _tripDetail(
                            icon: Icons.access_time_rounded,
                            value: '$duration min',
                            flex: 2,
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // ── CTA button ────────────────────────────────
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ShortTermReviewScreen(
                                  requestId: request['id'],
                                ),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: gradientColors[0],
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            isApproved ? 'Continue' : 'View Details',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _tripDetail({
    required IconData icon,
    required String value,
    required int flex,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, color: Colors.white.withOpacity(0.85), size: 14),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withOpacity(0.95),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> _fetchPendingOrApprovedRequest() async {
    try {
      final request = await SupabaseConfig.client
          .from('short_term_borrowing_requests')
          .select()
          .eq('user_id', userId)
          .inFilter('status', ['pending', 'approved'])
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (request == null) return null;

      if (request['status'] == 'approved') {
        final existingSession = await SupabaseConfig.client
            .from('borrowing_sessions')
            .select('id, status')
            .eq('user_id', userId)
            .eq('session_type', 'short_term')
            .gte('created_at', request['created_at'])
            .maybeSingle();

        if (existingSession != null) return null;
      }

      return request;
    } catch (e) {
      debugPrint('❌ Error fetching pending request: $e');
      return null;
    }
  }
}
