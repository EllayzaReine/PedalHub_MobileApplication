// import 'dart:async';
// import 'dart:typed_data';
// import 'package:flutter/material.dart';
// import 'package:mobile_scanner/mobile_scanner.dart';
// import 'package:signature/signature.dart';
// import 'package:supabase_flutter/supabase_flutter.dart';
// import '../../config/app_theme.dart';
// import '../../config/semestral_config.dart';
// import '../../config/supabase_config.dart';
// import '../../services/semestral_window_timer.dart';
// import '../verification/quick_face_verification_screen.dart';
// import '../main/main_navigation.dart';
// import 'active_semestral_ride_screen.dart';

// class RenewalClaimBikeScreen extends StatefulWidget {
//   final int renewalApplicationId;
//   final int originalApplicationId;
//   final String userId;

//   const RenewalClaimBikeScreen({
//     Key? key,
//     required this.renewalApplicationId,
//     required this.originalApplicationId,
//     required this.userId,
//   }) : super(key: key);

//   @override
//   State<RenewalClaimBikeScreen> createState() => _RenewalClaimBikeScreenState();
// }

// class _RenewalClaimBikeScreenState extends State<RenewalClaimBikeScreen> {
//   int _step = 0; // 0=QR, 1=Signature, 2=Face, 3=Agreement
//   bool _faceVerified = false;
//   bool _agreementChecked = false;
//   bool _isSubmitting = false;
//   bool _qrScanned = false;

//   MobileScannerController? _scannerController;
//   late SignatureController _signatureController;
//   Uint8List? _signatureBytes;

//   // Countdown
//   Timer? _countdownTimer;
//   Duration _timeLeft = Duration.zero;

//   @override
//   void initState() {
//     super.initState();
//     _scannerController = MobileScannerController();
//     _signatureController = SignatureController(
//       penStrokeWidth: 2.5,
//       penColor: const Color(0xFF090C02),
//       exportBackgroundColor: Colors.white,
//     );
//     _startCountdown();
//   }

//   @override
//   void dispose() {
//     _scannerController?.dispose();
//     _signatureController.dispose();
//     _countdownTimer?.cancel();
//     super.dispose();
//   }

//   void _startCountdown() {
//     _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
//       if (!mounted) return;
//       final remaining = SemestralWindowTimer.instance.timeUntilNextPhaseChange;
//       setState(() => _timeLeft = remaining);
//       if (!SemestralWindowTimer.instance.isOpen) {
//         // Window closed while user was on this screen
//         _countdownTimer?.cancel();
//         _showWindowClosedDialog();
//       }
//     });
//     _timeLeft = SemestralWindowTimer.instance.timeUntilNextPhaseChange;
//   }

//   void _showWindowClosedDialog() {
//     showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (_) => AlertDialog(
//         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
//         title: const Row(
//           children: [
//             Icon(Icons.timer_off_rounded, color: Colors.orange),
//             SizedBox(width: 8),
//             Text('Window Closed'),
//           ],
//         ),
//         content: const Text(
//           'The claiming window has closed. Your renewal has been marked as unclaimed. '
//           'Please wait for the next open window to claim your bike.',
//           style: TextStyle(height: 1.5),
//         ),
//         actions: [
//           FilledButton(
//             onPressed: () =>
//                 Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
//                   MaterialPageRoute(builder: (_) => MainNavigation()),
//                   (route) => false,
//                 ),
//             style: FilledButton.styleFrom(
//               backgroundColor: Colors.orange.shade700,
//             ),
//             child: const Text('OK'),
//           ),
//         ],
//       ),
//     );
//   }

//   void _onQRDetected(BarcodeCapture capture) {
//     if (_qrScanned) return;
//     final barcode = capture.barcodes.firstOrNull;
//     if (barcode == null) return;
//     final raw = barcode.rawValue ?? '';
//     final expected = 'RENEWAL-${widget.renewalApplicationId}';

