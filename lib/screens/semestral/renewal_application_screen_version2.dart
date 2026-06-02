// lib/screens/semestral/renewal_application_screen.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_theme.dart';
import 'renewal_signature_screen_version2.dart';

class RenewalApplicationScreenVersion2 extends StatefulWidget {
  final int sessionId;
  final int applicationId;
  final String bikeNumber;
  final DateTime endDate;
  final bool isPersonnel;

  const RenewalApplicationScreenVersion2({
    Key? key,
    required this.sessionId,
    required this.applicationId,
    required this.bikeNumber,
    required this.endDate,
    required this.isPersonnel,
  }) : super(key: key);

  @override
  State<RenewalApplicationScreenVersion2> createState() =>
      _RenewalApplicationScreenState();
}

class _RenewalApplicationScreenState
    extends State<RenewalApplicationScreenVersion2> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = true;

  // ── Pre-filled editable controllers ──────────────────────────────────────
  final _lastNameController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _middleNameController = TextEditingController();
  final _idNumberController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _programController = TextEditingController();

  // Address
  final _houseNoController = TextEditingController();
  final _streetController = TextEditingController();
  final _barangayController = TextEditingController();
  final _cityController = TextEditingController();
  final _provinceController = TextEditingController();

  final _monthlyIncomeController = TextEditingController();

  // Read-only
  String _campus = '';
  String? _sex;
  DateTime? _dateOfBirth;
  String _distanceFromCampus = '';

  @override
  void initState() {
    super.initState();
    _loadApplicantData();
  }

  @override
  void dispose() {
    _lastNameController.dispose();
    _firstNameController.dispose();
    _middleNameController.dispose();
    _idNumberController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _programController.dispose();

    _houseNoController.dispose();
    _streetController.dispose();
    _barangayController.dispose();
    _cityController.dispose();
    _provinceController.dispose();
    _monthlyIncomeController.dispose();
    super.dispose();
  }

  // ── Load from borrowing_applications ─────────────────────────────────────
  Future<void> _loadApplicantData() async {
    try {
      final data = await Supabase.instance.client
          .from('borrowing_applications_version2')
          .select(
            'first_name, last_name, middle_name, id_no, '
            'sex, date_of_birth, phone_number, email_address, '
            'college_office, '
            'house_no, street_name, '
            'barangay, municipality, province, '
            'distance_from_campus, family_income, campus',
          )
          .eq('id', widget.applicationId)
          .maybeSingle();

      // ⚠️ If no record found
      if (data == null) {
        debugPrint('❌ No application found for ID: ${widget.applicationId}');
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      // ── Prefill controllers ─────────────────────────────
      _lastNameController.text = data['last_name'] ?? '';
      _firstNameController.text = data['first_name'] ?? '';
      _middleNameController.text = data['middle_name'] ?? '';

      _idNumberController.text = (data['id_no']).toString();

      _emailController.text = data['email_address'] ?? '';
      _phoneController.text = data['phone_number'] ?? '';

      _programController.text = (data['college_office']).toString();

      // ── Address ─────────────────────────────────────────
      _houseNoController.text = data['house_no'] ?? '';
      _streetController.text = data['street_name'] ?? '';
      _barangayController.text = data['barangay'] ?? '';
      _cityController.text = data['municipality'] ?? '';
      _provinceController.text = data['province'] ?? '';

      // ── Other info ──────────────────────────────────────
      _monthlyIncomeController.text = data['family_income']?.toString() ?? '';

      _distanceFromCampus = data['distance_from_campus']?.toString() ?? '';

      _campus = data['campus'] ?? '';

      // ── Gender ──────────────────────────────────────────
      _sex = data['gender'] as String?;

      // ── Date of birth ───────────────────────────────────
      if (data['date_of_birth'] != null) {
        _dateOfBirth = DateTime.tryParse(data['date_of_birth'].toString());
      }

      debugPrint('Application ID: ${widget.applicationId}');
      debugPrint('Data from Supabase: $data');
    } catch (e) {
      debugPrint('❌ Error loading applicant data: $e');
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    // ── Generate endorsement AFTER UI rebuild ────────────
    if (mounted) {
      setState(() => _isLoading = false);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        ();
      });
    }
  }

  // ── Generate endorsement template (no signature block) ───────────────────

  // ── Pick signed endorsement file ──────────────────────────────────────────

  // ── Date picker ───────────────────────────────────────────────────────────

  Future<void> _selectDateOfBirth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(2000),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.light(
            primary: AppTheme.redColor,
            onPrimary: AppTheme.whiteColor,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _dateOfBirth = picked);
  }

  // ── Navigate to signature ─────────────────────────────────────────────────

  void _proceedToSignature() {
    if (!_formKey.currentState!.validate()) return;

    if (_sex == null) {
      _showSnack('Please select your sex.');
      return;
    }
    if (_dateOfBirth == null) {
      _showSnack('Please select your date of birth.');
      return;
    }

    final fn = _firstNameController.text.trim();
    final mn = _middleNameController.text.trim();
    final ln = _lastNameController.text.trim();
    final fullName = '$fn${mn.isNotEmpty ? ' $mn' : ''} $ln'
        .trim()
        .toUpperCase();

    final renewalData = <String, dynamic>{
      // Identity
      'full_name': fullName,
      'first_name': fn,
      'last_name': ln,
      'middle_name': mn.isEmpty ? null : mn,
      'id_no': _idNumberController.text.trim(),
      'email_address': _emailController.text.trim(),
      'phone': _phoneController.text.trim(),
      'sex': _sex,
      'date_of_birth': _dateOfBirth!.toIso8601String(),
      'college_office': _programController.text.trim(),
      'is_personnel': widget.isPersonnel,
      'campus': _campus,

      // Address
      'house_no': _houseNoController.text.trim(),
      'street_name': _streetController.text.trim(),
      'barangay': _barangayController.text.trim(),
      'municipality': _cityController.text.trim(),
      'province': _provinceController.text.trim(),
      'distance_from_campus': _distanceFromCampus,
      'family_income': double.tryParse(_monthlyIncomeController.text.trim()),
      // Bike / session
      'bike_number': widget.bikeNumber,
      'session_id': widget.sessionId,
      'original_application_id': widget.applicationId,
      'current_end_date': widget.endDate.toIso8601String(),
    };

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            RenewalSignatureScreenVersion2(renewalData: renewalData),
      ),
    );
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppTheme.redColor),
    );
  }

  String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/'
      '${dt.month.toString().padLeft(2, '0')}/'
      '${dt.year}';

  // ── BUILD ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.redColor),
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
          'Renewal Application',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.redColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'REQUEST FOR RENEWAL OF',
                      style: TextStyle(
                        color: AppTheme.whiteColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'UNIVERSITY BICYCLE USE',
                      style: TextStyle(
                        color: AppTheme.whiteColor,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _chip('Bike: ${widget.bikeNumber}'),
                        const SizedBox(width: 8),
                        _chip(widget.isPersonnel ? 'Personnel' : 'Student'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ── Current borrowing period ─────────────────────────────────
              _sectionCard(
                icon: Icons.info_outline,
                color: Colors.orange,
                title: 'Current Borrowing Period',
                child: Column(
                  children: [
                    _infoRow('Bike Number', widget.bikeNumber),
                    const Divider(height: 20),
                    _infoRow('Current End Date', _formatDate(widget.endDate)),
                    const Divider(height: 20),
                    _infoRow(
                      'Renewal Duration',
                      widget.isPersonnel ? 'Six (6) Months' : 'One Semester',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // ══════════════════════════════════════════════════════════════
              // PERSONAL INFORMATION
              // ══════════════════════════════════════════════════════════════
              _sectionTitle('Personal Information'),
              Text(
                'Pre-filled from your application — you may edit if needed.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.darkColor.withOpacity(0.6),
                ),
              ),
              const SizedBox(height: 16),

              // Name row
              Row(
                children: [
                  Expanded(
                    child: _field(
                      controller: _lastNameController,
                      label: 'Last Name *',
                      hint: 'Dela Cruz',
                      validator: _required,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _field(
                      controller: _firstNameController,
                      label: 'First Name *',
                      hint: 'Juan',
                      validator: _required,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _field(
                controller: _middleNameController,
                label: 'Middle Name',
                hint: 'Santos',
              ),
              const SizedBox(height: 16),

              // ID + Sex
              Row(
                children: [
                  Expanded(
                    child: _field(
                      controller: _idNumberController,
                      label: widget.isPersonnel
                          ? 'Employee No. *'
                          : 'SR-Code *',
                      hint: widget.isPersonnel ? 'E-001' : '22-12345',
                      readOnly: true,
                      validator: _required,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _sex,
                      decoration: InputDecoration(
                        labelText: 'Sex *',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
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
              const SizedBox(height: 16),

              // Date of birth
              GestureDetector(
                onTap: _selectDateOfBirth,
                child: AbsorbPointer(
                  child: TextFormField(
                    decoration: InputDecoration(
                      labelText: 'Date of Birth *',
                      hintText: _dateOfBirth == null
                          ? 'Tap to select'
                          : _formatDate(_dateOfBirth!),
                      suffixIcon: const Icon(Icons.calendar_today),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    controller: TextEditingController(
                      text: _dateOfBirth == null
                          ? ''
                          : _formatDate(_dateOfBirth!),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              _field(
                controller: _phoneController,
                label: 'Phone Number *',
                hint: '+63 912 345 6789',
                keyboard: TextInputType.phone,
                validator: _required,
              ),
              const SizedBox(height: 16),
              _field(
                controller: _emailController,
                label: 'Email Address *',
                hint: widget.isPersonnel
                    ? 'your.email@example.com'
                    : 'juan@g.batstate-u.edu.ph',
                keyboard: TextInputType.emailAddress,
                readOnly: true, // ← added
                validator: _required,
              ),
              const SizedBox(height: 16),
              _field(
                controller: _programController,
                label: widget.isPersonnel ? 'Office *' : 'College/Program *',
                hint: widget.isPersonnel
                    ? 'e.g. Registrar\'s Office'
                    : 'BS Computer Engineering',
                readOnly: true, // ← added
                validator: _required,
              ),
              const SizedBox(height: 16),

              // Campus (read-only)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Campus',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.darkColor.withOpacity(0.55),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _campus.isEmpty ? '—' : _campus,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.darkColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // ── Home address ─────────────────────────────────────────────
              _sectionTitle('Present Home Address'),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _field(
                      controller: _houseNoController,
                      label: 'House No.',
                      hint: '123',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: _field(
                      controller: _streetController,
                      label: 'Street Name',
                      hint: 'Rizal Street',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _field(
                controller: _barangayController,
                label: 'Barangay *',
                hint: 'Poblacion',
                validator: _required,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _field(
                      controller: _cityController,
                      label: 'Municipality/City *',
                      hint: 'Batangas City',
                      validator: _required,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _field(
                      controller: _provinceController,
                      label: 'Province *',
                      hint: 'Batangas',
                      validator: _required,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ── Additional info ──────────────────────────────────────────
              _sectionTitle('Additional Information'),
              const SizedBox(height: 16),

              // Distance (read-only display)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(10),
                  color: AppTheme.whiteColor,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Distance from Campus',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppTheme.darkColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _distanceFromCampus.isNotEmpty
                          ? '${double.tryParse(_distanceFromCampus)?.toStringAsFixed(2) ?? _distanceFromCampus} km'
                          : 'Not available',
                      style: TextStyle(
                        fontSize: 15,
                        color: _distanceFromCampus.isNotEmpty
                            ? AppTheme.greenLightColor
                            : AppTheme.redColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              _field(
                controller: _monthlyIncomeController,
                label: 'Monthly Family Income *',
                hint: '20000',
                keyboard: TextInputType.number,
                prefixText: '₱ ',
                validator: _required,
              ),
              const SizedBox(height: 24),

              // ── Continue ─────────────────────────────────────────────────
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _proceedToSignature,
                  icon: const Icon(Icons.draw_outlined),
                  label: const Text(
                    'Continue to Signature',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.redColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 3,
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ── Reusable helpers ──────────────────────────────────────────────────────

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  Widget _chip(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white.withOpacity(0.2),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _sectionTitle(String title) => Text(
    title,
    style: TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.bold,
      color: AppTheme.darkColor,
    ),
  );

  Widget _sectionCard({
    required IconData icon,
    required Color color,
    required String title,
    required Widget child,
  }) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: color.withOpacity(0.07),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color, width: 1.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: color,
                fontSize: 14,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );

  Widget _infoRow(String label, String value) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: 13,
          color: AppTheme.darkColor.withOpacity(0.6),
        ),
      ),
      Text(
        value,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: AppTheme.darkColor,
        ),
      ),
    ],
  );

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    String? Function(String?)? validator,
    TextInputType? keyboard,
    bool readOnly = false,
    int maxLines = 1,
    String? prefixText,
  }) => TextFormField(
    controller: controller,
    readOnly: readOnly,
    maxLines: maxLines,
    keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      filled: readOnly,
      fillColor: readOnly ? Colors.grey.shade100 : null,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppTheme.redColor, width: 2),
      ),
    ),
    validator: validator,
  );
}
