// File: lib/screens/borrowing/short_term_borrowing_screen.dart
// PART 1 - Class definition and logic methods

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/bike_provider.dart';
import '../verification/quick_face_verification_screen.dart';
import 'location_selection_screen.dart';
import 'short_term_qr_code_screen.dart';

class ShortTermBorrowingScreen extends StatefulWidget {
  const ShortTermBorrowingScreen({Key? key}) : super(key: key);

  @override
  State<ShortTermBorrowingScreen> createState() =>
      _ShortTermBorrowingScreenState();
}

class _ShortTermBorrowingScreenState extends State<ShortTermBorrowingScreen> {
  bool _agreedToTerms = false;
  Map<String, dynamic>? _selectedLocation;
  Map<String, dynamic>? _selectedStation; // ✅ ADD THIS LINE
  int _selectedDurationMinutes = 30;
  String? _durationValidationMessage;
  bool _isDurationValid = true;

  // For staff review system
  final _descriptionController = TextEditingController();
  bool _isNewStaff = false;
  bool _requiresReview = false;
  DateTime? _startDate;

  @override
  void initState() {
    super.initState();
    _checkStaffTenure();
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  // Check if staff member has less than 1 year of service
  Future<void> _checkStaffTenure() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.currentUser;

    if (user?.userType == 'staff') {
      try {
        final response = await SupabaseConfig.client
            .from('users')
            .select('start_date')
            .eq('id', user!.id)
            .single();

        if (response['start_date'] != null) {
          final startDate = DateTime.parse(response['start_date']);
          final now = DateTime.now();
          final difference = now.difference(startDate);
          final yearsOfService = difference.inDays / 365;

          setState(() {
            _startDate = startDate;
            _isNewStaff = yearsOfService < 1;
            _requiresReview = _isNewStaff;
          });
        }
      } catch (e) {
        print('Error checking staff tenure: $e');
      }
    }
  }