//     if (raw == expected || raw == widget.renewalApplicationId.toString()) {
//       setState(() => _qrScanned = true);
//       _scannerController?.stop();
//       Future.delayed(const Duration(milliseconds: 500), () {
//         if (mounted) setState(() => _step = 1);
//       });
//     } else {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: const Text(
//             'Invalid QR code. Please scan the correct renewal QR.',
//           ),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//     }
//   }

//   Future<void> _proceedFromSignature() async {
//     if (_signatureController.isEmpty) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: const Text('Please draw your signature before proceeding.'),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//       return;
//     }
//     final bytes = await _signatureController.toPngBytes();
//     setState(() => _signatureBytes = bytes);

//     await Navigator.push(
//       context,
//       MaterialPageRoute(
//         builder: (_) => QuickFaceVerificationScreen(
//           userId: widget.userId,
//           sessionId: widget.renewalApplicationId,
//           sessionType: 'semestral',
//           onVerified: () {
//             if (mounted) {
//               setState(() {
//                 _faceVerified = true;
//                 _step = 3;
//               });
//             }
//           },
//         ),
//       ),
//     );

//     if (mounted && !_faceVerified) {
//       setState(() => _signatureBytes = null);
//     }
//   }

//   Future<void> _submitClaim() async {
//     if (!_agreementChecked || _isSubmitting) return;
//     setState(() => _isSubmitting = true);

//     try {
//       // 1. Upload signature
//       String? signatureUrl;
//       if (_signatureBytes != null) {
//         final ts = DateTime.now().millisecondsSinceEpoch;
//         final path =
//             'renewal_applications/${widget.userId}/$ts/claim_signature.png';
//         await SupabaseConfig.client.storage
//             .from('documents')
//             .uploadBinary(
//               path,
//               _signatureBytes!,
//               fileOptions: const FileOptions(
//                 contentType: 'image/png',
//                 upsert: true,
//               ),
//             );
//         signatureUrl = SupabaseConfig.client.storage
//             .from('documents')
//             .getPublicUrl(path);
//       }

//       final now = DateTime.now().toUtc();

//       // 2. Fetch original application data for bike info
//       final origApp = await SupabaseConfig.client
//           .from('borrowing_applications')
//           .select(
//             'assigned_bike_id, assigned_bike_number, user_type, employee_no',
//           )
//           .eq('id', widget.originalApplicationId)
//           .single();

//       final isPersonnel =
//           origApp['employee_no'] != null ||
//           (origApp['user_type'] as String? ?? 'student') == 'personnel';

//       // 3. Compute end date
//       final endDate = SemestralConfig.calculateEndDate(
//         startDate: now,
//         isPersonnel: isPersonnel,
//       ).toUtc();

//       // 4. Create new borrowing session
//       final session = await SupabaseConfig.client
//           .from('borrowing_sessions')
//           .insert({
//             'user_id': widget.userId,
//             'application_id': widget.originalApplicationId,
//             'bike_id': origApp['assigned_bike_id'],
//             'session_type': 'semestral',
//             'status': 'active',
//             'start_time': now.toIso8601String(),
//             'expected_return_time': endDate.toIso8601String(),
//           })
//           .select()
//           .single();

//       // 5. Update renewal_application — mark activated
//       await SupabaseConfig.client
//           .from('renewal_applications')
//           .update({
//             'status': 'renewal_active',
//             'activated_at': now.toIso8601String(),
//             'receive_applicant': signatureUrl,
//           })
//           .eq('id', widget.renewalApplicationId);

//       // 6. Update original application status back to active
//       await SupabaseConfig.client
//           .from('borrowing_applications')
//           .update({
//             'status': 'active',
//             'bike_collected_at': now.toIso8601String(),
//           })
//           .eq('id', widget.originalApplicationId);

//       // 7. Reset the window timer — new borrow started
//       SemestralWindowTimer.instance.pendingRenewalId = null;

