import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../config/supabase_config.dart';
import '../../config/semestral_config.dart';
import 'short_term_return_screen.dart';

class ShortTermActiveRideScreen extends StatefulWidget {
  final String destination;
  final String bikeNumber;
  final int sessionId;
  final int selectedDurationMinutes;

  const ShortTermActiveRideScreen({
    Key? key,
    required this.destination,
    required this.bikeNumber,
    required this.sessionId,
    required this.selectedDurationMinutes,
  }) : super(key: key);

  @override
  State<ShortTermActiveRideScreen> createState() =>
      _ShortTermActiveRideScreenState();
}

class _ShortTermActiveRideScreenState extends State<ShortTermActiveRideScreen> {
  Timer? _uiUpdateTimer;
  Timer? _distanceTimer;
  DateTime? _startTime;
  double _distanceTraveled = 0.0;
  bool _isReturning = false;
  bool _isLoading = true;
  String? _userId;

  @override
  void initState() {
    super.initState();
    _loadSessionStartTime();
  }

  @override
  void dispose() {
    _uiUpdateTimer?.cancel();
    _distanceTimer?.cancel();
    super.dispose();
  }

  // ✅ Load the actual start time from database
  Future<void> _loadSessionStartTime() async {
    try {
      final response = await SupabaseConfig.client
          .from('borrowing_sessions')
          .select('start_time')
          .eq('id', widget.sessionId)
          .single();

      if (response['start_time'] != null) {
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        setState(() {
          _startTime = DateTime.parse(response['start_time']);
          _userId = authProvider.currentUser?.id;
          _isLoading = false;
        });
        _startUIUpdateTimer();
        _simulateDistanceTracking();
      }
    } catch (e) {
      print('Error loading session start time: $e');
      setState(() => _isLoading = false);
    }
  }

  // ✅ Update UI every second to recalculate elapsed time
  bool _overdueWritten = false;
  bool _terminatedWritten = false;

