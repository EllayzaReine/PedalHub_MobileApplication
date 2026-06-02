// lib/dev/screens/dev_map_testing_screen.dart
//
// DEV-ONLY — remove from production builds.
// Gate with:  if (kDebugMode) Navigator.push(...)

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import '../models/test_location_record.dart';
import '../providers/dev_test_provider.dart';
import '../services/csv_export_service.dart';
import '../services/geodesic_service.dart';

class DevMapTestingScreen extends StatelessWidget {
  const DevMapTestingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    assert(kDebugMode, 'DevMapTestingScreen must not appear in release builds');
    return ChangeNotifierProvider(
      create: (_) => DevTestProvider(),
      child: const _DevMapTestingView(),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Root view — splits into map + bottom panel
// ─────────────────────────────────────────────────────────────
class _DevMapTestingView extends StatefulWidget {
  const _DevMapTestingView();

  @override
  State<_DevMapTestingView> createState() => _DevMapTestingViewState();
}

class _DevMapTestingViewState extends State<_DevMapTestingView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  GoogleMapController? _mapController;

  static const _kMapHeight = 0.45; // fraction of screen

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D1117),
      appBar: _buildAppBar(context),
      body: Column(
        children: [
          // ── Map ────────────────────────────────────────────
          SizedBox(
            height: MediaQuery.of(context).size.height * _kMapHeight,
            child: _MapLayer(onMapCreated: (c) => _mapController = c),
          ),
          // ── Controls ───────────────────────────────────────
          const _ControlsBar(),
          // ── Tabs: Stats | Trials ───────────────────────────
          TabBar(
            controller: _tabController,
            indicatorColor: const Color(0xFF00E5FF),
            labelColor: const Color(0xFF00E5FF),
            unselectedLabelColor: Colors.white38,
            tabs: const [
              Tab(text: '📊  STATS'),
              Tab(text: '📋  TRIALS'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [_StatsPanel(), _TrialsList()],
            ),
          ),
        ],
      ),
    );
  }

  AppBar _buildAppBar(BuildContext context) {
    final provider = context.read<DevTestProvider>();
    return AppBar(
      backgroundColor: const Color(0xFF161B22),
      title: const Row(
        children: [
          Icon(Icons.developer_mode, color: Color(0xFFFFD700), size: 18),
          SizedBox(width: 8),
          Text(
            'DEV: Map Testing',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
      actions: [
        // Export CSV
        IconButton(
          tooltip: 'Export CSV',
          icon: const Icon(Icons.download, color: Color(0xFF00E5FF)),
          onPressed: () {
            final records = provider.sortedByTrial;
            if (records.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('No data to export.')),
              );
              return;
            }
            CsvExportService.exportAndShare(records, provider.environment);
          },
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Google Maps layer
// ─────────────────────────────────────────────────────────────
class _MapLayer extends StatelessWidget {
  final void Function(GoogleMapController) onMapCreated;
  const _MapLayer({required this.onMapCreated});

  @override
  Widget build(BuildContext context) {
    return Consumer<DevTestProvider>(
      builder: (_, provider, __) {
        return GoogleMap(
          onMapCreated: onMapCreated,
          initialCameraPosition: CameraPosition(
            target: provider.initialCameraPosition,
            zoom: 17,
          ),
          markers: provider.markers,
          myLocationEnabled: true,
          myLocationButtonEnabled: true,
          mapType: MapType.hybrid,
          // Long-press to set reference point
          onLongPress: (latLng) {
            provider.setReferencePoint(latLng.latitude, latLng.longitude);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '📍 Reference set: '
                  '${latLng.latitude.toStringAsFixed(5)}, '
                  '${latLng.longitude.toStringAsFixed(5)}',
                ),
                backgroundColor: const Color(0xFF1565C0),
                duration: const Duration(seconds: 2),
              ),
            );
          },
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Controls Bar — environment picker + action buttons
// ─────────────────────────────────────────────────────────────
class _ControlsBar extends StatelessWidget {
  const _ControlsBar();

  static const _environments = [
    'open_sky',
    'light_obstruction',
    'dense_area',
    'indoor',
  ];

  static const _envLabels = {
    'open_sky': 'Open Sky (≤4s)',
    'light_obstruction': 'Light Obstr. (≤6s)',
    'dense_area': 'Dense Area (≤10s)',
    'indoor': 'Indoor (≤15s)',
  };

  @override
  Widget build(BuildContext context) {
    return Consumer<DevTestProvider>(
      builder: (_, provider, __) {
        return Container(
          color: const Color(0xFF161B22),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            children: [
              // Environment dropdown
              Row(
                children: [
                  const Icon(
                    Icons.wifi_tethering,
                    color: Color(0xFF00E5FF),
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: provider.environment,
                        dropdownColor: const Color(0xFF1C2128),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                        items: _environments.map((env) {
                          return DropdownMenuItem(
                            value: env,
                            child: Text(_envLabels[env] ?? env),
                          );
                        }).toList(),
                        onChanged: (v) {
                          if (v != null) provider.setEnvironment(v);
                        },
                      ),
                    ),
                  ),
                  // Bike ID field
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 70,
                    child: TextField(
                      decoration: const InputDecoration(
                        labelText: 'Bike ID',
                        labelStyle: TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                        ),
                        border: OutlineInputBorder(),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.white24),
                        ),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                      ),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      keyboardType: TextInputType.number,
                      controller: TextEditingController(
                        text: '${provider.bikeId}',
                      ),
                      onSubmitted: (v) {
                        final id = int.tryParse(v);
                        if (id != null) provider.setBikeId(id);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Action buttons
              Row(
                children: [
                  _ActionButton(
                    label: 'Start',
                    icon: Icons.play_arrow,
                    color: const Color(0xFF2EA043),
                    enabled: provider.status != TestStatus.running,
                    onTap: () => provider.startTest(),
                  ),
                  const SizedBox(width: 6),
                  _ActionButton(
                    label: 'Stop',
                    icon: Icons.stop,
                    color: const Color(0xFFDA3633),
                    enabled: provider.status == TestStatus.running,
                    onTap: () => provider.stopTest(),
                  ),
                  const SizedBox(width: 6),
                  _ActionButton(
                    label: 'Ref Point',
                    icon: Icons.location_on,
                    color: const Color(0xFF1565C0),
                    enabled: true,
                    onTap: () => _showRefDialog(context, provider),
                  ),
                  const SizedBox(width: 6),
                  _ActionButton(
                    label: 'Clear',
                    icon: Icons.delete_outline,
                    color: const Color(0xFF6E40C9),
                    enabled: provider.records.isNotEmpty,
                    onTap: () => _confirmClear(context, provider),
                  ),
                ],
              ),
              if (provider.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '⚠ ${provider.errorMessage}',
                    style: const TextStyle(
                      color: Color(0xFFFFA657),
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _showRefDialog(BuildContext context, DevTestProvider provider) {
    double? lat = provider.referenceLat;
    double? lon = provider.referenceLon;

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1C2128),
        title: const Text(
          'Set Reference Point',
          style: TextStyle(color: Colors.white),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Or long-press the map to set.\nEnter coordinates manually:',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 12),
            _CoordField(
              label: 'Latitude',
              initial: lat?.toString() ?? '',
              onChanged: (v) => lat = double.tryParse(v),
            ),
            const SizedBox(height: 8),
            _CoordField(
              label: 'Longitude',
              initial: lon?.toString() ?? '',
              onChanged: (v) => lon = double.tryParse(v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.white38),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1565C0),
            ),
            onPressed: () {
              if (lat != null && lon != null) {
                provider.setReferencePoint(lat!, lon!);
                Navigator.pop(context);
              }
            },
            child: const Text('Set'),
          ),
        ],
      ),
    );
  }

  void _confirmClear(BuildContext context, DevTestProvider provider) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1C2128),
        title: const Text(
          'Clear Test Data',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Delete all ${provider.records.length} records for '
          '"${provider.environment}"?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.white38),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDA3633),
            ),
            onPressed: () {
              provider.clearData();
              Navigator.pop(context);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Stats Panel
// ─────────────────────────────────────────────────────────────
class _StatsPanel extends StatelessWidget {
  const _StatsPanel();

  @override
  Widget build(BuildContext context) {
    return Consumer<DevTestProvider>(
      builder: (_, provider, __) {
        final stats = provider.stats;

        if (provider.records.isEmpty) {
          return const Center(
            child: Text(
              'No data yet.\nStart a test to collect GPS readings.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white38, fontSize: 13),
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Status pill
              _StatusPill(status: provider.status),
              const SizedBox(height: 16),

              // Stat cards grid
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.6,
                children: [
                  _StatCard(
                    label: 'Total Trials',
                    value: '${stats?.totalTrials ?? provider.records.length}',
                    icon: Icons.science,
                    color: const Color(0xFF1565C0),
                  ),
                  _StatCard(
                    label: 'Success Rate',
                    value: '${stats?.successRate.toStringAsFixed(1) ?? "–"}%',
                    icon: Icons.check_circle_outline,
                    color: const Color(0xFF2EA043),
                  ),
                  _StatCard(
                    label: 'GPS Fix Rate',
                    value: '${stats?.gpsFixRate.toStringAsFixed(1) ?? "–"}%',
                    icon: Icons.satellite_alt,
                    color: const Color(0xFF00E5FF),
                  ),

                  _StatCard(
                    label: 'Mean GPS Error',
                    value: stats != null
                        ? '${stats.meanError.toStringAsFixed(2)} m'
                        : '–',
                    icon: Icons.gps_fixed,
                    color: const Color(0xFFFFD700),
                  ),
                  _StatCard(
                    label: 'Std Dev Error',
                    value: stats != null
                        ? '${stats.stddevError.toStringAsFixed(2)} m'
                        : '–',
                    icon: Icons.show_chart,
                    color: const Color(0xFF6E40C9),
                  ),
                  _StatCard(
                    label: 'Avg GSM Delay',
                    value: stats != null
                        ? '${stats.avgDelay.toStringAsFixed(2)} s'
                        : '–',
                    icon: Icons.network_cell,
                    color: const Color(0xFFE36209),
                  ),
                  _StatCard(
                    label: 'Environment',
                    value: provider.environment.replaceAll('_', ' '),
                    icon: Icons.location_city,
                    color: const Color(0xFF388BFD),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Error trend mini-chart
              if (provider.records.length >= 2)
                _ErrorTrendChart(records: provider.sortedByTrial),

              const SizedBox(height: 16),

              // Reference point info
              if (provider.referenceLat != null)
                _InfoRow(
                  label: 'Reference',
                  value:
                      '${provider.referenceLat!.toStringAsFixed(5)}, '
                      '${provider.referenceLon!.toStringAsFixed(5)}',
                  icon: Icons.my_location,
                ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Trials List Tab
// ─────────────────────────────────────────────────────────────
class _TrialsList extends StatelessWidget {
  const _TrialsList();

  @override
  Widget build(BuildContext context) {
    return Consumer<DevTestProvider>(
      builder: (_, provider, __) {
        final records = provider.sortedByTrial.reversed.toList();
        if (records.isEmpty) {
          return const Center(
            child: Text(
              'No trials yet.',
              style: TextStyle(color: Colors.white38),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          itemCount: records.length,
          separatorBuilder: (_, __) =>
              const Divider(color: Colors.white10, height: 1),
          itemBuilder: (_, i) {
            final r = records[i];
            final trialNo = records.length - i;
            return _TrialTile(record: r, trialNumber: trialNo);
          },
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Micro-widgets
// ─────────────────────────────────────────────────────────────

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: enabled ? color : Colors.white12,
          padding: const EdgeInsets.symmetric(vertical: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        icon: Icon(icon, size: 15),
        label: Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
        onPressed: enabled ? onTap : null,
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 14),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: Colors.white38, fontSize: 10),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final TestStatus status;
  const _StatusPill({required this.status});

  @override
  Widget build(BuildContext context) {
    final label = switch (status) {
      TestStatus.idle => '⬤  IDLE',
      TestStatus.running => '⬤  LIVE',
      TestStatus.stopped => '⬤  STOPPED',
    };
    final color = switch (status) {
      TestStatus.idle => Colors.white38,
      TestStatus.running => const Color(0xFF2EA043),
      TestStatus.stopped => const Color(0xFFDA3633),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _InfoRow({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: Colors.white38, size: 14),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: const TextStyle(color: Colors.white38, fontSize: 12),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _TrialTile extends StatelessWidget {
  final TestLocationRecord record;
  final int trialNumber;

  const _TrialTile({required this.record, required this.trialNumber});

  @override
  Widget build(BuildContext context) {
    final passed = record.success ?? false;
    final statusColor = passed
        ? const Color(0xFF2EA043)
        : const Color(0xFFDA3633);

    final quality = GeodesicService.gpsQualityLabel(record); // ✅ MOVE HERE

    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: CircleAvatar(
        radius: 14,
        backgroundColor: statusColor.withOpacity(0.2),
        child: Text(
          '$trialNumber',
          style: TextStyle(
            color: statusColor,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      title: Row(
        children: [
          _MiniChip(
            label: 'Err: ${record.errorDistance?.toStringAsFixed(2) ?? "–"}m',
            color: const Color(0xFFFFD700),
          ),
          const SizedBox(width: 6),
          _MiniChip(
            label: 'Delay: ${record.delaySeconds?.toStringAsFixed(2) ?? "–"}s',
            color: const Color(0xFFE36209),
          ),
          const SizedBox(width: 6),
          _MiniChip(label: passed ? '✓ Pass' : '✗ Fail', color: statusColor),
          const SizedBox(width: 6),
          _MiniChip(
            label: quality.toUpperCase(),
            color: _qualityColor(quality),
          ),
        ],
      ),
      subtitle: Text(
        '${record.latitude.toStringAsFixed(5)}, '
        '${record.longitude.toStringAsFixed(5)}  •  '
        '${_fmt(record.createdAt)}',
        style: const TextStyle(color: Colors.white24, fontSize: 10),
      ),
    );
  }

  String _fmt(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}:'
      '${dt.second.toString().padLeft(2, '0')}';
}

Color _qualityColor(String q) {
  switch (q) {
    case "good":
      return const Color(0xFF2EA043); // green
    case "medium":
      return const Color(0xFFFFD700); // yellow
    case "weak":
      return const Color(0xFFE36209); // orange
    case "searching":
      return const Color(0xFF6E40C9); // purple
    case "dead_zone":
      return const Color(0xFFDA3633); // red
    default:
      return Colors.white38;
  }
}

class _MiniChip extends StatelessWidget {
  final String label;
  final Color color;
  const _MiniChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _CoordField extends StatelessWidget {
  final String label;
  final String initial;
  final void Function(String) onChanged;

  const _CoordField({
    required this.label,
    required this.initial,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: TextEditingController(text: initial),
      style: const TextStyle(color: Colors.white),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white38),
        enabledBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.white24),
        ),
        focusedBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Color(0xFF00E5FF)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      onChanged: onChanged,
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Error Trend Mini-Chart (Canvas-based, no external lib)
// ─────────────────────────────────────────────────────────────
class _ErrorTrendChart extends StatelessWidget {
  final List<TestLocationRecord> records;
  const _ErrorTrendChart({required this.records});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'GPS Error vs Trial',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 100,
          decoration: BoxDecoration(
            color: const Color(0xFF161B22),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white10),
          ),
          child: CustomPaint(
            painter: _ChartPainter(records: records),
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}

class _ChartPainter extends CustomPainter {
  final List<TestLocationRecord> records;
  _ChartPainter({required this.records});

  @override
  void paint(Canvas canvas, Size size) {
    final errors = records
        .where((r) => r.errorDistance != null)
        .map((r) => r.errorDistance!)
        .toList();
    if (errors.length < 2) return;

    final maxVal = errors.reduce((a, b) => a > b ? a : b);
    if (maxVal == 0) return;

    final linePaint = Paint()
      ..color = const Color(0xFFFFD700)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()..style = PaintingStyle.fill;

    final path = Path();
    const padding = 12.0;
    final w = size.width - padding * 2;
    final h = size.height - padding * 2;

    for (var i = 0; i < errors.length; i++) {
      final x = padding + (i / (errors.length - 1)) * w;
      final y = padding + h - (errors[i] / maxVal) * h;

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }

      // Dot coloured by pass/fail
      final passed =
          records.where((r) => r.errorDistance != null).toList()[i].success ??
          false;
      dotPaint.color = passed
          ? const Color(0xFF2EA043)
          : const Color(0xFFDA3633);
      canvas.drawCircle(Offset(x, y), 3, dotPaint);
    }

    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(_ChartPainter old) => old.records != records;
}