//       if (!mounted) return;
//       _showSuccessDialog(
//         sessionId: session['id'] as int,
//         bikeNumber: origApp['assigned_bike_number'] as String? ?? '',
//       );
//     } catch (e) {
//       debugPrint('❌ RenewalClaimBike: $e');
//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text('Failed to claim bike: $e'),
//             backgroundColor: AppTheme.redColor,
//           ),
//         );
//       }
//     } finally {
//       if (mounted) setState(() => _isSubmitting = false);
//     }
//   }

//   void _showSuccessDialog({
//     required int sessionId,
//     required String bikeNumber,
//   }) {
//     showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (_) => Dialog(
//         backgroundColor: const Color(0xFFDDE2C6),
//         shape: RoundedRectangleBorder(
//           borderRadius: BorderRadius.circular(24),
//           side: const BorderSide(color: Color(0xFFBBC5AA), width: 2),
//         ),
//         child: Padding(
//           padding: const EdgeInsets.all(32),
//           child: Column(
//             mainAxisSize: MainAxisSize.min,
//             children: [
//               Container(
//                 padding: const EdgeInsets.all(20),
//                 decoration: BoxDecoration(
//                   color: Colors.green.withOpacity(0.1),
//                   shape: BoxShape.circle,
//                 ),
//                 child: const Icon(
//                   Icons.check_circle,
//                   size: 60,
//                   color: Colors.green,
//                 ),
//               ),
//               const SizedBox(height: 24),
//               const Text(
//                 'Bike Claimed!',
//                 style: TextStyle(
//                   fontSize: 22,
//                   fontWeight: FontWeight.bold,
//                   color: Color(0xFF090C02),
//                 ),
//                 textAlign: TextAlign.center,
//               ),
//               const SizedBox(height: 12),
//               Text(
//                 'Your renewed semester ride has started. Enjoy!',
//                 textAlign: TextAlign.center,
//                 style: TextStyle(
//                   fontSize: 14,
//                   color: const Color(0xFF090C02).withOpacity(0.7),
//                   height: 1.5,
//                 ),
//               ),
//               const SizedBox(height: 32),
//               SizedBox(
//                 width: double.infinity,
//                 child: ElevatedButton(
//                   onPressed: () {
//                     Navigator.of(context).pop();
//                     Navigator.of(
//                       context,
//                       rootNavigator: true,
//                     ).pushAndRemoveUntil(
//                       MaterialPageRoute(
//                         builder: (_) => ActiveSemestralRideScreen(
//                           sessionId: sessionId,
//                           bikeNumber: bikeNumber,
//                           applicationId: widget.originalApplicationId,
//                           userId: widget.userId,
//                         ),
//                       ),
//                       (route) => false,
//                     );
//                   },
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: const Color(0xFFA72608),
//                     padding: const EdgeInsets.symmetric(vertical: 16),
//                     shape: RoundedRectangleBorder(
//                       borderRadius: BorderRadius.circular(12),
//                     ),
//                   ),
//                   child: const Text(
//                     'Start Riding',
//                     style: TextStyle(
//                       fontSize: 18,
//                       fontWeight: FontWeight.bold,
//                       color: Colors.white,
//                     ),
//                   ),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }

//   String _fmt(Duration d) {
//     final m = d.inMinutes;
//     final s = d.inSeconds % 60;
//     return '${m}m ${s.toString().padLeft(2, '0')}s';
//   }

