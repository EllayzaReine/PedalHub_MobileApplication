// // lib/screens/semestral/semestral_application_form_screen.dart
// import 'package:flutter/material.dart';
// import 'package:provider/provider.dart';
// import 'package:geolocator/geolocator.dart';
// import '../../config/app_theme.dart';
// import '../../providers/auth_provider.dart';
// import 'semestral_signature_screen.dart';

// class SemestralApplicationFormScreen extends StatefulWidget {
//   const SemestralApplicationFormScreen({Key? key}) : super(key: key);

//   @override
//   State<SemestralApplicationFormScreen> createState() =>
//       _SemestralApplicationFormScreenState();
// }

// class _SemestralApplicationFormScreenState
//     extends State<SemestralApplicationFormScreen> {
//   final _formKey = GlobalKey<FormState>();

//   // Controllers
//   final _lastNameController = TextEditingController();
//   final _firstNameController = TextEditingController();
//   final _middleNameController = TextEditingController();
//   final _srCodeController = TextEditingController();
//   final _phoneController = TextEditingController();
//   final _emailController = TextEditingController();
//   final _programController = TextEditingController();
//   final _gwaController = TextEditingController();
//   final _extracurricularController = TextEditingController();

//   // Address controllers
//   final _houseNoController = TextEditingController();
//   final _streetController = TextEditingController();
//   final _barangayController = TextEditingController();
//   final _cityController = TextEditingController();
//   final _provinceController = TextEditingController();

//   final _monthlyIncomeController = TextEditingController();
//   final _otherDurationController = TextEditingController();

//   String? _sex;
//   DateTime? _dateOfBirth;
//   String? _distanceFromCampus;
//   String _intendedDuration = 'One Semester';

//   bool _isLoading = true;

//   // ADD THIS METHOD HERE
//   double _calculateDistance(
//     double lat1,
//     double lng1,
//     double lat2,
//     double lng2,
//   ) {
//     return Geolocator.distanceBetween(lat1, lng1, lat2, lng2) /
//         1000; // Convert to km
//   }

//   @override
//   void initState() {
//     super.initState();
//     _loadUserData();
//   }

//   @override
//   void dispose() {
//     _lastNameController.dispose();
//     _firstNameController.dispose();
//     _middleNameController.dispose();
//     _srCodeController.dispose();
//     _phoneController.dispose();
//     _emailController.dispose();
//     _programController.dispose();
//     _gwaController.dispose();
//     _extracurricularController.dispose();
//     _houseNoController.dispose();
//     _streetController.dispose();
//     _barangayController.dispose();
//     _cityController.dispose();
//     _provinceController.dispose();
//     _monthlyIncomeController.dispose();
//     _otherDurationController.dispose();
//     super.dispose();
//   }

//   Future<void> _loadUserData() async {
//     final authProvider = Provider.of<AuthProvider>(context, listen: false);
//     final user = authProvider.currentUser;

//     if (user != null) {
//       // Split full name
//       final nameParts = user.fullName.split(' ');
//       if (nameParts.length >= 2) {
//         _firstNameController.text = nameParts[0];
//         _lastNameController.text = nameParts[nameParts.length - 1];
//         if (nameParts.length >= 3) {
//           _middleNameController.text = nameParts[1];
//         }
//       }

//       _srCodeController.text = user.srCode ?? '';
//       _sex = user.sex;
//       _dateOfBirth = user.birthday;
//       _phoneController.text = user.phoneNumber ?? '';
//       _emailController.text = user.email;
//       _programController.text = user.program ?? '';

//       // Parse address
//       if (user.locationAddress != null) {
//         final addressParts = user.locationAddress!.split(',');
//         if (addressParts.isNotEmpty) {
//           _houseNoController.text = addressParts[0].trim();
//         }
//         if (addressParts.length > 1) {
//           _streetController.text = addressParts[1].trim();
//         }
//         if (addressParts.length > 2) {
//           _barangayController.text = addressParts[2].trim();
//         }
//         if (addressParts.length > 3) {
//           _cityController.text = addressParts[3].trim();
//         }
//         if (addressParts.length > 4) {
//           _provinceController.text = addressParts[4].trim();
//         }
//       }
//     }

