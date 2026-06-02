// missed_appointment_banner.dart
import 'package:flutter/material.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../screens/semestral/medical_appointment_booking_screen.dart';

class MissedAppointmentBanner extends StatefulWidget {
  final int applicationId;
  final String controlNumber;

  const MissedAppointmentBanner({
    Key? key,
    required this.applicationId,
    required this.controlNumber,
  }) : super(key: key);

  @override
  State<MissedAppointmentBanner> createState() =>
      _MissedAppointmentBannerState();
}

class _MissedAppointmentBannerState extends State<MissedAppointmentBanner> {
  // Clinic closes at 17:00 (5 PM)
  static const int _clinicCloseHour = 17;

  Map<String, dynamic>? _appointment;
  bool _isLoading = true;
  bool _isMissed = false;
  bool _canReschedule = false; // reschedule_count == 0
  bool _willBeCancelled = false; // reschedule_count >= 1 and missed again

  @override
  void initState() {
    super.initState();
    _checkAppointment();
  }

  Future<void> _checkAppointment() async {
    try {
      final result = await SupabaseConfig.client
          .from('medical_appointments')
          .select(
            'id, appointment_date, appointment_time, status, reschedule_count',
          )
          .eq('application_id', widget.applicationId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (result == null || !mounted) {
        setState(() => _isLoading = false);
        return;
      }

      final apptDate = DateTime.parse(result['appointment_date']);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final apptDay = DateTime(apptDate.year, apptDate.month, apptDate.day);

      // It's the same day AND past clinic closing time
      // OR the date has already passed
      final isPastClinicHours =
          apptDay == today && now.hour >= _clinicCloseHour;
      final isDatePassed = apptDay.isBefore(today);
      final missed =
          (isPastClinicHours || isDatePassed) &&
          result['status'] != 'completed' &&
          result['status'] != 'cancelled';

      final rescheduleCount = result['reschedule_count'] as int? ?? 0;

      setState(() {
        _appointment = result;
        _isMissed = missed;
        _canReschedule = missed && rescheduleCount == 0;
        _willBeCancelled = missed && rescheduleCount >= 1;
        _isLoading = false;
      });
    } catch (e) {
      print('❌ Error checking appointment: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goToReschedule() {
    if (_appointment == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MedicalAppointmentBookingScreen(
          applicationId: widget.applicationId,
          controlNumber: widget.controlNumber,
          isRescheduling: true,
          currentAppointmentId: _appointment!['id'] as int,
        ),
      ),
    ).then((_) => _checkAppointment()); // Refresh after returning
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || (!_isMissed)) return const SizedBox.shrink();

    if (_willBeCancelled) {
      return _buildCancelledWarning();
    }

    if (_canReschedule) {
      return _buildMissedWithReschedule();
    }

    return const SizedBox.shrink();
  }

  Widget _buildMissedWithReschedule() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange.shade400, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.event_busy,
                  color: Colors.orange.shade800,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'You Missed Your Medical Appointment',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'It looks like you were unable to attend your scheduled medical evaluation. '
            'You may reschedule one (1) more time. If you miss again, '
            'your application will be automatically cancelled.',
            style: TextStyle(
              fontSize: 13,
              color: Colors.orange.shade800,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _goToReschedule,
              icon: const Icon(Icons.calendar_month, size: 20),
              label: const Text(
                'Reschedule Appointment',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange.shade700,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCancelledWarning() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.redColor.withOpacity(0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.redColor, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.redColor.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.cancel, color: AppTheme.redColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Application Will Be Cancelled',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.redColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'You missed your rescheduled medical appointment. '
            'Unfortunately, you have no remaining reschedule attempts. '
            'Your application is being processed for cancellation. '
            'Please visit the Medical Services Office for assistance.',
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.redColor.withOpacity(0.85),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
