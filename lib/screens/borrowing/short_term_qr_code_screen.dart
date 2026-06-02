import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import 'short_term_active_ride_screen.dart';

class ShortTermQRCodeScreen extends StatefulWidget {
  final String destination;
  final String destinationAddress;
  final double destinationLat;
  final double destinationLng;
  final int selectedDurationMinutes;
  final int? requestId; // ✅ ADD THIS LINE
  final int stationId; // ✅ ADD THIS
  final String stationName; // ✅ ADD THIS

  const ShortTermQRCodeScreen({
    Key? key,
    required this.destination,
    required this.destinationAddress,
    required this.destinationLat,
    required this.destinationLng,
    required this.selectedDurationMinutes,
    this.requestId, // ✅ OPTIONAL - only used for new staff flow
    required this.stationId, // ✅ ADD THIS
    required this.stationName, // ✅ ADD THIS
  }) : super(key: key);

  @override
  State<ShortTermQRCodeScreen> createState() => _ShortTermQRCodeScreenState();
}

class _ShortTermQRCodeScreenState extends State<ShortTermQRCodeScreen> {
  Timer? _timer;
  int _remainingSeconds = 300; // 5 minutes
  String? _qrCodeData;
  bool _isScanning = false;
  int? _sessionId;

  @override
  void initState() {
    super.initState();
    _createSessionInDatabase();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _createSessionInDatabase() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final now = DateTime.now();
      final expiresAt = now.add(Duration(minutes: 5));
      final expectedReturn = now.add(
        Duration(minutes: widget.selectedDurationMinutes),
      );

      // ✅ Get available short-term bike from selected station
      final bikesResponse = await SupabaseConfig.client
          .from('bikes')
          .select('id, bike_number')
          .eq('current_station_id', widget.stationId)
          .eq('borrowing_type', 'short-term')
          .eq('status', 'available')
          .limit(1);

      if (bikesResponse.isEmpty) {
        throw Exception(
          'No short-term bikes available at ${widget.stationName}',
        );
      }

      final bike = bikesResponse.first;
      final bikeId = bike['id'] as int;
      final bikeNumber = bike['bike_number'] as String;

      // ✅ Get random QR code for this bike
      final qrCodesResponse = await SupabaseConfig.client
          .from('bike_qr_codes')
          .select('qr_code, code_number')
          .eq('bike_id', bikeId)
          .eq('is_active', true);

      if (qrCodesResponse.isEmpty) {
        throw Exception('No QR codes available for bike $bikeNumber');
      }

      final randomIndex =
          DateTime.now().millisecondsSinceEpoch % qrCodesResponse.length;
      final selectedQR = qrCodesResponse[randomIndex];
      final qrCode = selectedQR['qr_code'] as String;

      // ✅ Create borrowing session with bike info
      final response = await SupabaseConfig.client
          .from('borrowing_sessions')
          .insert({
            'user_id': authProvider.currentUser!.id,
            'full_name': authProvider.currentUser!.fullName,
            'bike_id': bikeId, // ✅ Assign bike immediately
            'session_type': 'short_term',
            'start_station_id': widget.stationId, // ✅ Use start_station_id
            'destination_address': widget.destinationAddress,
            'destination_lat': widget.destinationLat.toDouble(),
            'destination_lng': widget.destinationLng.toDouble(),
            'selected_duration_minutes': widget.selectedDurationMinutes,
            'expected_return_time': expectedReturn.toIso8601String(),
            'qr_code_data': qrCode, // ✅ Use bike's QR code
            'qr_code_generated_at': now.toIso8601String(),
            'qr_code_expires_at': expiresAt.toIso8601String(),
            'status': 'qr_generated',
            'qr_code_scanned': false,
            'bike_released': false,
            'ready_for_scanning': true, // ✅ ADD THIS LINE
          })
          .select()
          .single();

      setState(() {
        _sessionId = response['id'];
        _qrCodeData = qrCode; // ✅ Store the QR code for display
      });

      print('✅ Session created: ID $_sessionId');
      print('✅ Assigned Bike: $bikeNumber (ID: $bikeId)');
      print('✅ QR Code: ${selectedQR['code_number']}');
      print('✅ Station: ${widget.stationName}');
      print('📅 Expected return: ${expectedReturn.toString()}');
    } catch (e) {
      print('❌ Error creating session: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to create session: ${e.toString()}'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  void _startTimer() {
    _timer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 0) {
        setState(() {
          _remainingSeconds--;
        });
      } else {
        _timer?.cancel();
        _showExpiredDialog();
      }
    });
  }

  void _showExpiredDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.timer_off, color: AppTheme.redColor),
            SizedBox(width: 12),
            Text('QR Code Expired'),
          ],
        ),
        content: Text(
          'Your QR code has expired. Please generate a new one to continue.',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              Navigator.pop(context); // Go back to borrowing screen
            },
            child: Text(
              'Start Over',
              style: TextStyle(
                color: AppTheme.redColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _simulateQRScan() async {
    if (_sessionId == null || _qrCodeData == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Session not ready. Please wait...'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    setState(() {
      _isScanning = true;
    });

    try {
      // ✅ Store in local variable to avoid promotion issues
      final sessionId = _sessionId;
      if (sessionId == null) {
        throw Exception('Session ID is null');
      }

      // ✅ Get session details to find bike info
      final sessionData = await SupabaseConfig.client
          .from('borrowing_sessions')
          .select('bike_id, qr_code_data')
          .eq('id', sessionId) // ✅ Use local variable
          .single();

      final bikeId = sessionData['bike_id'] as int;

      // Get bike number for display
      final bikeData = await SupabaseConfig.client
          .from('bikes')
          .select('bike_number')
          .eq('id', bikeId)
          .single();

      final bikeNumber = bikeData['bike_number'];

      // Simulate scanning delay
      await Future.delayed(Duration(seconds: 2));

      // ✅ Update session: mark QR as scanned and bike as released
      await SupabaseConfig.client
          .from('borrowing_sessions')
          .update({
            'qr_code_scanned': true,
            'qr_scanned_at': DateTime.now().toIso8601String(),
            'bike_released': true,
            'bike_released_at': DateTime.now().toIso8601String(),
            'start_time': DateTime.now().toIso8601String(),
            'status': 'active',
            'ready_for_scanning': false, // ✅ ADD THIS LINE
          })
          .eq('id', sessionId); // ✅ Use local variable

      // ✅ Update bike status
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      await SupabaseConfig.client
          .from('bikes')
          .update({
            'status': 'in_use',
            'current_user_id': authProvider.currentUser!.id,
          })
          .eq('id', bikeId);

      // ✅ ADD THIS: Update station counts
      await SupabaseConfig.client.rpc(
        'update_station_bike_counts',
        params: {'p_station_id': widget.stationId, 'p_increment_in_use': true},
      );

      print('✅ Station bike counts updated');

      if (mounted) {
        // Navigate to active ride screen
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (context) => ShortTermActiveRideScreen(
              destination: widget.destination,
              bikeNumber: bikeNumber,
              sessionId: sessionId, // ✅ Use local variable
              selectedDurationMinutes: widget.selectedDurationMinutes,
            ),
          ),
          (route) => route.isFirst,
        );
      }
    } catch (e) {
      setState(() {
        _isScanning = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to scan QR: ${e.toString()}'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  String _formatTime(int seconds) {
    int minutes = seconds ~/ 60;
    int remainingSeconds = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final user = authProvider.currentUser;

    final isExpiringSoon = _remainingSeconds <= 60;

    return WillPopScope(
      onWillPop: () async {
        // Confirm before going back
        final shouldPop = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text('Cancel Borrowing?'),
            content: Text(
              'Are you sure you want to cancel? You\'ll need to start over.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text('No', style: TextStyle(color: Colors.grey)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(
                  'Yes, Cancel',
                  style: TextStyle(
                    color: AppTheme.redColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
        return shouldPop ?? false;
      },
      child: Scaffold(
        backgroundColor: AppTheme.whiteColor,
        appBar: AppBar(
          backgroundColor: AppTheme.whiteColor,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
            onPressed: _isScanning ? null : () => Navigator.pop(context),
          ),
          title: Text(
            'Scan QR Code',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
        ),
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Column(
            children: [
              // Progress Indicator
              _buildProgressIndicator(3, 4),
              SizedBox(height: 32),

              // Timer
              Container(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  color: isExpiringSoon
                      ? AppTheme.redColor.withOpacity(0.1)
                      : AppTheme.greenLightColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: isExpiringSoon
                        ? AppTheme.redColor
                        : AppTheme.greenLightColor,
                    width: 2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.timer,
                      color: isExpiringSoon
                          ? AppTheme.redColor
                          : AppTheme.greenLightColor,
                    ),
                    SizedBox(width: 8),
                    Text(
                      _formatTime(_remainingSeconds),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: isExpiringSoon
                            ? AppTheme.redColor
                            : AppTheme.greenLightColor,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 8),
              Text(
                isExpiringSoon ? 'Expiring soon!' : 'QR Code expires in',
                style: TextStyle(
                  fontSize: 12,
                  color: isExpiringSoon
                      ? AppTheme.redColor
                      : AppTheme.darkColor.withOpacity(0.6),
                  fontWeight: isExpiringSoon
                      ? FontWeight.bold
                      : FontWeight.normal,
                ),
              ),
              SizedBox(height: 32),

              // QR Code
              Container(
                padding: EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.darkColor.withOpacity(0.1),
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    if (_qrCodeData != null)
                      QrImageView(
                        data: _qrCodeData!,
                        version: QrVersions.auto,
                        size: 250,
                        backgroundColor: AppTheme.whiteColor,
                        eyeStyle: QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: AppTheme.darkColor,
                        ),
                        dataModuleStyle: QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: AppTheme.darkColor,
                        ),
                      ),
                    SizedBox(height: 16),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.redColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Scan at Docking Station',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.whiteColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 32),

              // Trip Info
              Container(
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.darkColor.withOpacity(0.1),
                  ),
                ),
                child: Column(
                  children: [
                    _buildInfoRow(
                      icon: Icons.person,
                      label: 'Borrower',
                      value: user?.fullName ?? '',
                    ),
                    Divider(height: 24),
                    _buildInfoRow(
                      icon: Icons.location_on,
                      label: 'Destination',
                      value: widget.destination,
                    ),
                    Divider(height: 24),
                    _buildInfoRow(
                      icon: Icons.access_time,
                      label: 'Max Duration',
                      value: '4 hours',
                    ),
                    Divider(height: 24),
                    _buildInfoRow(
                      icon: Icons.location_city, // ✅ CHANGED ICON
                      label: 'Docking Station', // ✅ CHANGED LABEL
                      value: widget.stationName, // ✅ CHANGED VALUE
                    ),
                  ],
                ),
              ),
              SizedBox(height: 24),

              // Instructions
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
                        Icon(
                          Icons.info_outline,
                          color: AppTheme.greenLightColor,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Next Steps',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkColor,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 12),
                    _buildInstructionStep('1', 'Go to the docking station'),
                    _buildInstructionStep(
                      '2',
                      'Scan this QR code at the scanner',
                    ),
                    _buildInstructionStep(
                      '3',
                      'First bike in queue will unlock (green light)',
                    ),
                    _buildInstructionStep(
                      '4',
                      'Take the bike and start your ride!',
                    ),
                  ],
                ),
              ),
              SizedBox(height: 24),

              // Simulate Scan Button (Dev Only)
              if (true) // Set to false in production
                TextButton.icon(
                  onPressed: _isScanning ? null : _simulateQRScan,
                  icon: _isScanning
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.redColor,
                          ),
                        )
                      : Icon(Icons.qr_code_scanner),
                  label: Text(
                    _isScanning ? 'Scanning...' : 'Simulate QR Scan (Dev)',
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.redColor,
                    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    backgroundColor: AppTheme.redColor.withOpacity(0.1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressIndicator(int currentStep, int totalSteps) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Step $currentStep of $totalSteps',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.darkColor.withOpacity(0.6),
                ),
              ),
              SizedBox(height: 8),
              Row(
                children: List.generate(
                  totalSteps,
                  (index) => Expanded(
                    child: Container(
                      height: 4,
                      margin: EdgeInsets.only(
                        right: index < totalSteps - 1 ? 4 : 0,
                      ),
                      decoration: BoxDecoration(
                        color: index < currentStep
                            ? AppTheme.redColor
                            : AppTheme.darkColor.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Container(
          padding: EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTheme.redColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: AppTheme.redColor, size: 20),
        ),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.darkColor.withOpacity(0.6),
                ),
              ),
              SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.darkColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInstructionStep(String number, String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.whiteColor,
                ),
              ),
            ),
          ),
          SizedBox(width: 12),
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