//   @override
//   Widget build(BuildContext context) {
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
//           'Claim Your Bike',
//           style: TextStyle(
//             color: AppTheme.darkColor,
//             fontSize: 18,
//             fontWeight: FontWeight.bold,
//           ),
//         ),
//         actions: [
//           // Countdown chip
//           Container(
//             margin: const EdgeInsets.only(right: 12),
//             padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
//             decoration: BoxDecoration(
//               color: Colors.orange.shade50,
//               borderRadius: BorderRadius.circular(20),
//               border: Border.all(color: Colors.orange.shade300),
//             ),
//             child: Row(
//               mainAxisSize: MainAxisSize.min,
//               children: [
//                 Icon(
//                   Icons.timer_outlined,
//                   size: 14,
//                   color: Colors.orange.shade700,
//                 ),
//                 const SizedBox(width: 4),
//                 Text(
//                   _fmt(_timeLeft),
//                   style: TextStyle(
//                     fontSize: 12,
//                     fontWeight: FontWeight.bold,
//                     color: Colors.orange.shade800,
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//       body: Column(
//         children: [
//           _buildStepIndicator(),
//           Expanded(child: _buildStepContent()),
//         ],
//       ),
//     );
//   }

//   Widget _buildStepIndicator() {
//     const labels = ['Scan QR', 'Signature', 'Face ID', 'Agreement'];
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
//       decoration: BoxDecoration(
//         color: AppTheme.whiteColor,
//         border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
//       ),
//       child: Row(
//         children: List.generate(labels.length, (i) {
//           final isActive = i == _step;
//           final isDone = (i < _step) || (i == 2 && _faceVerified);
//           return Expanded(
//             child: Row(
//               children: [
//                 Expanded(
//                   child: Column(
//                     children: [
//                       Container(
//                         width: 32,
//                         height: 32,
//                         decoration: BoxDecoration(
//                           color: isDone
//                               ? Colors.green
//                               : isActive
//                               ? AppTheme.redColor
//                               : Colors.grey.shade200,
//                           shape: BoxShape.circle,
//                         ),
//                         child: Center(
//                           child: isDone
//                               ? const Icon(
//                                   Icons.check,
//                                   color: Colors.white,
//                                   size: 16,
//                                 )
//                               : Text(
//                                   '${i + 1}',
//                                   style: TextStyle(
//                                     color: isActive
//                                         ? Colors.white
//                                         : Colors.grey.shade500,
//                                     fontWeight: FontWeight.bold,
//                                     fontSize: 13,
//                                   ),
//                                 ),
//                         ),
//                       ),
//                       const SizedBox(height: 4),
//                       Text(
//                         labels[i],
//                         style: TextStyle(
//                           fontSize: 10,
//                           fontWeight: isActive
//                               ? FontWeight.bold
//                               : FontWeight.normal,
//                           color: isActive
//                               ? AppTheme.redColor
//                               : Colors.grey.shade500,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//                 if (i < labels.length - 1)
//                   Container(
//                     height: 2,
//                     width: 14,
//                     color: i < _step ? Colors.green : Colors.grey.shade300,
//                   ),
//               ],
//             ),
//           );
//         }),
//       ),
//     );
//   }

//   Widget _buildStepContent() {
//     switch (_step) {
//       case 0:
//         return _buildQRStep();
//       case 1:
//         return _buildSignatureStep();
//       case 3:
//         return _buildAgreementStep();
//       default:
//         return const SizedBox.shrink();
//     }
//   }

