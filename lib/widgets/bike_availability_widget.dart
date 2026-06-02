import 'package:flutter/material.dart';
import '../config/app_theme.dart';

// NEW
class CampusBikeStats {
  final String campus;
  final int available;
  final int inUse;
  final int maintenance;
  final int reserved;

  CampusBikeStats({
    required this.campus,
    required this.available,
    required this.inUse,
    required this.maintenance,
    required this.reserved,
  });

  int get total => available + inUse + maintenance + reserved;

  double get availabilityRatio => total > 0 ? available / total : 0;
}

class BikeAvailabilityWidget extends StatelessWidget {
  final int totalAvailable;
  final List<Map<String, dynamic>> bikes;
  final String? userCampus;

  const BikeAvailabilityWidget({
    Key? key,
    required this.totalAvailable,
    required this.bikes,
    this.userCampus,
  }) : super(key: key);

  static const _red = Color(0xFFA72608);
  static const _green = Color(0xFF74BB63);

  CampusBikeStats _getStats() {
    int available = 0, inUse = 0, maintenance = 0, reserved = 0;

    final filtered = userCampus != null
        ? bikes.where(
            (bike) =>
                (bike['campus'] as String? ?? '').toUpperCase() ==
                userCampus!.toUpperCase(),
          )
        : bikes;

    // NEW
    for (final bike in filtered) {
      final status = bike['status'] as String? ?? '';
      if (status == 'available') {
        available++;
      } else if (status == 'in_use') {
        inUse++;
      } else if (status == 'maintenance') {
        maintenance++;
      } else if (status == 'reserved') {
        reserved++;
      }
    }

    return CampusBikeStats(
      campus: userCampus ?? 'Unknown',
      available: available,
      inUse: inUse,
      maintenance: maintenance,
      reserved: reserved,
    );
  }

  @override
  Widget build(BuildContext context) {
    final stats = _getStats();

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _red, width: 2),
        boxShadow: [
          BoxShadow(
            color: _red.withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // ── Header ────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            decoration: BoxDecoration(
              color: _red.withOpacity(0.04),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _red,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.pedal_bike,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bike Availability',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkColor,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        '${stats.total} bike${stats.total != 1 ? 's' : ''} at your campus',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.darkColor.withOpacity(0.5),
                        ),
                      ),
                    ],
                  ),
                ),
                // Available pill
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: stats.available > 0 ? _green : _red,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: (stats.available > 0 ? _green : _red)
                            .withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle,
                        color: Colors.white,
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${stats.available} free',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Detail Card ───────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: _buildDetailCard(stats),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailCard(CampusBikeStats stats) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.darkColor.withOpacity(0.02),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: stats.available > 0
              ? _green.withOpacity(0.3)
              : _red.withOpacity(0.3),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          // Campus name bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: stats.available > 0
                  ? _green.withOpacity(0.08)
                  : _red.withOpacity(0.06),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.school_rounded,
                  color: stats.available > 0 ? _green : _red,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    stats.campus,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: stats.available > 0 ? _green : _red,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    stats.available > 0
                        ? '${stats.available} available'
                        : 'None available',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Stats
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildStatBox(
                        icon: Icons.pedal_bike_rounded,
                        label: 'Available',
                        value: stats.available,
                        color: _green,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildStatBox(
                        icon: Icons.directions_bike_rounded,
                        label: 'In Use',
                        value: stats.inUse,
                        color: _red,
                      ),
                    ),
                    const SizedBox(width: 10),
                    // NEW
                    Expanded(
                      child: _buildStatBox(
                        icon: Icons.build_rounded,
                        label: 'Maintenance',
                        value: stats.maintenance,
                        color: Colors.orange,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildStatBox(
                        icon: Icons.bookmark_rounded,
                        label: 'Reserved',
                        value: stats.reserved,
                        color: Colors.purple,
                      ),
                    ),
                  ],
                ),

                if (stats.total > 0) ...[
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Fleet Status',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor.withOpacity(0.5),
                        ),
                      ),
                      Text(
                        '${stats.available} of ${stats.total} free',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkColor.withOpacity(0.7),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 10,
                      child: Row(
                        children: [
                          if (stats.available > 0)
                            Expanded(
                              flex: stats.available,
                              child: Container(color: _green),
                            ),
                          if (stats.inUse > 0)
                            Expanded(
                              flex: stats.inUse,
                              child: Container(color: _red.withOpacity(0.7)),
                            ),
                          // NEW
                          if (stats.maintenance > 0)
                            Expanded(
                              flex: stats.maintenance,
                              child: Container(
                                color: Colors.orange.withOpacity(0.6),
                              ),
                            ),
                          if (stats.reserved > 0)
                            Expanded(
                              flex: stats.reserved,
                              child: Container(
                                color: Colors.purple.withOpacity(0.6),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _buildLegendDot(_green, 'Available'),
                      const SizedBox(width: 8),
                      _buildLegendDot(_red.withOpacity(0.7), 'In Use'),
                      const SizedBox(width: 8),
                      // NEW
                      _buildLegendDot(
                        Colors.orange.withOpacity(0.6),
                        'Maintenance',
                      ),
                      const SizedBox(width: 8),
                      _buildLegendDot(
                        Colors.purple.withOpacity(0.6),
                        'Reserved',
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatBox({
    required IconData icon,
    required String label,
    required int value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 6),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
              height: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 7,
              fontWeight: FontWeight.w600,
              color: AppTheme.darkColor.withOpacity(0.5),
              letterSpacing: 0.1,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: AppTheme.darkColor.withOpacity(0.5),
          ),
        ),
      ],
    );
  }
}