//     setState(() => _isLoading = false);
//   }

//   Future<void> _selectDateOfBirth() async {
//     final DateTime? picked = await showDatePicker(
//       context: context,
//       initialDate: _dateOfBirth ?? DateTime(2000),
//       firstDate: DateTime(1950),
//       lastDate: DateTime.now(),
//       builder: (context, child) {
//         return Theme(
//           data: Theme.of(context).copyWith(
//             colorScheme: ColorScheme.light(
//               primary: AppTheme.redColor,
//               onPrimary: AppTheme.whiteColor,
//             ),
//           ),
//           child: child!,
//         );
//       },
//     );
//     if (picked != null) setState(() => _dateOfBirth = picked);
//   }

//   void _proceedToSignature() {
//     if (!_formKey.currentState!.validate()) return;

//     if (_sex == null) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Please select your sex'),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//       return;
//     }

//     if (_dateOfBirth == null) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Please select your date of birth'),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//       return;
//     }

//     if (_distanceFromCampus == null || _distanceFromCampus!.isEmpty) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text(
//             'Distance could not be calculated. Please set your location in profile.',
//           ),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//       return;
//     }

//     // ✅ FIX: Proper null handling for all fields
//     final formData = {
//       'last_name': _lastNameController.text.trim(),
//       'first_name': _firstNameController.text.trim(),
//       'middle_name': _middleNameController.text.trim().isEmpty
//           ? null
//           : _middleNameController.text.trim(),
//       'sr_code': _srCodeController.text.trim(),
//       'sex': _sex,
//       'date_of_birth': _dateOfBirth!.toIso8601String(),
//       'phone_number': _phoneController.text.trim(),
//       'email_address': _emailController.text.trim(),
//       'college_program': _programController.text.trim(),

//       // ✅ Parse GWA as double or null
//       'gwa_last_semester': double.parse(_gwaController.text.trim()),

//       'extracurricular_activities':
//           _extracurricularController.text.trim().isEmpty
//           ? null
//           : _extracurricularController.text.trim(),

//       'home_address_house_no': _houseNoController.text.trim().isEmpty
//           ? null
//           : _houseNoController.text.trim(),
//       'home_address_street': _streetController.text.trim().isEmpty
//           ? null
//           : _streetController.text.trim(),
//       'home_address_barangay': _barangayController.text.trim(),
//       'home_address_city': _cityController.text.trim(),
//       'home_address_province': _provinceController.text.trim(),
//       'distance_from_campus': _distanceFromCampus,
//       'monthly_family_income': _monthlyIncomeController.text.trim(),
//       'intended_duration': _intendedDuration,
//       'intended_duration_other': _otherDurationController.text.trim().isEmpty
//           ? null
//           : _otherDurationController.text.trim(),
//     };

//     // Navigate to signature screen
//     Navigator.push(
//       context,
//       MaterialPageRoute(
//         builder: (context) => SemestralSignatureScreen(formData: formData),
//       ),
//     );
//   }

//   @override
//   Widget build(BuildContext context) {
//     if (_isLoading) {
//       return Scaffold(
//         backgroundColor: AppTheme.whiteColor,
//         body: Center(child: CircularProgressIndicator()),
//       );
//     }

