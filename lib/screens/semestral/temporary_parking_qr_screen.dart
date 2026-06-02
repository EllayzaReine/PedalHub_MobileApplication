import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';

class TemporaryParkingQRScreen extends StatefulWidget {
  final int sessionId;
  final String bikeNumber;
  final int bikeId;
  final int applicationId;

  const TemporaryParkingQRScreen({
    Key? key,
    required this.sessionId,
    required this.bikeNumber,
    required this.bikeId,
    required this.applicationId,
  }) : super(key: key);

  @override
  State<TemporaryParkingQRScreen> createState() =>
      _TemporaryParkingQRScreenState();
}

class _TemporaryParkingQRScreenState extends State<TemporaryParkingQRScreen> {
  Timer? _timer;
  int _remainingSeconds = 300; // 5 minutes
  String? _parkingQRCode;
  int? _assignedSlot;
  bool _isLoading = true;
  bool _isScanning = false;
  int? _bikeId;
  final Set<String> _usedQRCodes = {}; // Track expired QR codes

  @override
  void initState() {
    super.initState();
    _generateParkingQR();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _generateParkingQR() async {
    setState(() => _isLoading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);

      if (authProvider.currentUser == null) {
        throw Exception('User not authenticated');
      }

      _bikeId = widget.bikeId;

      // Fetch available QR codes, excluding used ones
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

      final selectedQR;
      if (availableQRs.isEmpty) {
        // All QR codes have been used, reset the set
        _usedQRCodes.clear();
        final randomIndex =
            DateTime.now().millisecondsSinceEpoch % qrCodesResult.length;
        selectedQR = qrCodesResult[randomIndex];
      } else {
        // Pick from available ones
        final randomIndex =
            DateTime.now().millisecondsSinceEpoch % availableQRs.length;
        selectedQR = availableQRs[randomIndex];
      }

      final qrCode = selectedQR['qr_code'] as String;

      // Get available slot from station
      final slotResult = await SupabaseConfig.client
          .rpc('get_available_parking_slot', params: {'p_station_id': 1})
          .single();

      final assignedSlot = slotResult['slot_number'] as int?;

      if (assignedSlot == null) {
        throw Exception('No available parking slots');
      }

      // Create parking event record
      // Create parking event record
      await SupabaseConfig.client.from('parking_events').insert({
        'session_id': widget.sessionId,
        'bike_id': _bikeId,
        'user_id': authProvider.currentUser!.id,
        'station_id': 1,
        'park_qr_code': qrCode,
        'slot_position': assignedSlot,
        'status': 'parked',
        'park_qr_scanned': false,
        'ready_for_scanning':
            true, // ✅ ADD THIS - Set to true when parking event is created
      });

      print('✅ Parking event created with ready_for_scanning = true');

      if (!mounted) return;

      setState(() {
        _parkingQRCode = qrCode;
        _assignedSlot = assignedSlot;
        _isLoading = false;
      });

      _startTimer();
      print(
        '✅ Parking QR selected: Code #${selectedQR['code_number']}, Slot $_assignedSlot',
      );
    } catch (e) {
      print('❌ Error generating parking QR: $e');
      if (!mounted) return;

      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to generate parking QR: ${e.toString()}'),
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
          'Your parking QR code has expired. Please generate a new one.',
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
              if (_parkingQRCode != null) {
                _usedQRCodes.add(_parkingQRCode!); // Mark current QR as used
              }
              setState(() => _remainingSeconds = 300);
              _generateParkingQR();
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

  Future<void> _simulateParkingScan() async {
    if (_parkingQRCode == null || _assignedSlot == null) {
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

      // Scan parking QR
      final result = await SupabaseConfig.client
          .rpc(
            'scan_parking_qr',
            params: {'p_qr_code': _parkingQRCode, 'p_station_id': 1},
          )
          .single();

      if (!mounted) return;

      final success = result['success'] as bool;

      if (success) {
        _timer?.cancel(); // Stop timer on success

        // Reset ready_for_scanning to false after parking scan
        try {
          await SupabaseConfig.client
              .from('parking_events')
              .update({'ready_for_scanning': false})
              .eq('session_id', widget.sessionId)
              .eq('status', 'parked')
              .order('created_at', ascending: false)
              .limit(1);

          print('✅ ready_for_scanning reset to false after parking');
        } catch (e) {
          print('❌ Error resetting ready_for_scanning: $e');
        }

        _showSuccessDialog();
      } else {
        final message = result['message'] as String? ?? 'Unknown error';
        throw Exception(message);
      }
    } catch (e) {
      print('❌ Error parking bike: $e');
      if (!mounted) return;

      setState(() => _isScanning = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to park bike: ${e.toString()}'),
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
            Icon(Icons.check_circle, color: AppTheme.greenLightColor, size: 80),
            SizedBox(height: 16),
            Text(
              'Bike Parked!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text(
              'Your bike ${widget.bikeNumber} has been parked safely at slot #$_assignedSlot.',
              style: TextStyle(fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              // ✅ FIXED: Pop back and pass result = true to trigger reload
              Navigator.pop(context, true); // Return true to indicate success
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.greenLightColor,
              minimumSize: Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Done',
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
              CircularProgressIndicator(color: AppTheme.greenLightColor),
              SizedBox(height: 16),
              Text(
                'Generating parking QR code...',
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
          'Park the Bike',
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
            // Guidelines
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.greenLightColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.greenLightColor, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber,
                        color: AppTheme.greenLightColor,
                      ),
                      SizedBox(width: 12),
                      Text(
                        'Important Guidelines',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkColor,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12),
                  _buildGuideline('Park only at authorized docking stations'),
                  _buildGuideline('Keep the bike-sharing zone clean'),
                  _buildGuideline('PedalHub bikes only (no personal bikes)'),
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
                    : AppTheme.greenLightColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: _remainingSeconds <= 60
                      ? Colors.red
                      : AppTheme.greenLightColor,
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
                        : AppTheme.greenLightColor,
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
                  if (_parkingQRCode != null)
                    QrImageView(
                      data: _parkingQRCode!,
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
                              'Parking Slot',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppTheme.darkColor.withOpacity(0.6),
                              ),
                            ),
                            Text(
                              '#$_assignedSlot',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.greenLightColor,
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
                      Icon(Icons.info_outline, color: AppTheme.greenLightColor),
                      SizedBox(width: 12),
                      Text(
                        'Parking Instructions',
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
                  _buildInstructionStep(
                    '3',
                    'Place bike in slot #$_assignedSlot',
                  ),
                  _buildInstructionStep('4', 'Secure the bike properly'),
                ],
              ),
            ),
            SizedBox(height: 24),

            // Simulate button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isScanning ? null : _simulateParkingScan,
                icon: _isScanning
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.greenLightColor,
                        ),
                      )
                    : Icon(Icons.qr_code_scanner, size: 24),
                label: Text(
                  _isScanning ? 'Parking...' : 'Simulate QR Scan',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.greenLightColor,
                  side: BorderSide(color: AppTheme.greenLightColor, width: 2),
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

  Widget _buildGuideline(String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle, color: AppTheme.greenLightColor, size: 16),
          SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13))),
        ],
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
              color: AppTheme.greenLightColor,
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
