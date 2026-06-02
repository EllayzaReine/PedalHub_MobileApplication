import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';

class MedicalAppointmentBookingScreen extends StatefulWidget {
  final int applicationId;
  final String controlNumber;
  final bool isRescheduling;
  final int? currentAppointmentId;
  final int? renewalApplicationId; // ← add
  final VoidCallback? onRenewalBooked; // ← add

  const MedicalAppointmentBookingScreen({
    Key? key,
    required this.applicationId,
    required this.controlNumber,
    this.isRescheduling = false,
    this.currentAppointmentId,
    this.renewalApplicationId,
    this.onRenewalBooked,
  }) : super(key: key);

  @override
  State<MedicalAppointmentBookingScreen> createState() =>
      _MedicalAppointmentBookingScreenState();
}

class _MedicalAppointmentBookingScreenState
    extends State<MedicalAppointmentBookingScreen> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  CalendarFormat _calendarFormat = CalendarFormat.month;
  List<Map<String, dynamic>> _availableSlots = [];
  Map<String, dynamic>? _selectedSlot;

  String? _selectedTime;
  bool _isLoading = false;
  bool _isBooking = false;

  @override
  void initState() {
    super.initState();
    _selectedDay = _focusedDay;
    _loadAvailableSlots();
  }

  Future<void> _loadAvailableSlots() async {
    if (_selectedDay == null) return;

    setState(() => _isLoading = true);

    try {
      final dateStr = _selectedDay!.toIso8601String().split('T')[0];

      // Fetch clinic closing time for the selected date
      final closingTimeResult = await SupabaseConfig.client.rpc(
        'get_clinic_closing_time',
        params: {'p_date': dateStr},
      );

      final closingTime = closingTimeResult as String?;
      final response = await SupabaseConfig.client.rpc(
        'get_available_appointment_slots_v2',
        params: {'p_start_date': dateStr, 'p_end_date': dateStr},
      );

      if (!mounted) return;

      List<Map<String, dynamic>> slots = List<Map<String, dynamic>>.from(
        response,
      );

      // Filter out slots at or after the clinic's closing time (if set)
      if (closingTime != null) {
        slots = slots.where((slot) {
          final slotTime = slot['appointment_time'] as String;
          print('🕐 Closing time: $closingTime'); // add this
          print(
            '📋 Slots before filter: ${slots.length}',
          ); // add this // "HH:MM:SS"
          print('🕐 Closing time raw: $closingTimeResult');
          print('🕐 Closing time parsed: $closingTime');
          return slotTime.compareTo(closingTime) < 0;
        }).toList();
      }

      setState(() {
        _availableSlots = slots;
        _isLoading = false;
      });
      print('✅ Loaded ${_availableSlots.length} available slots');
    } catch (e) {
      print('❌ Error loading slots: $e');
      if (!mounted) return;

      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Failed to load available slots'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  Future<void> _bookAppointment() async {
    if (_selectedDay == null ||
        _selectedTime == null ||
        _selectedSlot == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please select date and time'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    setState(() => _isBooking = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);

      if (authProvider.currentUser == null) {
        throw Exception('User not authenticated');
      }

      if (widget.isRescheduling && widget.currentAppointmentId != null) {
        // RESCHEDULE via RPC (handles slot decrement/increment + RLS)
        final result = await SupabaseConfig.client
            .rpc(
              'reschedule_medical_appointment_v2',
              params: {
                'p_appointment_id': widget.currentAppointmentId!,
                'p_new_date': _selectedDay!.toIso8601String().split('T')[0],
                'p_new_time': _selectedTime,
                'p_new_slot_id': _selectedSlot!['id'],
              },
            )
            .select()
            .single();

        if (!mounted) return;

        final success = result['success'] as bool;
        final message = result['message'] as String;

        setState(() => _isBooking = false);

        if (success) {
          // Only increment schedule count — missed_count is handled by DB trigger
          final isRenewal = widget.renewalApplicationId != null;
          final appId = isRenewal
              ? widget.renewalApplicationId!
              : widget.applicationId;

          final scheduleColumn = isRenewal
              ? 'medical_renewal_schedule_count'
              : 'medical_schedule_count';
          await SupabaseConfig.client.rpc(
            'increment_schedule_count',
            params: {'p_application_id': appId, 'p_column': scheduleColumn},
          );

          // Update status back to medical_scheduled
          final newStatus = isRenewal
              ? 'renewal_medical_scheduled'
              : 'medical_scheduled';
          await SupabaseConfig.client
              .from('borrowing_applications_version2')
              .update({
                'status': newStatus,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', appId);

          _showSuccessDialog(isReschedule: true);
        } else {
          throw Exception(message);
        }
      } else {
        // BOOK NEW APPOINTMENT via RPC
        final result = await SupabaseConfig.client
            .rpc(
              'book_medical_appointment_v2',
              params: {
                'p_application_id':
                    widget.renewalApplicationId ?? widget.applicationId,
                'p_user_id': authProvider.currentUser!.id,
                'p_renewal_application_id': widget.renewalApplicationId,
                'p_appointment_date': _selectedDay!.toIso8601String().split(
                  'T',
                )[0],
                'p_appointment_time': _selectedTime,
                'p_slot_id': _selectedSlot!['id'],
              },
            )
            .select()
            .single();

        if (!mounted) return;

        final success = result['success'] as bool;

        setState(() => _isBooking = false);

        if (success) {
          // Increment the appropriate schedule count
          final isRenewal = widget.renewalApplicationId != null;
          final countColumn = isRenewal
              ? 'medical_renewal_schedule_count'
              : 'medical_schedule_count';
          final appId = isRenewal
              ? widget.renewalApplicationId!
              : widget.applicationId;

          await SupabaseConfig.client.rpc(
            'increment_schedule_count',
            params: {'p_application_id': appId, 'p_column': countColumn},
          );

          if (widget.renewalApplicationId != null) {
            try {
              await SupabaseConfig.client
                  .from('borrowing_applications_version2')
                  .update({
                    'status': 'renewal_medical_scheduled',
                    'updated_at': DateTime.now().toUtc().toIso8601String(),
                  })
                  .eq('id', widget.renewalApplicationId!)
                  .eq('user_id', authProvider.currentUser!.id)
                  .inFilter('status', [
                    'renewal_hrmo_approved',
                    'renewal_osd_approved',
                  ]);
              debugPrint(
                '✅ Renewal status updated to renewal_medical_scheduled',
              );
            } catch (e) {
              debugPrint('❌ Failed to update renewal status: $e');
              rethrow;
            }
            widget.onRenewalBooked?.call();
          }
          _showSuccessDialog();
        }
      }
    } catch (e) {
      if (!mounted) return;

      setState(() => _isBooking = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to ${widget.isRescheduling ? 'reschedule' : 'book'} appointment: ${e.toString()}',
          ),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  void _showSuccessDialog({bool isReschedule = false}) {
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
            const SizedBox(height: 16),
            Text(
              isReschedule ? 'Appointment Rescheduled!' : 'Appointment Booked!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              isReschedule
                  ? 'Your medical appointment has been rescheduled successfully.'
                  : 'Your medical appointment has been scheduled.',
              style: TextStyle(fontSize: 14),
              textAlign: TextAlign.center,
            ),
            // ... rest of the dialog content stays the same
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  _buildDetailRow('Date', _formatDate(_selectedDay!)),
                  const Divider(height: 16),
                  _buildDetailRow('Time', _selectedTime!),
                  const Divider(height: 16),
                  _buildDetailRow('Location', 'Medical Services Office'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Please arrive 10 minutes before your appointment.',
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: AppTheme.darkColor.withOpacity(0.6),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop(); // Close dialog
              Navigator.of(context).pop(); // Go back to status
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Back to Application Status'),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  // NEW
  Widget _buildDetailRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: AppTheme.darkColor.withOpacity(0.7),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
            textAlign: TextAlign.right,
            softWrap: true,
          ),
        ),
      ],
    );
  }

  bool _isWeekday(DateTime day) {
    return day.weekday >= 1 && day.weekday <= 6; // Mon–Sat
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: AppTheme.whiteColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.isRescheduling
              ? 'Reschedule Medical Appointment'
              : 'Book Medical Appointment',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Control Number
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.greenLightColor.withOpacity(0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.local_hospital, color: AppTheme.redColor),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Application',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.darkColor.withOpacity(0.6),
                        ),
                      ),
                      Text(
                        widget.controlNumber,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Instructions
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.greenLightColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.greenLightColor, width: 2),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: AppTheme.greenLightColor),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Face-to-Face Medical Evaluation Required',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Please select a date and time for your medical evaluation at the Medical Services Office.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.darkColor.withOpacity(0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Calendar
            Text(
              'Select Date',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            const SizedBox(height: 12),

            Container(
              decoration: BoxDecoration(
                color: AppTheme.whiteColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.darkColor.withOpacity(0.1)),
              ),
              child: TableCalendar(
                firstDay: DateTime.now(),
                lastDay: DateTime.now().add(const Duration(days: 30)),
                focusedDay: _focusedDay,
                calendarFormat: _calendarFormat,
                selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                enabledDayPredicate: _isWeekday,
                calendarStyle: CalendarStyle(
                  selectedDecoration: BoxDecoration(
                    color: AppTheme.redColor,
                    shape: BoxShape.circle,
                  ),
                  todayDecoration: BoxDecoration(
                    color: AppTheme.greenLightColor,
                    shape: BoxShape.circle,
                  ),
                  disabledDecoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  disabledTextStyle: TextStyle(
                    color: Colors.grey.withOpacity(0.5),
                  ),
                ),
                headerStyle: HeaderStyle(
                  formatButtonVisible: false,
                  titleCentered: true,
                ),
                onDaySelected: (selectedDay, focusedDay) {
                  // Only allow weekdays (Monday to Friday)
                  if (_isWeekday(selectedDay)) {
                    setState(() {
                      _selectedDay = selectedDay;
                      _focusedDay = focusedDay;
                      _selectedTime = null; // Reset time selection
                    });
                    _loadAvailableSlots();
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text(
                          'Appointments are only available on weekdays',
                        ),
                        backgroundColor: AppTheme.redColor,
                      ),
                    );
                  }
                },
                onFormatChanged: (format) {
                  if (_calendarFormat != format) {
                    setState(() {
                      _calendarFormat = format;
                    });
                  }
                },
                onPageChanged: (focusedDay) {
                  _focusedDay = focusedDay;
                },
              ),
            ),
            const SizedBox(height: 24),

            // Time Slots
            Text(
              'Select Time',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            const SizedBox(height: 12),

            if (_isLoading)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: CircularProgressIndicator(color: AppTheme.redColor),
                ),
              )
            else if (_availableSlots.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    'No available slots for this date.\nPlease select another date.',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppTheme.darkColor.withOpacity(0.6),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 2,
                ),
                itemCount: _availableSlots.length,
                itemBuilder: (context, index) {
                  final slot = _availableSlots[index];
                  final time = slot['appointment_time'] as String;
                  final availableSlots = slot['available_slots'] as int;
                  final isSelected = _selectedTime == time;

                  return InkWell(
                    onTap: () {
                      setState(() {
                        _selectedTime = time;
                        _selectedSlot = slot; // store the full slot map
                      });
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.redColor
                            : AppTheme.whiteColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.redColor
                              : AppTheme.darkColor.withOpacity(0.2),
                          width: 2,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            time.substring(0, 5), // Show HH:MM only
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isSelected
                                  ? AppTheme.whiteColor
                                  : AppTheme.darkColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$availableSlots slots',
                            style: TextStyle(
                              fontSize: 10,
                              color: isSelected
                                  ? AppTheme.whiteColor.withOpacity(0.8)
                                  : AppTheme.darkColor.withOpacity(0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(height: 32),

            // Confirm Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed:
                    (_selectedDay != null &&
                        _selectedTime != null &&
                        !_isBooking)
                    ? _bookAppointment
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.redColor,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  disabledBackgroundColor: AppTheme.redColor.withOpacity(0.5),
                ),
                child: _isBooking
                    ? SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: AppTheme.whiteColor,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Confirm Appointment',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