  void _startUIUpdateTimer() {
    _uiUpdateTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {});
        _checkOverdueTransition();
      }
    });
  }

  Future<void> _checkOverdueTransition() async {
    if (_startTime == null) return;
    final endTime = _getEndTime();

    final now = DateTime.now().toUtc();
    final isOverdue = now.isAfter(endTime);

    // Grace period: 1 hour real, 5 min test
    final gracePeriod = SemestralConfig.isTestMode
        ? const Duration(minutes: 5)
        : const Duration(hours: 1);
    final isTerminated = now.isAfter(endTime.add(gracePeriod));

    if (isOverdue && !_overdueWritten) {
      _overdueWritten = true;
      await SupabaseConfig.client
          .from('borrowing_sessions')
          .update({'status': 'overdue', 'is_overdue': true})
          .eq('id', widget.sessionId);
      await SupabaseConfig.client
          .from('short_term_borrowing_requests')
          .update({'status': 'overdue'})
          .eq('session_id', widget.sessionId);
    }

    if (isTerminated && !_terminatedWritten) {
      _terminatedWritten = true;
      await SupabaseConfig.client
          .from('borrowing_sessions')
          .update({'status': 'terminated'})
          .eq('id', widget.sessionId);
      await SupabaseConfig.client
          .from('short_term_borrowing_requests')
          .update({'status': 'terminated'})
          .eq('session_id', widget.sessionId);
    }
  }

  void _simulateDistanceTracking() {
    _distanceTimer = Timer.periodic(Duration(seconds: 30), (timer) {
      if (mounted && !_isReturning) {
        setState(() {
          _distanceTraveled += 0.01;
        });
      } else {
        timer.cancel();
      }
    });
  }

  // ✅ Calculate elapsed seconds from start time
  int _getElapsedSeconds() {
    if (_startTime == null) return 0;
    return DateTime.now().difference(_startTime!).inSeconds;
  }

  String _formatDuration(int seconds) {
    int hours = seconds ~/ 3600;
    int minutes = (seconds % 3600) ~/ 60;
    int secs = seconds % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  DateTime _getEndTime() {
    if (SemestralConfig.isTestMode && _startTime != null) {
      return _startTime!.toUtc().add(
        Duration(minutes: SemestralConfig.testCycleMinutes),
      );
    }
    final today = DateTime.now().toLocal();
    return DateTime(today.year, today.month, today.day, 17, 0, 0);
  }

  int _getRemainingMinutes() {
    final remaining = _getEndTime().difference(DateTime.now());
    return remaining.isNegative ? 0 : remaining.inMinutes;
  }

  bool _isOverdue() {
    return DateTime.now().isAfter(_getEndTime());
  }

  int _getOverdueMinutes() {
    if (!_isOverdue()) return 0;
    return DateTime.now().difference(_getEndTime()).inMinutes;
  }

  void _initiateReturn() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.assignment_return, color: AppTheme.greenLightColor),
            SizedBox(width: 12),
            Text('Return Bike?'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('You will need to:'),
            SizedBox(height: 12),
            _buildReturnStep('1', 'Complete face verification'),
            _buildReturnStep('2', 'Generate return QR code'),
            _buildReturnStep('3', 'Scan at docking station'),
            _buildReturnStep('4', 'Place bike in assigned slot'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _startReturnProcess();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.greenLightColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text('Start Return'),
          ),
        ],
      ),
    );
  }

  Widget _buildReturnStep(String number, String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: AppTheme.greenLightColor,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: TextStyle(
                  color: AppTheme.whiteColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  void _startReturnProcess() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ShortTermReturnScreen(
          sessionId: widget.sessionId,
          bikeNumber: widget.bikeNumber,
          userId: _userId ?? '',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // ✅ Show loading state while fetching start time
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        appBar: AppBar(
          backgroundColor: AppTheme.whiteColor,
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Text(
            'Active Ride',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
        ),
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.redColor),
        ),
      );
    }

    final elapsedSeconds = _getElapsedSeconds(); // ✅ Calculate real-time
    final remainingMinutes = _getRemainingMinutes();
    final isAlmostExpired = remainingMinutes <= 30 && remainingMinutes > 0;
    final isOverdueNow = _isOverdue();
    final overdueMinutes = _getOverdueMinutes();

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Please return the bike to end your ride'),
              backgroundColor: AppTheme.redColor,
            ),
          );
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.whiteColor,
        appBar: AppBar(
          backgroundColor: AppTheme.whiteColor,
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Text(
            'Active Ride',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
          actions: [
            Container(
              margin: EdgeInsets.only(right: 16),
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.greenLightColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: AppTheme.greenLightColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  SizedBox(width: 6),
                  Text(
                    'RIDING',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.greenLightColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Column(
            children: [
              // Ride Duration Card
              Container(
                padding: EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppTheme.redColor,
                      AppTheme.redColor.withOpacity(0.8),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.redColor.withOpacity(0.3),
                      blurRadius: 15,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Text(
                      'Ride Duration',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppTheme.whiteColor.withOpacity(0.8),
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      _formatDuration(
                        elapsedSeconds,
                      ), // ✅ Use calculated seconds
                      style: TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.whiteColor,
                        letterSpacing: 2,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      isOverdueNow
                          ? 'OVERDUE by $overdueMinutes min'
                          : SemestralConfig.isTestMode
                          ? '$remainingMinutes min remaining'
                          : 'Return before 5:00 PM · $remainingMinutes min left',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.whiteColor.withOpacity(0.8),
                        fontWeight: isOverdueNow
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 20),

              // Overdue Warning (if applicable)
              if (isOverdueNow)
                Container(
                  padding: EdgeInsets.all(12),
                  margin: EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.redColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.redColor, width: 2),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error, color: AppTheme.redColor, size: 24),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'OVERDUE!',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppTheme.redColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'You are $overdueMinutes minutes late. Please return bike immediately to avoid penalties!',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.redColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              // Time Warning (if applicable)
              if (isAlmostExpired && !isOverdueNow)
                Container(
                  padding: EdgeInsets.all(12),
                  margin: EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.orange),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning, color: Colors.orange),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Less than 30 minutes remaining. Please return soon!',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.orange.shade900,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Stats Grid
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      icon: Icons.route,
                      label: 'Distance',
                      value: '${_distanceTraveled.toStringAsFixed(2)} km',
                      color: AppTheme.greenLightColor,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      icon: Icons.pedal_bike,
                      label: 'Bike',
                      value: widget.bikeNumber,
                      color: AppTheme.redColor,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 24),

              // Destination Card
              Container(
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.darkColor.withOpacity(0.1),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.redColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.location_on,
                        color: AppTheme.redColor,
                        size: 28,
                      ),
                    ),
                    SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Destination',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.darkColor.withOpacity(0.6),
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            widget.destination,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.darkColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 24),

              // Safety Reminders
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.greenLightColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.shield, color: AppTheme.greenLightColor),
                        SizedBox(width: 8),
                        Text(
                          'Safety Reminders',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkColor,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 12),
                    _buildReminderItem('Follow campus traffic rules'),
                    _buildReminderItem('Stay within campus premises'),
                    _buildReminderItem('Report any bike issues immediately'),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: Container(
          padding: EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            boxShadow: [
              BoxShadow(
                color: AppTheme.darkColor.withOpacity(0.1),
                blurRadius: 10,
                offset: Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            child: ElevatedButton(
              onPressed: _isReturning ? null : _initiateReturn,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.greenLightColor,
                padding: EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.assignment_return),
                  SizedBox(width: 8),
                  Text(
                    'Return Bike',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.darkColor.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 32),
          SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
          SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.darkColor.withOpacity(0.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReminderItem(String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: AppTheme.greenLightColor, size: 16),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.darkColor.withOpacity(0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
