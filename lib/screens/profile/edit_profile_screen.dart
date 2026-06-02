import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:io';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({Key? key}) : super(key: key);

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _srCodeController = TextEditingController();
  final _employeeNoController = TextEditingController();

  DateTime? _selectedBirthday;
  DateTime? _selectedStartDate; // View-only for staff
  File? _profileImage;
  String? _profileImageUrl;
  double? _latitude;
  double? _longitude;
  String? _selectedProgram;
  String? _selectedFieldOfWork;
  String? _selectedCivilStatus;

  String? _selectedSex;
  int? _selectedAge;
  String? _phoneNumber;
  bool _isSaving = false;
  GoogleMapController? _mapController;
  LatLng? _selectedLocation;
  String _userType = '';

  // Student Programs List
  final List<String> _studentPrograms = [
    'BS Aerospace Engineering',
    'BS Automotive Engineering',
    'BS Biomedical Engineering',
    'BS Ceramics Engineering',
    'BS Chemical Engineering',
    'BS Civil Engineering',
    'BS Computer Engineering',
    'BS Electrical Engineering',
    'BS Electronics Engineering',
    'BS Food Engineering',
    'BS Geodetic Engineering',
    'BS Industrial Engineering',
    'BS Instrumentation and Control Engineering',
    'BS Mechanical Engineering',
    'BS Mechatronics Engineering',
    'BS Metallurgical Engineering',
    'BS Naval Architecture and Marine Engineering',
    'BS Petroleum Engineering',
    'BS Sanitary Engineering',
    'BS Transportation Engineering',
    'B Automotive Engineering Technology',
    'B Civil Engineering Technology',
    'B Computer Engineering Technology',
    'B Drafting Engineering Technology',
    'B Electrical Engineering Technology',
    'B Electronics Engineering Technology',
    'B Food Engineering Technology',
    'B Instrumentation and Control Engineering Technology',
    'B Mechanical Engineering Technology',
    'B Mechatronics Engineering Technology',
    'B Welding and Fabrication Engineering Technology',
    'BS Computer Science',
    'BS Information Technology',
    'BS Architecture',
    'BS Interior Design',
    'B Fine Arts and Design',
  ];

  // Staff Fields List
  final List<String> _staffFields = [
    'Internal Audit',
    'Quality Assurance Management',
    'Sustainable Development',
    'Faculty and Staff - College of Engineering',
    'Faculty and Staff - College of Architecture, Fine Arts, and Design',
    'Faculty and Staff - College of Engineering Technology',
    'Faculty and Staff - College of Informatics and Computing Sciences',
    'Faculty and Staff - General Education',
    'Registration Services',
    'Library Services',
    'Health Services',
    'Testing and Admission',
    'On the Job Training',
    'Student Organization',
    'Guidance and Counselling',
    'Student Discipline',
    'NSTP',
    'Culture and Arts',
    'Sports Development',
    'Scholarship and Financial Assistance',
    'Human Resource Management',
    'Records Management',
    'Procurement',
    'Property and Supply',
    'Project and Facility Management',
    'General Services',
    'Environmental Management Unit',
    'Budget',
    'Cashiering',
    'Accounting',
    'Disbursing Officer',
    'Pollution Control Officer',
    'Research',
    'Extension Services',
    'ICT Services',
    'Planning and Development',
    'External Affairs',
    'Resource Generation',
  ];

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  void _loadUserData() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.currentUser;

    if (user != null) {
      _nameController.text = user.fullName;
      _addressController.text = user.locationAddress ?? '';
      _profileImageUrl = user.profilePicUrl;
      _selectedBirthday = user.birthday;
      _selectedAge = user.age;
      _selectedCivilStatus = user.civilStatus;

      _selectedSex = user.sex;
      _phoneNumber = user.phoneNumber;
      _latitude = user.locationLat;
      _longitude = user.locationLng;
      _userType = user.userType;

      if (_latitude != null && _longitude != null) {
        _selectedLocation = LatLng(_latitude!, _longitude!);
      } else {
        _selectedLocation = LatLng(13.7565, 121.0583); // Default
      }

      if (user.userType == 'student') {
        _selectedProgram = user.program;
        _srCodeController.text = user.srCode ?? '';
      } else {
        _selectedFieldOfWork = user.fieldOfWork;
        _employeeNoController.text = user.employeeNo ?? '';
        _selectedStartDate = user.startDate; // Load start date (view-only)
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _srCodeController.dispose();
    _employeeNoController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );

    if (pickedFile != null) {
      setState(() {
        _profileImage = File(pickedFile.path);
        _profileImageUrl = null;
      });
    }
  }

  void _showMapPicker() {
    final searchController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          height: MediaQuery.of(context).size.height,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Select Location Coordinates',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close),
                      onPressed: () {
                        searchController.dispose();
                        Navigator.pop(context);
                      },
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: TextFormField(
                  controller: searchController,
                  decoration: InputDecoration(
                    hintText: 'Search location to navigate map',
                    prefixIcon: Icon(
                      Icons.search,
                      color: AppTheme.greenLightColor,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(Icons.clear),
                      onPressed: () => searchController.clear(),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onFieldSubmitted: (value) async {
                    if (value.isEmpty) return;
                    try {
                      List<Location> locations = await locationFromAddress(
                        value,
                      );
                      if (locations.isNotEmpty) {
                        final pos = LatLng(
                          locations[0].latitude,
                          locations[0].longitude,
                        );
                        setModalState(() {
                          _selectedLocation = pos;
                          _latitude = pos.latitude;
                          _longitude = pos.longitude;
                        });
                        _mapController?.animateCamera(
                          CameraUpdate.newLatLngZoom(pos, 18),
                        );
                      }
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Location not found. Try another search term.',
                          ),
                          backgroundColor: AppTheme.redColor,
                        ),
                      );
                    }
                  },
                ),
              ),
              if (_selectedLocation != null)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.greenLightColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.location_on,
                          color: AppTheme.redColor,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Lat: ${_selectedLocation!.latitude.toStringAsFixed(6)}, '
                            'Lng: ${_selectedLocation!.longitude.toStringAsFixed(6)}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: GoogleMap(
                  gestureRecognizers: {
                    Factory<OneSequenceGestureRecognizer>(
                      () => EagerGestureRecognizer(),
                    ),
                  },
                  initialCameraPosition: CameraPosition(
                    target: _selectedLocation ?? LatLng(13.7565, 121.0583),
                    zoom: 17,
                  ),
                  mapType: MapType.hybrid,
                  onMapCreated: (controller) => _mapController = controller,
                  onTap: (position) {
                    setModalState(() {
                      _selectedLocation = position;
                      _latitude = position.latitude;
                      _longitude = position.longitude;
                    });
                  },
                  markers: _selectedLocation != null
                      ? {
                          Marker(
                            markerId: MarkerId('selected'),
                            position: _selectedLocation!,
                            icon: BitmapDescriptor.defaultMarkerWithHue(
                              BitmapDescriptor.hueRed,
                            ),
                          ),
                        }
                      : {},
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _selectedLocation != null
                        ? () {
                            setState(() {
                              _latitude = _selectedLocation!.latitude;
                              _longitude = _selectedLocation!.longitude;
                            });
                            searchController.dispose();
                            Navigator.pop(context);
                          }
                        : null,
                    child: Text('Confirm Coordinates'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _selectBirthday() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedBirthday ?? DateTime(2000),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: AppTheme.redColor,
              onPrimary: AppTheme.whiteColor,
              surface: AppTheme.whiteColor,
              onSurface: AppTheme.darkColor,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final today = DateTime.now();
      int age = today.year - picked.year;
      if (today.month < picked.month ||
          (today.month == picked.month && today.day < picked.day)) {
        age--;
      }
      setState(() {
        _selectedBirthday = picked;
        _selectedAge = age;
      });
    }
  }

  Future<String?> _uploadProfilePicture() async {
    if (_profileImage == null) return _profileImageUrl;

    try {
      final bytes = await _profileImage!.readAsBytes();
      final fileExt = _profileImage!.path.split('.').last;
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.$fileExt';
      final filePath = 'profile-pictures/$fileName';

      await SupabaseConfig.client.storage
          .from('profile-pictures')
          .uploadBinary(filePath, bytes);

      final publicUrl = SupabaseConfig.client.storage
          .from('profile-pictures')
          .getPublicUrl(filePath);

      return publicUrl;
    } catch (e) {
      print('Error uploading image: $e');
      return null;
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedBirthday == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please select your birthday'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final imageUrl = await _uploadProfilePicture();
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = SupabaseConfig.client.auth.currentUser?.id;

      if (userId == null) throw Exception('User not authenticated');

      final userData = {
        'id': userId,
        'full_name': _nameController.text.trim(),
        'profile_pic_url': imageUrl,
        'birthday': _selectedBirthday!.toIso8601String(),
        'sex': _selectedSex,
        'civil_status': _selectedCivilStatus,
        'age': _selectedAge,
        'phone_number': _phoneNumber,
        'location_lat': _latitude,
        'location_lng': _longitude,
        'location_address': _addressController.text.trim(),
      };

      if (_userType == 'student') {
        userData['program'] = _selectedProgram;
        userData['sr_code'] = _srCodeController.text.trim();
      } else {
        userData['field_of_work'] = _selectedFieldOfWork;
        userData['employee_no'] = _employeeNoController.text.trim();
        // Note: start_date is NOT included here (view-only)
      }

      final success = await authProvider.updateUserProfile(userData);

      setState(() => _isSaving = false);

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Profile updated successfully'),
            backgroundColor: AppTheme.greenLightColor,
          ),
        );
        Navigator.pop(context);
      } else {
        throw Exception('Failed to update profile');
      }
    } catch (e) {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: ${e.toString()}'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Edit Profile',
          style: TextStyle(color: AppTheme.darkColor),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                // Profile Picture
                Center(
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 60,
                        backgroundColor: AppTheme.greenLightColor,
                        backgroundImage: _profileImage != null
                            ? FileImage(_profileImage!)
                            : (_profileImageUrl != null
                                      ? NetworkImage(_profileImageUrl!)
                                      : null)
                                  as ImageProvider?,
                        child: _profileImage == null && _profileImageUrl == null
                            ? Icon(
                                Icons.person,
                                size: 60,
                                color: AppTheme.whiteColor,
                              )
                            : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: _pickImage,
                          child: Container(
                            padding: EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.redColor,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.camera_alt,
                              size: 20,
                              color: AppTheme.whiteColor,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 32),

                // Name
                TextFormField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: 'Full Name',
                    prefixIcon: Icon(
                      Icons.person_outline,
                      color: AppTheme.greenLightColor,
                    ),
                  ),
                  validator: (value) => value == null || value.isEmpty
                      ? 'Please enter your name'
                      : null,
                ),
                SizedBox(height: 20),

                // Sex
                DropdownButtonFormField<String>(
                  value: _selectedSex,
                  decoration: InputDecoration(
                    labelText: 'Sex',
                    prefixIcon: Icon(
                      Icons.wc_outlined,
                      color: AppTheme.greenLightColor,
                    ),
                  ),
                  items: ['Male', 'Female'].map((sex) {
                    return DropdownMenuItem(value: sex, child: Text(sex));
                  }).toList(),
                  onChanged: (value) => setState(() => _selectedSex = value),
                ),
                SizedBox(height: 20),

                // Civil Status
                DropdownButtonFormField<String>(
                  value: _selectedCivilStatus,
                  decoration: InputDecoration(
                    labelText: 'Civil Status',
                    prefixIcon: Icon(
                      Icons.family_restroom_outlined,
                      color: AppTheme.greenLightColor,
                    ),
                  ),
                  items:
                      [
                        'Single',
                        'Married',
                        'Widowed',
                        'Divorced',
                        'Separated',
                      ].map((status) {
                        return DropdownMenuItem(
                          value: status,
                          child: Text(status),
                        );
                      }).toList(),
                  onChanged: (value) =>
                      setState(() => _selectedCivilStatus = value),
                ),
                SizedBox(height: 20),

                // Phone Number
                IntlPhoneField(
                  decoration: InputDecoration(
                    labelText: 'Phone Number',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppTheme.greenLightColor),
                    ),
                  ),
                  initialCountryCode: 'PH',
                  initialValue: _phoneNumber?.replaceAll('+63', ''),
                  onChanged: (phone) => _phoneNumber = phone.completeNumber,
                ),
                SizedBox(height: 20),

                // Birthday
                GestureDetector(
                  onTap: _selectBirthday,
                  child: AbsorbPointer(
                    child: TextFormField(
                      decoration: InputDecoration(
                        labelText: 'Birthday',
                        prefixIcon: Icon(
                          Icons.cake_outlined,
                          color: AppTheme.greenLightColor,
                        ),
                        hintText: _selectedBirthday == null
                            ? 'Tap to select birthday'
                            : '${_selectedBirthday!.day}/${_selectedBirthday!.month}/${_selectedBirthday!.year}',
                      ),
                      controller: TextEditingController(
                        text: _selectedBirthday == null
                            ? ''
                            : '${_selectedBirthday!.day}/${_selectedBirthday!.month}/${_selectedBirthday!.year}',
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 20),

                // Age
                // Age (auto-calculated, read-only)
                TextFormField(
                  controller: TextEditingController(
                    text: _selectedAge?.toString() ?? '',
                  ),
                  enabled: false,
                  decoration: InputDecoration(
                    labelText: 'Age (auto-calculated)',
                    prefixIcon: Icon(
                      Icons.calendar_today_outlined,
                      color: AppTheme.greenLightColor,
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: AppTheme.greenLightColor.withOpacity(0.4),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 20),

                // Start Date (VIEW-ONLY for STAFF)
                if (_userType == 'personnel' && _selectedStartDate != null) ...[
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
                          Icons.work_history_outlined,
                          color: AppTheme.greenLightColor,
                        ),
                        SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Employment Start Date (Cannot be edited)',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.darkColor.withOpacity(0.6),
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                '${_selectedStartDate!.day}/${_selectedStartDate!.month}/${_selectedStartDate!.year}',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.darkColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.lock_outline,
                          color: AppTheme.darkColor.withOpacity(0.4),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 20),
                ],

                // Student/Staff Specific Fields
                if (_userType == 'student') ...[
                  TextFormField(
                    controller: _srCodeController,
                    decoration: InputDecoration(
                      labelText: 'SR-Code',
                      prefixIcon: Icon(
                        Icons.badge_outlined,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                  ),
                  SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    value: _selectedProgram,
                    decoration: InputDecoration(
                      labelText: 'Program',
                      prefixIcon: Icon(
                        Icons.school_outlined,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                    isExpanded: true,
                    items: _studentPrograms.map((program) {
                      return DropdownMenuItem(
                        value: program,
                        child: Text(program, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (value) =>
                        setState(() => _selectedProgram = value),
                  ),
                ],

                if (_userType == 'personnel') ...[
                  TextFormField(
                    controller: _employeeNoController,
                    decoration: InputDecoration(
                      labelText: 'Employee No.',
                      prefixIcon: Icon(
                        Icons.badge_outlined,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                  ),
                  SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    value: _selectedFieldOfWork,
                    decoration: InputDecoration(
                      labelText: 'Field of Work',
                      prefixIcon: Icon(
                        Icons.work_outline,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                    isExpanded: true,
                    items: _staffFields.map((field) {
                      return DropdownMenuItem(
                        value: field,
                        child: Text(field, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (value) =>
                        setState(() => _selectedFieldOfWork = value),
                  ),
                ],
                SizedBox(height: 20),

                // Address
                TextFormField(
                  controller: _addressController,
                  decoration: InputDecoration(
                    labelText: 'Complete Address',
                    prefixIcon: Icon(
                      Icons.home_outlined,
                      color: AppTheme.greenLightColor,
                    ),
                  ),
                  maxLines: 2,
                ),
                SizedBox(height: 20),

                // Map Coordinates
                Container(
                  padding: EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.whiteColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.greenLightColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            color: AppTheme.redColor,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'GPS Coordinates',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 12),
                      if (_latitude != null && _longitude != null)
                        Text(
                          'Lat: ${_latitude!.toStringAsFixed(6)}\nLng: ${_longitude!.toStringAsFixed(6)}',
                          style: TextStyle(
                            fontSize: 13,
                            fontFamily: 'monospace',
                          ),
                        ),
                      SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _showMapPicker,
                          icon: Icon(Icons.satellite_alt),
                          label: Text('Select on Satellite Map'),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: AppTheme.redColor),
                            foregroundColor: AppTheme.redColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 32),

                // Save Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _saveProfile,
                    child: _isSaving
                        ? SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: AppTheme.whiteColor,
                              strokeWidth: 2,
                            ),
                          )
                        : Text('Save Changes', style: TextStyle(fontSize: 16)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