//   Widget _buildQRStep() {
//     return Padding(
//       padding: const EdgeInsets.all(24),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             'Scan Renewal QR Code',
//             style: TextStyle(
//               fontSize: 20,
//               fontWeight: FontWeight.bold,
//               color: AppTheme.darkColor,
//             ),
//           ),
//           const SizedBox(height: 8),
//           Text(
//             'Ask the GSO officer to present your renewal QR code, then scan it to claim your bike.',
//             style: TextStyle(
//               fontSize: 13,
//               color: AppTheme.darkColor.withOpacity(0.6),
//               height: 1.5,
//             ),
//           ),
//           const SizedBox(height: 24),
//           Expanded(
//             child: Container(
//               decoration: BoxDecoration(
//                 borderRadius: BorderRadius.circular(20),
//                 border: Border.all(
//                   color: _qrScanned ? Colors.green : AppTheme.redColor,
//                   width: 3,
//                 ),
//               ),
//               clipBehavior: Clip.antiAlias,
//               child: _qrScanned
//                   ? Center(
//                       child: Column(
//                         mainAxisAlignment: MainAxisAlignment.center,
//                         children: [
//                           Icon(
//                             Icons.check_circle,
//                             color: Colors.green.shade600,
//                             size: 72,
//                           ),
//                           const SizedBox(height: 16),
//                           Text(
//                             'QR Code Verified!',
//                             style: TextStyle(
//                               fontSize: 18,
//                               fontWeight: FontWeight.bold,
//                               color: Colors.green.shade700,
//                             ),
//                           ),
//                         ],
//                       ),
//                     )
//                   : MobileScanner(
//                       controller: _scannerController!,
//                       onDetect: _onQRDetected,
//                     ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildSignatureStep() {
//     return SingleChildScrollView(
//       padding: const EdgeInsets.all(24),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             'Draw Your Signature',
//             style: TextStyle(
//               fontSize: 20,
//               fontWeight: FontWeight.bold,
//               color: AppTheme.darkColor,
//             ),
//           ),
//           const SizedBox(height: 8),
//           Text(
//             'This confirms your receipt of the bike for your renewed semester.',
//             style: TextStyle(
//               fontSize: 13,
//               color: AppTheme.darkColor.withOpacity(0.6),
//               height: 1.5,
//             ),
//           ),
//           const SizedBox(height: 24),
//           Container(
//             height: 220,
//             decoration: BoxDecoration(
//               color: Colors.white,
//               borderRadius: BorderRadius.circular(16),
//               border: Border.all(color: Colors.grey.shade300, width: 2),
//             ),
//             child: ClipRRect(
//               borderRadius: BorderRadius.circular(14),
//               child: Signature(
//                 controller: _signatureController,
//                 backgroundColor: Colors.white,
//               ),
//             ),
//           ),
//           const SizedBox(height: 8),
//           Align(
//             alignment: Alignment.centerRight,
//             child: TextButton.icon(
//               onPressed: () => _signatureController.clear(),
//               icon: const Icon(Icons.refresh, size: 16),
//               label: const Text('Clear'),
//               style: TextButton.styleFrom(
//                 foregroundColor: AppTheme.darkColor.withOpacity(0.5),
//               ),
//             ),
//           ),
//           const SizedBox(height: 24),
//           SizedBox(
//             width: double.infinity,
//             child: ElevatedButton.icon(
//               onPressed: _proceedFromSignature,
//               icon: const Icon(Icons.face),
//               label: const Text(
//                 'Continue to Face Verification',
//                 style: TextStyle(fontWeight: FontWeight.bold),
//               ),
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: AppTheme.redColor,
//                 padding: const EdgeInsets.symmetric(vertical: 16),
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(12),
//                 ),
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildAgreementStep() {
//     return Column(
//       children: [
//         Expanded(
//           child: SingleChildScrollView(
//             padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Container(
//                   width: double.infinity,
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 14,
//                     vertical: 10,
//                   ),
//                   decoration: BoxDecoration(
//                     color: Colors.green.shade50,
//                     borderRadius: BorderRadius.circular(10),
//                     border: Border.all(color: Colors.green.shade300),
//                   ),
//                   child: Row(
//                     children: [
//                       Icon(
//                         Icons.verified_user,
//                         color: Colors.green.shade700,
//                         size: 18,
//                       ),
//                       const SizedBox(width: 8),
//                       Text(
//                         'Identity verified successfully',
//                         style: TextStyle(
//                           fontSize: 13,
//                           fontWeight: FontWeight.w600,
//                           color: Colors.green.shade800,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//                 const SizedBox(height: 20),
//                 Text(
//                   'Bicycle Renewal Agreement',
//                   style: TextStyle(
//                     fontSize: 20,
//                     fontWeight: FontWeight.bold,
//                     color: AppTheme.darkColor,
//                   ),
//                 ),
//                 const SizedBox(height: 16),
//                 Container(
//                   padding: const EdgeInsets.all(18),
//                   decoration: BoxDecoration(
//                     color: Colors.grey.shade50,
//                     borderRadius: BorderRadius.circular(12),
//                     border: Border.all(color: Colors.grey.shade200),
//                   ),
//                   child: Text(
//                     _agreementText,
//                     style: TextStyle(
//                       fontSize: 12.5,
//                       color: AppTheme.darkColor,
//                       height: 1.75,
//                     ),
//                   ),
//                 ),
//                 const SizedBox(height: 20),
//                 GestureDetector(
//                   onTap: () =>
//                       setState(() => _agreementChecked = !_agreementChecked),
//                   child: Row(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Checkbox(
//                         value: _agreementChecked,
//                         onChanged: (v) =>
//                             setState(() => _agreementChecked = v ?? false),
//                         activeColor: AppTheme.redColor,
//                         shape: RoundedRectangleBorder(
//                           borderRadius: BorderRadius.circular(4),
//                         ),
//                       ),
//                       const SizedBox(width: 4),
//                       Expanded(
//                         child: Padding(
//                           padding: const EdgeInsets.only(top: 12),
//                           child: Text(
//                             'I have read, understood, and agree to all the terms and conditions in this Bicycle Renewal Agreement.',
//                             style: TextStyle(
//                               fontSize: 13,
//                               color: AppTheme.darkColor,
//                               height: 1.5,
//                             ),
//                           ),
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ),
//         Container(
//           padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
//           decoration: BoxDecoration(
//             color: AppTheme.whiteColor,
//             border: Border(top: BorderSide(color: Colors.grey.shade200)),
//           ),
//           child: SizedBox(
//             width: double.infinity,
//             child: ElevatedButton.icon(
//               onPressed: (_agreementChecked && !_isSubmitting)
//                   ? _submitClaim
//                   : null,
//               icon: _isSubmitting
//                   ? const SizedBox(
//                       width: 18,
//                       height: 18,
//                       child: CircularProgressIndicator(
//                         strokeWidth: 2,
//                         color: Colors.white,
//                       ),
//                     )
//                   : const Icon(Icons.check_circle),
//               label: Text(
//                 _isSubmitting ? 'Processing...' : 'Confirm & Claim Bike',
//                 style: const TextStyle(fontWeight: FontWeight.bold),
//               ),
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: _agreementChecked
//                     ? Colors.green.shade700
//                     : Colors.grey.shade400,
//                 padding: const EdgeInsets.symmetric(vertical: 16),
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(12),
//                 ),
//               ),
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   static const String _agreementText =
//       '''BATANGAS STATE UNIVERSITY — THE NATIONAL ENGINEERING UNIVERSITY
// BICYCLE BORROWING RENEWAL AGREEMENT

// By claiming this bike, I hereby agree to the following terms and conditions:

// 1. CARE AND RESPONSIBILITY
// I shall use the university bicycle with utmost care and responsibility. I am fully accountable for any damage, loss, or theft of the bicycle during the renewed borrowing period.

// 2. PROPER USE
// I shall use the bicycle solely for commuting to and from the university campus.

// 3. MAINTENANCE
// I shall promptly report any mechanical issues or damage to the General Services Office (GSO) upon discovery.

// 4. RETURN OBLIGATION
// I shall return the bicycle on or before the renewal end date. Failure to return on time may result in penalties and suspension or revocation of borrowing privileges.

// 5. LIABILITY
// I shall be personally liable for any loss, damage, or injury caused by or arising from my use of the bicycle.

// By confirming below, I acknowledge that I have received the bicycle in good condition and voluntarily agree to all the terms stated above.''';
// }