  void _selectLocation() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => LocationSelectionScreen()),
    );

    if (result != null) {
      setState(() {
        _selectedLocation = result;
      });
    }
  }

  void _selectDockingStation() async {
    try {
      // Fetch all active stations
      final stations = await SupabaseConfig.client
          .from('docking_stations')
          .select()
          .eq('status', 'active')
          .order('station_name');

      if (!mounted) return;

      final result = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (context) => Container(
          padding: EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Select Docking Station',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: stations.length,
                  itemBuilder: (context, index) {
                    final station = stations[index];
                    return ListTile(
                      leading: Icon(
                        Icons.location_on,
                        color: AppTheme.redColor,
                      ),
                      title: Text(
                        station['station_name'],
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${station['available_bikes']} bikes available',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: () => Navigator.pop(context, station),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );

      if (result != null) {
        setState(() {
          _selectedStation = result;
        });
      }
    } catch (e) {
      print('Error fetching stations: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load stations'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  Future<void> _validateDuration() async {
    try {
      final response = await SupabaseConfig.client
          .rpc(
            'validate_borrowing_time',
            params: {'p_selected_duration_minutes': _selectedDurationMinutes},
          )
          .select()
          .single();

      setState(() {
        _isDurationValid = response['is_valid'] as bool;
        _durationValidationMessage = response['message'] as String;
      });
    } catch (e) {
      print('Error validating duration: $e');
    }
  }

  Future<bool> _checkIfUserRestricted() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final response = await SupabaseConfig.client.rpc(
        'is_user_restricted',
        params: {'p_user_id': authProvider.currentUser!.id},
      );

      return response as bool;
    } catch (e) {
      print('Error checking restrictions: $e');
      return false;
    }
  }

  // ✅ HELPER: Build user data map for insertion
  Map<String, dynamic> _buildUserDataMap(AuthProvider authProvider) {
    final user = authProvider.currentUser!;
    return {
      'user_id': user.id,
      'full_name': user.fullName,
      'user_type': user.userType,
      'profile_pic_url': user.profilePicUrl,
      'birthday': user.birthday?.toIso8601String().split('T')[0],
      'sex': user.sex,
      'phone_number': user.phoneNumber,
      'employee_no': user.employeeNo,
      'location_address': user.locationAddress,
      'field_of_work': user.fieldOfWork,
      'start_date': user.startDate?.toIso8601String().split('T')[0],
      'borrowing_type': 'short_term', // ✅ ADD THIS LINE
    };
  }

  // Submit request for review (for new staff)
  Future<void> _submitForReview() async {
    if (!_validateInputs()) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    try {
      // ✅ INSERT WITH ALL USER INFORMATION
      // ✅ UPDATE THE INSERT STATEMENT IN _submitForReview()
      final response = await SupabaseConfig.client
          .from('short_term_borrowing_requests')
          .insert({
            ..._buildUserDataMap(authProvider), // Add all user data
            'station_id': _selectedStation!['id'],
            'destination_name': _selectedLocation!['name'],
            'destination_address': _selectedLocation!['address'],
            'destination_lat': _selectedLocation!['lat'],
            'destination_lng': _selectedLocation!['lng'],
            'selected_duration_minutes': _selectedDurationMinutes,
            'borrowing_description': _descriptionController.text.trim(),
            'status': 'pending', // Pending for review
          })
          .select()
          .single();
      final requestId = response['id'];
      print('Created short-term request ID: $requestId');

      // Show success dialog
      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle,
                  color: AppTheme.greenLightColor,
                  size: 80,
                ),
                SizedBox(height: 16),
                Text(
                  'Request Submitted!',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                Text(
                  'Your borrowing request has been submitted for review. You will be notified once it\'s approved.',
                  style: TextStyle(fontSize: 14),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
            actions: [
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context); // Close dialog
                  Navigator.pop(context); // Go back to borrowing tab
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.redColor,
                  minimumSize: Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text('OK'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      print('Error submitting request: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to submit request: ${e.toString()}'),
            backgroundColor: AppTheme.redColor,
          ),
        );
      }
    }
  }

  bool _validateInputs() {
    if (!_agreedToTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please agree to the terms and conditions'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return false;
    }

    if (_selectedLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please select your destination'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return false;
    }

    // ✅ ADD THIS VALIDATION
    if (_selectedStation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please select a docking station'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return false;
    }

    if (_descriptionController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please provide a borrowing description'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return false;
    }

    return true;
  }

  void _continueToFaceVerification() async {
    // Check if user is restricted
    final isRestricted = await _checkIfUserRestricted();
    if (isRestricted) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(Icons.block, color: AppTheme.redColor),
              SizedBox(width: 12),
              Text('Borrowing Restricted'),
            ],
          ),
          content: Text(
            'Your borrowing privileges have been temporarily suspended due to previous violations. Please contact support for more information.',
            style: TextStyle(fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('OK', style: TextStyle(color: AppTheme.redColor)),
            ),
          ],
        ),
      );
      return;
    }

    // Validate duration
    await _validateDuration();
    if (!_isDurationValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_durationValidationMessage ?? 'Invalid duration'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    if (!_validateInputs()) return;

    // Navigate to real face verification
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => QuickFaceVerificationScreen(
          userId: authProvider.currentUser!.id,
          sessionId: 0, // Temporary, will be replaced after session creation
          sessionType: 'short_term',
          onVerified: () async {
            // ✅ For non-new staff, skip request creation and go straight to QR screen
            // The session will be created in ShortTermQRCodeScreen
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ShortTermQRCodeScreen(
                  requestId: null, // Not used for non-new staff
                  stationId: _selectedStation!['id'],
                  stationName: _selectedStation!['station_name'],
                  destination: _selectedLocation!['name'],
                  destinationAddress: _selectedLocation!['address'],
                  destinationLat: _selectedLocation!['lat'],
                  destinationLng: _selectedLocation!['lng'],
                  selectedDurationMinutes: _selectedDurationMinutes,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // File: lib/screens/borrowing/short_term_borrowing_screen.dart
  // PART 2 - Build method and UI widgets
  // (This continues from Part 1 - add this code inside the class after _continueToFaceVerification method)

  @override
  Widget build(BuildContext context) {
    final bikeProvider = Provider.of<BikeProvider>(context);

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
          'Short-Term Borrowing',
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Progress Indicator
            _buildProgressIndicator(1, 4),
            SizedBox(height: 24),

            // New Staff Notice
            if (_isNewStaff) ...[
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange, width: 2),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info, color: Colors.orange, size: 28),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Review Required',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.orange.shade900,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Since you have less than one year of service (started ${_startDate != null ? '${_startDate!.day}/${_startDate!.month}/${_startDate!.year}' : 'recently'}), your borrowing request will be subject to review by SDO before proceeding.',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.darkColor.withOpacity(0.8),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 24),
            ],

            // Available Bikes Info
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.greenLightColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.greenLightColor.withOpacity(0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.pedal_bike,
                    color: AppTheme.greenLightColor,
                    size: 32,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${bikeProvider.totalAvailableBikes} bikes available',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkColor,
                          ),
                        ),
                        Text(
                          'Ready for immediate use',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.darkColor.withOpacity(0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 24),

            // Destination Selection
            Text(
              'Where are you going?',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            SizedBox(height: 12),
            InkWell(
              onTap: _selectLocation,
              child: Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _selectedLocation != null
                        ? AppTheme.greenLightColor
                        : AppTheme.darkColor.withOpacity(0.2),
                    width: _selectedLocation != null ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_on,
                      color: _selectedLocation != null
                          ? AppTheme.greenLightColor
                          : AppTheme.darkColor.withOpacity(0.5),
                      size: 28,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: _selectedLocation != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _selectedLocation!['name'],
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.darkColor,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  _selectedLocation!['address'],
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.darkColor.withOpacity(0.6),
                                  ),
                                ),
                                if (_selectedLocation!['isOutsideCampus'])
                                  Padding(
                                    padding: EdgeInsets.only(top: 4),
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.orange.withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        'Outside Campus',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.orange.shade900,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            )
                          : Text(
                              'Tap to select destination',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppTheme.darkColor.withOpacity(0.5),
                              ),
                            ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios,
                      color: AppTheme.darkColor.withOpacity(0.5),
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 24),

            // ✅ ADD THIS ENTIRE SECTION - Docking Station Selection
            Text(
              'Select Docking Station',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            SizedBox(height: 12),
            InkWell(
              onTap: _selectDockingStation,
              child: Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _selectedStation != null
                        ? AppTheme.greenLightColor
                        : AppTheme.darkColor.withOpacity(0.2),
                    width: _selectedStation != null ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_city,
                      color: _selectedStation != null
                          ? AppTheme.greenLightColor
                          : AppTheme.darkColor.withOpacity(0.5),
                      size: 28,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: _selectedStation != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _selectedStation!['station_name'],
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.darkColor,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  '${_selectedStation!['available_bikes']} bikes available',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.greenLightColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              'Tap to select station',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppTheme.darkColor.withOpacity(0.5),
                              ),
                            ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios,
                      color: AppTheme.darkColor.withOpacity(0.5),
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 24),

            // Duration Selection (existing code continues here)
            // Duration Selection
            Text(
              'Select Borrowing Duration',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            SizedBox(height: 12),
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _isDurationValid
                      ? AppTheme.greenLightColor
                      : AppTheme.redColor,
                  width: 2,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.access_time,
                        color: AppTheme.redColor,
                        size: 24,
                      ),
                      SizedBox(width: 12),
                      Text(
                        '$_selectedDurationMinutes minutes',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkColor,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16),
                  Slider(
                    value: _selectedDurationMinutes.toDouble(),
                    min: 15,
                    max: 60,
                    divisions: 9,
                    activeColor: AppTheme.redColor,
                    inactiveColor: AppTheme.darkColor.withOpacity(0.2),
                    label: '$_selectedDurationMinutes min',
                    onChanged: (value) {
                      setState(() {
                        _selectedDurationMinutes = value.toInt();
                      });
                      _validateDuration();
                    },
                  ),
                  SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('15 min', style: TextStyle(fontSize: 12)),
                      Text('60 min (max)', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                  SizedBox(height: 16),
                  Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.schedule, color: Colors.orange, size: 20),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'All bikes must be returned before 5:00 PM',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.darkColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!_isDurationValid && _durationValidationMessage != null)
                    Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Container(
                        padding: EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.redColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline,
                              color: AppTheme.redColor,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _durationValidationMessage!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.redColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(height: 24),

            // Borrowing Description (Required for new staff)
            // Borrowing Description
            Text(
              'Borrowing Description${_requiresReview ? ' *' : ''}',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            SizedBox(height: 12),
            TextFormField(
              controller: _descriptionController,
              maxLines: 4,
              decoration: InputDecoration(
                hintText:
                    'Please describe the purpose of borrowing (e.g., going to library for research, attending meeting at Admin building)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.greenLightColor),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: AppTheme.greenLightColor,
                    width: 2,
                  ),
                ),
                filled: true,
                fillColor: AppTheme.whiteColor,
              ),
            ),
            SizedBox(height: 24),

            // Terms and Conditions
            Text(
              'Terms and Conditions',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            SizedBox(height: 12),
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
                  _buildTermItem('1. Use the bike within the allotted time'),
                  _buildTermItem('2. Return bike to the docking station'),
                  _buildTermItem('3. Report any damages immediately'),
                  _buildTermItem('4. Follow campus traffic rules'),
                  _buildTermItem(
                    '5. Bike must not leave campus premises without permission',
                  ),
                  _buildTermItem('6. User is responsible for the bike'),
                  _buildTermItem('7. Late return may incur penalties'),
                ],
              ),
            ),
            SizedBox(height: 16),

            // Agreement Checkbox
            InkWell(
              onTap: () {
                setState(() {
                  _agreedToTerms = !_agreedToTerms;
                });
              },
              child: Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _agreedToTerms
                      ? AppTheme.greenLightColor.withOpacity(0.1)
                      : AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _agreedToTerms
                        ? AppTheme.greenLightColor
                        : AppTheme.darkColor.withOpacity(0.2),
                    width: 2,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: _agreedToTerms
                            ? AppTheme.greenLightColor
                            : AppTheme.whiteColor,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: _agreedToTerms
                              ? AppTheme.greenLightColor
                              : AppTheme.darkColor.withOpacity(0.3),
                          width: 2,
                        ),
                      ),
                      child: _agreedToTerms
                          ? Icon(
                              Icons.check,
                              color: AppTheme.whiteColor,
                              size: 16,
                            )
                          : null,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'I agree to the terms and conditions',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 24),

            // Important Notes
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.redColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: AppTheme.redColor),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Important',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkColor,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          _requiresReview
                              ? 'Your request will be reviewed by SDO. You will be notified once approved.'
                              : 'Face verification is required before generating your QR code. Make sure you\'re in a well-lit area.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.darkColor.withOpacity(0.7),
                          ),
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
            onPressed: _requiresReview
                ? _submitForReview
                : _continueToFaceVerification,
            style: ElevatedButton.styleFrom(
              backgroundColor: _requiresReview
                  ? Colors.orange
                  : AppTheme.redColor,
              padding: EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              _requiresReview
                  ? 'Submit Request for Review'
                  : 'Continue to Face Verification',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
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

  Widget _buildTermItem(String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle, color: AppTheme.greenLightColor, size: 16),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.darkColor.withOpacity(0.7),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