//     return Scaffold(
//       backgroundColor: AppTheme.whiteColor,
//       appBar: AppBar(
//         backgroundColor: AppTheme.whiteColor,
//         elevation: 0,
//         leading: IconButton(
//           icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
//           onPressed: () => Navigator.pop(context),
//         ),
//         title: Text(
//           'Semestral Borrowing Application',
//           style: TextStyle(
//             color: AppTheme.darkColor,
//             fontSize: 18,
//             fontWeight: FontWeight.bold,
//           ),
//         ),
//       ),
//       body: SingleChildScrollView(
//         padding: EdgeInsets.all(20),
//         child: Form(
//           key: _formKey,
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               // Header
//               Container(
//                 padding: EdgeInsets.all(16),
//                 decoration: BoxDecoration(
//                   color: AppTheme.redColor,
//                   borderRadius: BorderRadius.circular(12),
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       'APPLICATION FOR THE USE OF',
//                       style: TextStyle(
//                         color: AppTheme.whiteColor,
//                         fontSize: 12,
//                         fontWeight: FontWeight.w600,
//                       ),
//                     ),
//                     Text(
//                       'UNIVERSITY BICYCLE',
//                       style: TextStyle(
//                         color: AppTheme.whiteColor,
//                         fontSize: 20,
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//               SizedBox(height: 24),

//               Text(
//                 'Personal Information',
//                 style: TextStyle(
//                   fontSize: 18,
//                   fontWeight: FontWeight.bold,
//                   color: AppTheme.darkColor,
//                 ),
//               ),
//               Text(
//                 'Information below is pre-filled from your profile but can be edited',
//                 style: TextStyle(
//                   fontSize: 12,
//                   color: AppTheme.darkColor.withOpacity(0.6),
//                 ),
//               ),
//               SizedBox(height: 16),

//               // Name Fields
//               Row(
//                 children: [
//                   Expanded(
//                     child: TextFormField(
//                       controller: _lastNameController,
//                       decoration: InputDecoration(
//                         labelText: 'Last Name *',
//                         hintText: 'Dela Cruz',
//                       ),
//                       validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
//                     ),
//                   ),
//                   SizedBox(width: 12),
//                   Expanded(
//                     child: TextFormField(
//                       controller: _firstNameController,
//                       decoration: InputDecoration(
//                         labelText: 'First Name *',
//                         hintText: 'Juan',
//                       ),
//                       validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
//                     ),
//                   ),
//                 ],
//               ),
//               SizedBox(height: 16),

//               TextFormField(
//                 controller: _middleNameController,
//                 decoration: InputDecoration(
//                   labelText: 'Middle Name',
//                   hintText: 'Santos',
//                 ),
//               ),
//               SizedBox(height: 16),

//               // SR Code and Sex
//               Row(
//                 children: [
//                   Expanded(
//                     child: TextFormField(
//                       controller: _srCodeController,
//                       decoration: InputDecoration(
//                         labelText: 'SR-Code *',
//                         hintText: '22-12345',
//                       ),
//                       validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
//                     ),
//                   ),
//                   SizedBox(width: 12),
//                   Expanded(
//                     child: DropdownButtonFormField<String>(
//                       value: _sex,
//                       decoration: InputDecoration(labelText: 'Sex *'),
//                       items: ['Male', 'Female']
//                           .map(
//                             (s) => DropdownMenuItem(value: s, child: Text(s)),
//                           )
//                           .toList(),
//                       onChanged: (v) => setState(() => _sex = v),
//                       validator: (v) => v == null ? 'Required' : null,
//                     ),
//                   ),
//                 ],
//               ),
//               SizedBox(height: 16),

//               // Date of Birth
//               GestureDetector(
//                 onTap: _selectDateOfBirth,
//                 child: AbsorbPointer(
//                   child: TextFormField(
//                     decoration: InputDecoration(
//                       labelText: 'Date of Birth *',
//                       hintText: _dateOfBirth == null
//                           ? 'Tap to select'
//                           : '${_dateOfBirth!.day}/${_dateOfBirth!.month}/${_dateOfBirth!.year}',
//                       suffixIcon: Icon(Icons.calendar_today),
//                     ),
//                     controller: TextEditingController(
//                       text: _dateOfBirth == null
//                           ? ''
//                           : '${_dateOfBirth!.day}/${_dateOfBirth!.month}/${_dateOfBirth!.year}',
//                     ),
//                   ),
//                 ),
//               ),
//               SizedBox(height: 16),

