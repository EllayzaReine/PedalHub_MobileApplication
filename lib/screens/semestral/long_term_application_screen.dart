// lib/screens/semestral/semestral_application_form_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import '../../config/app_theme.dart';
import '../../config/campus_coordinates.dart'; // ← NEW
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import 'longterm_signature_screen.dart';

class LongTermApplicationScreen extends StatefulWidget {
  const LongTermApplicationScreen({Key? key}) : super(key: key);

  @override
  State<LongTermApplicationScreen> createState() =>
      _LongTermApplicationFormScreenState();
}

class _LongTermApplicationFormScreenState
    extends State<LongTermApplicationScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _lastNameController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _middleNameController = TextEditingController();
  final _schoolIdController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _programController = TextEditingController();
  // final _gwaController = TextEditingController();
  // final _extracurricularController = TextEditingController();

  // Address controllers
  final _houseNoController = TextEditingController();
  final _streetController = TextEditingController();
  final _barangayController = TextEditingController();
  final _cityController = TextEditingController();
  final _provinceController = TextEditingController();

  final _monthlyIncomeController = TextEditingController();
  String _campus = '';

  String? _sex;
  DateTime? _dateOfBirth;

  /// Straight-line distance in km between the user's saved home location and
  /// their assigned campus.  Null when either coordinate set is missing.
  double? _calculatedDistance;

  /// Formatted string sent to the signature screen / API.
  String? _distanceFromCampus;

  late String _intendedDuration;

  bool _isLoading = true;
  bool _isPersonnel = false;

  // ── Distance helpers ────────────────────────────────────────────────────────

  /// Returns the straight-line distance in **kilometres** between two
  /// WGS-84 coordinate pairs.
  double _distanceBetween(
    double userLat,
    double userLng,
    double campusLat,
    double campusLng,
  ) {
    return Geolocator.distanceBetween(userLat, userLng, campusLat, campusLng) /
        1000;
  }

  /// Resolves the campus coordinates for [campusName] (looked up from
  /// [CampusCoordinates]) and the user's saved home location, then stores the
  /// result in [_calculatedDistance] / [_distanceFromCampus].
  ///
  /// Returns `null` silently if either the campus is unknown or the user has
  /// not yet saved their home location.
  void _resolveDistance({
    required String campusName,
    required double? userLat,
    required double? userLng,
  }) {
    if (userLat == null || userLng == null) return;

    final campus = CampusCoordinates.of(campusName);
    if (campus == null) return;

    final distKm = _distanceBetween(userLat, userLng, campus.lat, campus.lng);

    _calculatedDistance = distKm;
    _distanceFromCampus = distKm.toString();
  }

  // ── Lifecycle ───────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _intendedDuration = 'One Semester';
    _loadUserData();
  }

  @override
  void dispose() {
    _lastNameController.dispose();
    _firstNameController.dispose();
    _middleNameController.dispose();
    _schoolIdController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _programController.dispose();
    // _gwaController.dispose();
    // _extracurricularController.dispose();
    _houseNoController.dispose();
    _streetController.dispose();
    _barangayController.dispose();
    _cityController.dispose();
    _provinceController.dispose();
    _monthlyIncomeController.dispose();
    super.dispose();
  }

  // ── Data loading ────────────────────────────────────────────────────────────

  Future<void> _loadUserData() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.currentUser;

    if (user != null) {
      _isPersonnel = user.userType == 'personnel';
      _campus = user.campus ?? '';

      _intendedDuration = _isPersonnel ? 'Six (6) Months' : 'One Semester';

      final nameParts = user.fullName.split(' ');
      if (nameParts.length >= 2) {
        _firstNameController.text = nameParts[0];
        _lastNameController.text = nameParts[nameParts.length - 1];
        if (nameParts.length >= 3) {
          _middleNameController.text = nameParts[1];
        }
      }

      _schoolIdController.text = _isPersonnel
          ? (user.employeeNo ?? '')
          : (user.srCode ?? '');

      _sex = user.sex;
      _dateOfBirth = user.birthday;
      _phoneController.text = user.phoneNumber ?? '';
      _emailController.text = user.email;

      _programController.text = _isPersonnel
          ? (user.fieldOfWork ?? '')
          : (user.program ?? '');

      if (user.locationAddress != null) {
        final addressParts = user.locationAddress!.split(',');
        if (addressParts.isNotEmpty)
          _houseNoController.text = addressParts[0].trim();
        if (addressParts.length > 1)
          _streetController.text = addressParts[1].trim();
        if (addressParts.length > 2)
          _barangayController.text = addressParts[2].trim();
        if (addressParts.length > 3)
          _cityController.text = addressParts[3].trim();
        if (addressParts.length > 4)
          _provinceController.text = addressParts[4].trim();
      }

      // ── Resolve distance against the user's actual campus ──────────────────
      _resolveDistance(
        campusName: _campus,
        userLat: user.locationLat,
        userLng: user.locationLng,
      );
    }

    setState(() => _isLoading = false);
  }

  // ── Date picker ─────────────────────────────────────────────────────────────

  Future<void> _selectDateOfBirth() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(2000),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: AppTheme.redColor,
              onPrimary: AppTheme.whiteColor,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) setState(() => _dateOfBirth = picked);
  }

  // ── Navigation ──────────────────────────────────────────────────────────────

  Future<void> _proceedToSignature() async {
    if (!_formKey.currentState!.validate()) return;

    if (_sex == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please select your sex'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    if (_dateOfBirth == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please select your date of birth'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    if (_distanceFromCampus == null || _distanceFromCampus!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Distance could not be calculated. '
            'Please set your location in profile settings.',
          ),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    // Fetch current active semester
    String? semesterId;
    try {
      final todayStr = DateTime.now().toIso8601String().split('T')[0];
      final semResult = await SupabaseConfig.client
          .from('semester')
          .select('id')
          .lte('start_date', todayStr)
          .gte('end_date', todayStr)
          .limit(1)
          .maybeSingle();
      semesterId = semResult?['id'] as String?;
    } catch (e) {
      debugPrint('⚠️ Could not fetch semester: $e');
    }

    final formData = {
      'last_name': _lastNameController.text.trim(),
      'first_name': _firstNameController.text.trim(),
      'middle_name': _middleNameController.text.trim().isEmpty
          ? null
          : _middleNameController.text.trim(),

      if (!_isPersonnel) 'sr_code': _schoolIdController.text.trim(),
      if (_isPersonnel) 'employee_no': _schoolIdController.text.trim(),

      'sex': _sex,
      'date_of_birth': _dateOfBirth!.toIso8601String(),
      'phone_number': _phoneController.text.trim(),
      'email_address': _emailController.text.trim(),

      if (!_isPersonnel) 'college_program': _programController.text.trim(),
      if (_isPersonnel) 'office': _programController.text.trim(),

      // if (!_isPersonnel)
      //   'gwa_last_semester': double.parse(_gwaController.text.trim()),
      // if (!_isPersonnel)
      //   'extracurricular_activities':
      //       _extracurricularController.text.trim().isEmpty
      //       ? null
      //       : _extracurricularController.text.trim(),
      'home_address_house_no': _houseNoController.text.trim().isEmpty
          ? null
          : _houseNoController.text.trim(),
      'home_address_street': _streetController.text.trim().isEmpty
          ? null
          : _streetController.text.trim(),
      'home_address_barangay': _barangayController.text.trim(),
      'home_address_city': _cityController.text.trim(),
      'home_address_province': _provinceController.text.trim(),

      'distance_from_campus': _distanceFromCampus,
      'monthly_family_income': _monthlyIncomeController.text.trim(),
      'intended_duration': _intendedDuration,
      'campus': _campus,
      if (semesterId != null) 'semester_id': semesterId,
    };

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LongTermSignatureScreen(formData: formData),
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        body: Center(child: CircularProgressIndicator()),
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
          'Long Term Borrowing Application',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ─────────────────────────────────────────────────────
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.redColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'APPLICATION FOR THE USE OF',
                      style: TextStyle(
                        color: AppTheme.whiteColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'UNIVERSITY BICYCLE',
                      style: TextStyle(
                        color: AppTheme.whiteColor,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 4),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _isPersonnel ? 'Personnel' : 'Student',
                        style: TextStyle(
                          color: AppTheme.whiteColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 24),

              // ── Personal Information ────────────────────────────────────────
              Text(
                'Personal Information',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              Text(
                'Information below is pre-filled from your profile but can be edited',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.darkColor.withOpacity(0.6),
                ),
              ),
              SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _lastNameController,
                      decoration: InputDecoration(
                        labelText: 'Last Name *',
                        hintText: 'Dela Cruz',
                        hintStyle: TextStyle(color: Colors.grey.shade300),
                      ),
                      validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _firstNameController,
                      decoration: InputDecoration(
                        labelText: 'First Name *',
                        hintText: 'Juan',
                        hintStyle: TextStyle(color: Colors.grey.shade300),
                      ),
                      validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16),

              TextFormField(
                controller: _middleNameController,
                decoration: InputDecoration(
                  labelText: 'Middle Name',
                  hintText: 'Santos',
                  hintStyle: TextStyle(color: Colors.grey.shade300),
                ),
              ),
              SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _schoolIdController,
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: _isPersonnel
                            ? 'Employee No. *'
                            : 'SR-Code *',
                        hintStyle: TextStyle(color: Colors.grey.shade300),

                        hintText: _isPersonnel ? 'E-001' : '22-12345',
                      ),
                      validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _sex,
                      decoration: InputDecoration(labelText: 'Sex *'),
                      items: ['Male', 'Female']
                          .map(
                            (s) => DropdownMenuItem(value: s, child: Text(s)),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _sex = v),
                      validator: (v) => v == null ? 'Required' : null,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16),

              GestureDetector(
                onTap: _selectDateOfBirth,
                child: AbsorbPointer(
                  child: TextFormField(
                    decoration: InputDecoration(
                      labelText: 'Date of Birth *',
                      hintText: _dateOfBirth == null
                          ? 'Tap to select'
                          : '${_dateOfBirth!.day}/${_dateOfBirth!.month}/${_dateOfBirth!.year}',
                      suffixIcon: Icon(Icons.calendar_today),
                      hintStyle: TextStyle(color: Colors.grey.shade300),
                    ),
                    controller: TextEditingController(
                      text: _dateOfBirth == null
                          ? ''
                          : '${_dateOfBirth!.day}/${_dateOfBirth!.month}/${_dateOfBirth!.year}',
                    ),
                  ),
                ),
              ),
              SizedBox(height: 16),

              TextFormField(
                controller: _phoneController,
                decoration: InputDecoration(
                  labelText: 'Phone Number *',
                  hintText: '+63 912 345 6789',
                  hintStyle: TextStyle(color: Colors.grey.shade300),
                ),
                keyboardType: TextInputType.phone,
                validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
              ),
              SizedBox(height: 16),

              TextFormField(
                controller: _emailController,
                readOnly: true, // ✅ ADDED
                decoration: InputDecoration(
                  labelText: 'Email Address *',
                  hintText: _isPersonnel
                      ? 'your.email@example.com'
                      : 'juan.delacruz@g.batstate-u.edu.ph',
                  hintStyle: TextStyle(color: Colors.grey.shade300),

                  filled: true, // optional (for visual cue)
                  fillColor: Colors.grey.shade100, // optional (read-only look)
                ),
                keyboardType: TextInputType.emailAddress,
                validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
              ),
              SizedBox(height: 16),

              TextFormField(
                controller: _programController,
                readOnly: true,
                decoration: InputDecoration(
                  labelText: _isPersonnel ? 'Office *' : 'College/Program *',
                  hintText: _isPersonnel
                      ? "e.g. Registrar's Office"
                      : 'BS Computer Engineering',
                  hintStyle: TextStyle(color: Colors.grey.shade300),
                ),

                validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
              ),
              SizedBox(height: 24),

              // ── Academic Information (Students only) ────────────────────────
              if (!_isPersonnel) ...[
                Text(
                  'Academic Information',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
                SizedBox(height: 16),
              ],

              // ── Present Home Address ────────────────────────────────────────
              Text(
                'Present Home Address',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _houseNoController,
                      decoration: InputDecoration(
                        labelText: 'House No.',
                        hintText: '123',
                        hintStyle: TextStyle(color: Colors.grey.shade300),
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _streetController,
                      decoration: InputDecoration(
                        labelText: 'Street Name',
                        hintText: 'Rizal Street',
                        hintStyle: TextStyle(color: Colors.grey.shade300),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16),

              TextFormField(
                controller: _barangayController,
                decoration: InputDecoration(
                  labelText: 'Barangay *',
                  hintText: 'Poblacion',
                  hintStyle: TextStyle(color: Colors.grey.shade300),
                ),
                validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
              ),
              SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _cityController,
                      decoration: InputDecoration(
                        labelText: 'Municipality/City *',
                        hintText: 'Batangas City',
                        hintStyle: TextStyle(color: Colors.grey.shade300),
                      ),
                      validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _provinceController,
                      decoration: InputDecoration(
                        labelText: 'Province *',
                        hintText: 'Batangas',
                        hintStyle: TextStyle(color: Colors.grey.shade300),
                      ),
                      validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 24),

              // ── Additional Information ──────────────────────────────────────
              Text(
                'Additional Information',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              SizedBox(height: 16),

              // Distance from campus — dynamically computed per campus
              _buildDistanceWidget(),
              SizedBox(height: 16),

              TextFormField(
                controller: _monthlyIncomeController,
                decoration: InputDecoration(
                  labelText: 'Monthly Family Income *',
                  hintText: '₱20,000',
                  prefixText: '₱ ',
                  hintStyle: TextStyle(color: Colors.grey.shade300),
                ),
                keyboardType: TextInputType.number,
                validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
              ),
              SizedBox(height: 16),

              // ── Intended Duration (read-only) ───────────────────────────────
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                  color: Colors.grey.shade50,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Intended Duration of Use',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppTheme.darkColor,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      _intendedDuration,
                      style: TextStyle(
                        fontSize: 16,
                        color: AppTheme.darkColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 32),

              // ── Continue Button ─────────────────────────────────────────────
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () async => await _proceedToSignature(),
                  child: Text(
                    'Continue to Signature',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  // ── Distance widget ─────────────────────────────────────────────────────────

  /// Builds the read-only "Distance from Campus" card.
  ///
  /// The distance is pre-computed in [_resolveDistance] during [_loadUserData]
  /// so the widget is purely presentational — no rebuilds or Provider calls
  /// needed here.
  Widget _buildDistanceWidget() {
    // Resolve the human-readable campus name for display.
    final campusLocation = CampusCoordinates.of(_campus);
    final campusLabel = campusLocation != null ? campusLocation.name : _campus;

    return Container(
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
        color: AppTheme.whiteColor,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Distance from Campus *',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: AppTheme.darkColor,
                ),
              ),
              if (campusLabel.isNotEmpty) ...[
                SizedBox(width: 6),
                Text(
                  '($campusLabel)',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.darkColor.withOpacity(0.6),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: 8),
          if (_calculatedDistance != null)
            Text(
              '${_calculatedDistance!.toStringAsFixed(2)} km',
              style: TextStyle(
                fontSize: 16,
                color: AppTheme.greenLightColor,
                fontWeight: FontWeight.w600,
              ),
            )
          else if (campusLocation == null && _campus.isNotEmpty)
            Text(
              'Campus "$_campus" is not recognised — '
              'please contact support.',
              style: TextStyle(color: AppTheme.redColor, fontSize: 13),
            )
          else
            Text(
              'Please set your home location in profile settings.',
              style: TextStyle(color: AppTheme.redColor, fontSize: 13),
            ),
        ],
      ),
    );
  }
}
