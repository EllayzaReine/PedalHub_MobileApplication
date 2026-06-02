// lib/screens/semestral/semestral_signature_screen.dart
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'dart:convert';
import '../../config/app_theme.dart';
import 'semestral_review_screen.dart';

class SemestralSignatureScreen extends StatefulWidget {
  final Map<String, dynamic> formData;

  const SemestralSignatureScreen({Key? key, required this.formData})
    : super(key: key);

  @override
  State<SemestralSignatureScreen> createState() =>
      _SemestralSignatureScreenState();
}

class _SemestralSignatureScreenState extends State<SemestralSignatureScreen> {
  String _signatureMethod = 'draw'; // 'draw' or 'upload'
  File? _uploadedSignature;
  final List<Offset?> _points = [];
  final GlobalKey _signatureKey = GlobalKey();

  Future<void> _uploadSignature() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (pickedFile != null) {
      setState(() {
        _uploadedSignature = File(pickedFile.path);
      });
    }
  }

  Future<String?> _captureSignature() async {
    try {
      RenderRepaintBoundary boundary =
          _signatureKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (byteData != null) {
        Uint8List pngBytes = byteData.buffer.asUint8List();
        return base64Encode(pngBytes);
      }
    } catch (e) {
      print('Error capturing signature: $e');
    }
    return null;
  }

  Future<void> _proceedToReview() async {
    String? signatureData;

    if (_signatureMethod == 'draw') {
      if (_points.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Please draw your signature'),
            backgroundColor: AppTheme.redColor,
          ),
        );
        return;
      }
      signatureData = await _captureSignature();
      if (signatureData == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Failed to capture signature'),
            backgroundColor: AppTheme.redColor,
          ),
        );
        return;
      }
    } else {
      if (_uploadedSignature == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Please upload your signature'),
            backgroundColor: AppTheme.redColor,
          ),
        );
        return;
      }
      // Convert uploaded image to base64
      final bytes = await _uploadedSignature!.readAsBytes();
      signatureData = base64Encode(bytes);
    }

    if (!mounted) return;

    // Add signature data to form
    final completeData = {
      ...widget.formData,
      'signature_type': _signatureMethod,
      'signature_data': signatureData,
    };

    // Navigate to review screen
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SemestralReviewScreen(formData: completeData),
      ),
    );
  }

  void _clearSignature() {
    setState(() {
      _points.clear();
    });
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
          'E-Signature',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Column(
        children: [
          // Scrollable content (certification + method selection)
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Certification Text
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.whiteColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.darkColor.withOpacity(0.2),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CERTIFICATION',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkColor,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'I hereby certify that the information provided in this application is true, accurate, and complete to the best of my knowledge. I understand that any misrepresentation of facts shall result in the denial of my application and could lead to further disciplinary action by the University.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: AppTheme.darkColor,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'I understand that the University is authorized to process my personal and sensitive personal information pursuant to the Data Privacy Act of 2012.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: AppTheme.darkColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Signature Method Selection
                  Text(
                    'Choose Signature Method',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                    ),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () =>
                              setState(() => _signatureMethod = 'draw'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            decoration: BoxDecoration(
                              color: _signatureMethod == 'draw'
                                  ? AppTheme.redColor
                                  : AppTheme.whiteColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _signatureMethod == 'draw'
                                    ? AppTheme.redColor
                                    : AppTheme.darkColor.withOpacity(0.2),
                                width: 2,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.edit,
                                  color: _signatureMethod == 'draw'
                                      ? AppTheme.whiteColor
                                      : AppTheme.darkColor,
                                  size: 32,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Draw',
                                  style: TextStyle(
                                    color: _signatureMethod == 'draw'
                                        ? AppTheme.whiteColor
                                        : AppTheme.darkColor,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: GestureDetector(
                          onTap: () =>
                              setState(() => _signatureMethod = 'upload'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            decoration: BoxDecoration(
                              color: _signatureMethod == 'upload'
                                  ? AppTheme.redColor
                                  : AppTheme.whiteColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _signatureMethod == 'upload'
                                    ? AppTheme.redColor
                                    : AppTheme.darkColor.withOpacity(0.2),
                                width: 2,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.upload_file,
                                  color: _signatureMethod == 'upload'
                                      ? AppTheme.whiteColor
                                      : AppTheme.darkColor,
                                  size: 32,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Upload',
                                  style: TextStyle(
                                    color: _signatureMethod == 'upload'
                                        ? AppTheme.whiteColor
                                        : AppTheme.darkColor,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Upload Signature (inside scroll)
                  if (_signatureMethod == 'upload') ...[
                    Text(
                      'Upload Your Signature',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: _uploadSignature,
                      child: Container(
                        height: 200,
                        decoration: BoxDecoration(
                          color: AppTheme.whiteColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.darkColor.withOpacity(0.2),
                            width: 2,
                          ),
                        ),
                        child: _uploadedSignature != null
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(
                                  _uploadedSignature!,
                                  fit: BoxFit.contain,
                                ),
                              )
                            : Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.cloud_upload,
                                      size: 48,
                                      color: AppTheme.darkColor.withOpacity(
                                        0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Tap to upload signature',
                                      style: TextStyle(
                                        color: AppTheme.darkColor.withOpacity(
                                          0.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                    if (_uploadedSignature != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () {
                          setState(() {
                            _uploadedSignature = null;
                          });
                        },
                        icon: const Icon(Icons.delete),
                        label: const Text('Remove Signature'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.redColor,
                          side: BorderSide(color: AppTheme.redColor),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),

          // Draw Signature (FIXED - only draws within white box)
          if (_signatureMethod == 'draw')
            Container(
              padding: const EdgeInsets.all(20),
              color: AppTheme.whiteColor,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Draw Your Signature',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      height: 200,
                      decoration: BoxDecoration(
                        color: AppTheme.whiteColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.darkColor.withOpacity(0.2),
                          width: 2,
                        ),
                      ),
                      child: RepaintBoundary(
                        key: _signatureKey,
                        child: GestureDetector(
                          onPanUpdate: (details) {
                            setState(() {
                              _points.add(details.localPosition);
                            });
                          },
                          onPanEnd: (details) {
                            setState(() {
                              _points.add(null);
                            });
                          },
                          child: CustomPaint(
                            painter: SignaturePainter(points: _points),
                            size: Size.infinite,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _clearSignature,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Clear Signature'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.redColor,
                      side: BorderSide(color: AppTheme.redColor),
                    ),
                  ),
                ],
              ),
            ),

          // Continue Button (fixed at bottom)
          Container(
            padding: const EdgeInsets.all(20),
            color: AppTheme.whiteColor,
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _proceedToReview,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.redColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Continue to Review',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Custom Painter for Drawing Signature
class SignaturePainter extends CustomPainter {
  final List<Offset?> points;

  SignaturePainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.0;

    for (int i = 0; i < points.length - 1; i++) {
      if (points[i] != null && points[i + 1] != null) {
        canvas.drawLine(points[i]!, points[i + 1]!, paint);
      }
    }
  }

  @override
  bool shouldRepaint(SignaturePainter oldDelegate) => true;
}