//               // Phone and Email
//               TextFormField(
//                 controller: _phoneController,
//                 decoration: InputDecoration(
//                   labelText: 'Phone Number *',
//                   hintText: '+63 912 345 6789',
//                 ),
//                 keyboardType: TextInputType.phone,
//                 validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
//               ),
//               SizedBox(height: 16),

//               TextFormField(
//                 controller: _emailController,
//                 decoration: InputDecoration(
//                   labelText: 'Email Address *',
//                   hintText: 'juan.delacruz@g.batstate-u.edu.ph',
//                 ),
//                 keyboardType: TextInputType.emailAddress,
//                 validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
//               ),
//               SizedBox(height: 16),

//               // Program
//               TextFormField(
//                 controller: _programController,
//                 decoration: InputDecoration(
//                   labelText: 'College/Program *',
//                   hintText: 'BS Computer Engineering',
//                 ),
//                 validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
//               ),
//               SizedBox(height: 24),

//               // Academic Information
//               Text(
//                 'Academic Information',
//                 style: TextStyle(
//                   fontSize: 18,
//                   fontWeight: FontWeight.bold,
//                   color: AppTheme.darkColor,
//                 ),
//               ),
//               SizedBox(height: 16),

//               TextFormField(
//                 controller: _gwaController,
//                 decoration: InputDecoration(
//                   labelText: 'GWA Last Semester *',
//                   hintText: '1.50',
//                 ),
//                 keyboardType: TextInputType.numberWithOptions(decimal: true),
//                 validator: (v) {
//                   if (v?.isEmpty ?? true) return 'Required';
//                   final gwa = double.tryParse(v!);
//                   if (gwa == null) return 'Invalid GWA';
//                   if (gwa < 1.0 || gwa > 5.0)
//                     return 'GWA must be between 1.0 and 5.0';
//                   return null;
//                 },
//               ),
//               SizedBox(height: 16),

//               TextFormField(
//                 controller: _extracurricularController,
//                 decoration: InputDecoration(
//                   labelText: 'Extracurricular Activities (Optional)',
//                   hintText: 'Student Council, Basketball Team, etc.',
//                 ),
//                 maxLines: 2,
//               ),
//               SizedBox(height: 24),

//               // Home Address
//               Text(
//                 'Present Home Address',
//                 style: TextStyle(
//                   fontSize: 18,
//                   fontWeight: FontWeight.bold,
//                   color: AppTheme.darkColor,
//                 ),
//               ),
//               SizedBox(height: 16),

//               Row(
//                 children: [
//                   Expanded(
//                     child: TextFormField(
//                       controller: _houseNoController,
//                       decoration: InputDecoration(
//                         labelText: 'House No.',
//                         hintText: '123',
//                       ),
//                     ),
//                   ),
//                   SizedBox(width: 12),
//                   Expanded(
//                     flex: 2,
//                     child: TextFormField(
//                       controller: _streetController,
//                       decoration: InputDecoration(
//                         labelText: 'Street Name',
//                         hintText: 'Rizal Street',
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//               SizedBox(height: 16),

//               TextFormField(
//                 controller: _barangayController,
//                 decoration: InputDecoration(
//                   labelText: 'Barangay *',
//                   hintText: 'Poblacion',
//                 ),
//                 validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
//               ),
//               SizedBox(height: 16),

//               Row(
//                 children: [
//                   Expanded(
//                     child: TextFormField(
//                       controller: _cityController,
//                       decoration: InputDecoration(
//                         labelText: 'Municipality/City *',
//                         hintText: 'Batangas City',
//                       ),
//                       validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
//                     ),
//                   ),
//                   SizedBox(width: 12),
//                   Expanded(
//                     child: TextFormField(
//                       controller: _provinceController,
//                       decoration: InputDecoration(
//                         labelText: 'Province *',
//                         hintText: 'Batangas',
//                       ),
//                       validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
//                     ),
//                   ),
//                 ],
//               ),
//               SizedBox(height: 24),

