import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import 'active_semestral_ride_screen.dart';

class UnlockParkedBikeScreen extends StatefulWidget {
  final int sessionId;
  final String bikeNumber;
  final int applicationId;
  final int bikeId;

  const UnlockParkedBikeScreen({
    Key? key,
    required this.sessionId,
    required this.bikeNumber,
    required this.bikeId,
    required this.applicationId,
  }) : super(key: key);

  @override
  State<UnlockParkedBikeScreen> createState() => _UnlockParkedBikeScreenState();
}

class _UnlockParkedBikeScreenState extends State<UnlockParkedBikeScreen> {
  Timer? _timer;
  int _remainingSeconds = 300; // 5 minutes
  String? _unlockQRCode;
  int? _parkedSlot;
  bool _isLoading = true;
  bool _isScanning = false;
  final Set<String> _usedQRCodes = {}; // Track expired unlock QR codes
  int? _parkingEventId; // Store parking event ID
  int? _bikeId; // Store bike ID

  @override
  void initState() {
    super.initState();
    _generateUnlockQR();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _generateUnlockQR() async {
    setState(() => _isLoading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);

      if (authProvider.currentUser == null) {
        throw Exception('User not authenticated');
      }

      // Get the latest parking event for this session
      final parkingEvent = await SupabaseConfig.client
          .from('parking_events')
          .select('id, bike_id, slot_position, park_qr_code')
          .eq('session_id', widget.sessionId)
          .eq('status', 'parked')
          .order('created_at', ascending: false)
          .limit(1)
          .single();

      final bikeId = parkingEvent['bike_id'] as int;
      final parkingEventId = parkingEvent['id'] as int;

      // Store for later use
      _bikeId = bikeId;
      _parkingEventId = parkingEventId;

      // Fetch a random QR code from the 5 available codes for this bike
      final qrCodesResult = await SupabaseConfig.client
          .from('bike_qr_codes')
          .select('qr_code, code_number')
          .eq('bike_id', bikeId)
          .eq('is_active', true);

      if (qrCodesResult.isEmpty) {
        throw Exception('No QR codes available for this bike');
      }

      // Pick a random QR code (different from parking QR if possible)
      final parkQRCode = parkingEvent['park_qr_code'] as String;
      final availableQRs = qrCodesResult
          .where((qr) => qr['qr_code'] != parkQRCode)
          .toList();

      final selectedQR = availableQRs.isNotEmpty
          ? availableQRs[DateTime.now().millisecondsSinceEpoch %
                availableQRs.length]
          : qrCodesResult[DateTime.now().millisecondsSinceEpoch %
                qrCodesResult.length];

      final unlockQRCode = selectedQR['qr_code'] as String;

      // Update parking event with unlock QR code
      await SupabaseConfig.client
          .from('parking_events')
          .update({'unpark_qr_code': unlockQRCode})
          .eq('id', parkingEventId);

      if (!mounted) return;

      setState(() {
        _unlockQRCode = unlockQRCode;
        _parkedSlot = parkingEvent['slot_position'] as int?;
        _isLoading = false;
      });

      if (_unlockQRCode != null && _parkedSlot != null) {
        _startTimer();
        print(
          '✅ Unlock QR generated: Code #${selectedQR['code_number']}, Slot $_parkedSlot',
        );
      } else {
        throw Exception('Invalid QR data received');
      }
    } catch (e) {
      print('❌ Error generating unlock QR: $e');
      if (!mounted) return;

      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to generate unlock QR: ${e.toString()}'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  Future<void> _regenerateUnlockQR() async {
    if (_bikeId == null || _parkingEventId == null) {
      await _generateUnlockQR(); // Fallback to full generation
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Fetch available QR codes
      final qrCodesResult = await SupabaseConfig.client
          .from('bike_qr_codes')
          .select('qr_code, code_number')
          .eq('bike_id', _bikeId!)
          .eq('is_active', true);

      if (qrCodesResult.isEmpty) {
        throw Exception('No QR codes available for this bike');
      }

      // Filter out used QR codes
      final availableQRs = qrCodesResult
          .where((qr) => !_usedQRCodes.contains(qr['qr_code'] as String))
          .toList();

      final selectedQR = availableQRs.isNotEmpty
          ? availableQRs[DateTime.now().millisecondsSinceEpoch %
                availableQRs.length]
          : qrCodesResult[DateTime.now().millisecondsSinceEpoch %
                qrCodesResult.length];

      final unlockQRCode = selectedQR['qr_code'] as String;

      // Update parking event
      await SupabaseConfig.client
          .from('parking_events')
          .update({'unpark_qr_code': unlockQRCode})
          .eq('id', _parkingEventId!);

      if (!mounted) return;

      setState(() {
        _unlockQRCode = unlockQRCode;
        _isLoading = false;
      });

      _startTimer();
      print('✅ Unlock QR regenerated: Code #${selectedQR['code_number']}');
    } catch (e) {
      print('❌ Error regenerating unlock QR: $e');
      if (!mounted) return;
      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to regenerate QR: ${e.toString()}'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_remainingSeconds > 0) {
        setState(() => _remainingSeconds--);
      } else {
        timer.cancel();
        _showExpiredDialog();
      }
    });
  }

  void _showExpiredDialog() {
    if (!mounted) return;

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
          'Your unlock QR code has expired. Please generate a new one.',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              Navigator.pop(context); // Go back
            },
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              if (_unlockQRCode != null) {
                _usedQRCodes.add(_unlockQRCode!); // Mark current QR as expired
              }
              setState(() => _remainingSeconds = 300);
              _regenerateUnlockQR(); // Use new method for regeneration
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text('Generate New QR'),
          ),
        ],
      ),
    );
  }

  Future<void> _simulateUnlockScan() async {
    if (_unlockQRCode == null || _parkedSlot == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('QR code not ready. Please try again.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isScanning = true);

    try {
      await Future.delayed(Duration(seconds: 2));

      // Scan unlock QR
      final result = await SupabaseConfig.client
          .rpc(
            'scan_unlock_qr',
            params: {'p_qr_code': _unlockQRCode, 'p_station_id': 1},
          )
          .single();

      if (!mounted) return;

      final success = result['success'] as bool;

      if (success) {
        _timer?.cancel(); // Stop timer on success

        // Reset ready_for_scanning to false after unlock scan
        try {
          // ✅ Use parking_event ID instead of session_id + status filter
          await SupabaseConfig.client
              .from('parking_events')
              .update({'ready_for_scanning': false})
              .eq('id', _parkingEventId!); // Use the stored parking event ID

          print('✅ ready_for_scanning reset to false after unlock');
        } catch (e) {
          print('❌ Error resetting ready_for_scanning: $e');
        }

        _showSuccessDialog();
      } else {
        final message = result['message'] as String? ?? 'Unknown error';
        throw Exception(message);
      }
    } catch (e) {
      print('❌ Error unlocking bike: $e');
      if (!mounted) return;

      setState(() => _isScanning = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to unlock bike: ${e.toString()}'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  void _showSuccessDialog() {
    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_open, color: AppTheme.greenLightColor, size: 80),
            SizedBox(height: 16),
            Text(
              'Bike Unlocked!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text(
              'Your bike ${widget.bikeNumber} has been unlocked from slot #$_parkedSlot. You can now continue your ride!',
              style: TextStyle(fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => ActiveSemestralRideScreen(
                    sessionId: widget.sessionId,
                    bikeNumber: widget.bikeNumber,
                    applicationId: widget.applicationId,
                    userId: SupabaseConfig.client.auth.currentUser!.id,
                  ),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.greenLightColor,
              minimumSize: Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Continue Riding',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(int seconds) {
    int minutes = seconds ~/ 60;
    int secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: AppTheme.redColor),
              SizedBox(height: 16),
              Text(
                'Generating unlock QR code...',
                style: TextStyle(fontSize: 16),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: AppTheme.whiteColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Unlock Parked Bike',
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
            // Info Card
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.redColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.redColor, width: 2),
              ),
              child: Row(
                children: [
                  Icon(Icons.lock_open, color: AppTheme.redColor, size: 32),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Unlocking Your Bike',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkColor,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Scan this QR code at the docking station to unlock your parked bike.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.darkColor.withOpacity(0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 24),

            // Timer
            Container(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                color: _remainingSeconds <= 60
                    ? Colors.red.withOpacity(0.1)
                    : AppTheme.redColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: _remainingSeconds <= 60
                      ? Colors.red
                      : AppTheme.redColor,
                  width: 2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.timer,
                    color: _remainingSeconds <= 60
                        ? Colors.red
                        : AppTheme.redColor,
                  ),
                  SizedBox(width: 8),
                  Text(
                    _formatTime(_remainingSeconds),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: _remainingSeconds <= 60
                          ? Colors.red
                          : AppTheme.darkColor,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 8),
            Text(
              _remainingSeconds <= 60 ? 'Expiring soon!' : 'Time remaining',
              style: TextStyle(
                fontSize: 12,
                color: _remainingSeconds <= 60
                    ? Colors.red
                    : AppTheme.darkColor.withOpacity(0.6),
              ),
            ),
            SizedBox(height: 32),

            // QR Code
            Container(
              padding: EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppTheme.darkColor.withOpacity(0.1),
                  width: 2,
                ),
              ),
              child: Column(
                children: [
                  if (_unlockQRCode != null)
                    QrImageView(
                      data: _unlockQRCode!,
                      version: QrVersions.auto,
                      size: 240,
                      backgroundColor: AppTheme.whiteColor,
                    ),
                  SizedBox(height: 16),
                  Container(
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.whiteColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Bike Number',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppTheme.darkColor.withOpacity(0.6),
                              ),
                            ),
                            Text(
                              widget.bikeNumber,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.darkColor,
                              ),
                            ),
                          ],
                        ),
                        Divider(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Parked at Slot',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppTheme.darkColor.withOpacity(0.6),
                              ),
                            ),
                            Text(
                              '#$_parkedSlot',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.redColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 24),

            // Instructions
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.darkColor.withOpacity(0.1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: AppTheme.redColor),
                      SizedBox(width: 12),
                      Text(
                        'Unlock Instructions',
                        style: TextStyle(
                          fontSize: 16,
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
                    'Scan this QR code at the station',
                  ),
                  _buildInstructionStep('3', 'Slot #$_parkedSlot will unlock'),
                  _buildInstructionStep('4', 'Remove your bike from the slot'),
                  _buildInstructionStep('5', 'Continue your ride'),
                ],
              ),
            ),
            SizedBox(height: 24),

            // Simulate button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isScanning ? null : _simulateUnlockScan,
                icon: _isScanning
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.redColor,
                        ),
                      )
                    : Icon(Icons.qr_code_scanner, size: 24),
                label: Text(
                  _isScanning ? 'Unlocking...' : 'Simulate QR Scan',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.redColor,
                  side: BorderSide(color: AppTheme.redColor, width: 2),
                  padding: EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInstructionStep(String number, String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppTheme.redColor,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: TextStyle(
                  color: AppTheme.whiteColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.darkColor.withOpacity(0.8),
                height: 1.8,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