//               // Additional Information
//               Text(
//                 'Additional Information',
//                 style: TextStyle(
//                   fontSize: 18,
//                   fontWeight: FontWeight.bold,
//                   color: AppTheme.darkColor,
//                 ),
//               ),
//               SizedBox(height: 16),

//               // Calculate distance
//               Builder(
//                 builder: (context) {
//                   final authProvider = Provider.of<AuthProvider>(
//                     context,
//                     listen: false,
//                   );
//                   final user = authProvider.currentUser;

//                   double? calculatedDistance;
//                   if (user?.locationLat != null && user?.locationLng != null) {
//                     calculatedDistance = _calculateDistance(
//                       13.7565,
//                       121.0583, // BatStateU coordinates
//                       user!.locationLat!,
//                       user.locationLng!,
//                     );
//                     // Store distance for form submission
//                     _distanceFromCampus = calculatedDistance.toString();
//                   }

//                   return Container(
//                     padding: EdgeInsets.all(12),
//                     decoration: BoxDecoration(
//                       border: Border.all(color: Colors.grey.shade300),
//                       borderRadius: BorderRadius.circular(8),
//                       color: AppTheme.whiteColor,
//                     ),
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         Text(
//                           'Distance from Campus *',
//                           style: TextStyle(
//                             fontWeight: FontWeight.bold,
//                             fontSize: 14,
//                             color: AppTheme.darkColor,
//                           ),
//                         ),
//                         SizedBox(height: 8),
//                         if (calculatedDistance != null)
//                           Text(
//                             '${calculatedDistance.toStringAsFixed(2)} km',
//                             style: TextStyle(
//                               fontSize: 16,
//                               color: AppTheme.greenLightColor,
//                               fontWeight: FontWeight.w600,
//                             ),
//                           )
//                         else
//                           Text(
//                             'Please set your location in profile settings',
//                             style: TextStyle(
//                               color: AppTheme.redColor,
//                               fontSize: 13,
//                             ),
//                           ),
//                       ],
//                     ),
//                   );
//                 },
//               ),
//               SizedBox(height: 16),

//               TextFormField(
//                 controller: _monthlyIncomeController,
//                 decoration: InputDecoration(
//                   labelText: 'Monthly Family Income *',
//                   hintText: '₱20,000',
//                   prefixText: '₱ ',
//                 ),
//                 keyboardType: TextInputType.number,
//                 validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
//               ),
//               SizedBox(height: 16),

//               Text(
//                 'Intended Duration of Use *',
//                 style: TextStyle(
//                   fontSize: 14,
//                   fontWeight: FontWeight.w600,
//                   color: AppTheme.darkColor,
//                 ),
//               ),
//               SizedBox(height: 8),

//               RadioListTile<String>(
//                 title: Text('One Semester'),
//                 value: 'One Semester',
//                 groupValue: _intendedDuration,
//                 onChanged: (v) => setState(() => _intendedDuration = v!),
//                 activeColor: AppTheme.redColor,
//               ),

//               RadioListTile<String>(
//                 title: Row(
//                   children: [
//                     Text('Other: '),
//                     Expanded(
//                       child: TextFormField(
//                         controller: _otherDurationController,
//                         decoration: InputDecoration(
//                           hintText: 'Specify duration',
//                           isDense: true,
//                         ),
//                         enabled: _intendedDuration == 'Other',
//                       ),
//                     ),
//                   ],
//                 ),
//                 value: 'Other',
//                 groupValue: _intendedDuration,
//                 onChanged: (v) => setState(() => _intendedDuration = v!),
//                 activeColor: AppTheme.redColor,
//               ),

//               SizedBox(height: 32),

//               // Continue Button
//               SizedBox(
//                 width: double.infinity,
//                 height: 50,
//                 child: ElevatedButton(
//                   onPressed: _proceedToSignature,
//                   child: Text(
//                     'Continue to Signature',
//                     style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
//                   ),
//                 ),
//               ),
//               SizedBox(height: 20),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }
