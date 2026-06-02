import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../config/supabase_config.dart';
import '../providers/auth_provider.dart';
import '../widgets/success_dialog.dart';
import 'main/main_navigation.dart';

class FaceRegistrationScreen extends StatefulWidget {
  final String userId;

  const FaceRegistrationScreen({Key? key, required this.userId})
    : super(key: key);

  @override
  State<FaceRegistrationScreen> createState() => _FaceRegistrationScreenState();
}

class _FaceRegistrationScreenState extends State<FaceRegistrationScreen> {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isDetecting = false;
  bool _faceDetected = false;
  bool _isSaving = false;
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      enableLandmarks: true,
      enableTracking: true,
    ),
  );

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras!.isNotEmpty) {
        // Use front camera
        final frontCamera = _cameras!.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.front,
          orElse: () => _cameras!.first,
        );

        _cameraController = CameraController(
          frontCamera,
          ResolutionPreset.medium,
          enableAudio: false,
        );

        await _cameraController!.initialize();

        if (mounted) {
          setState(() {});
          _startFaceDetection();
        }
      }
    } catch (e) {
      print('Error initializing camera: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to initialize camera'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  void _startFaceDetection() {
    if (_cameraController == null || !_cameraController!.value.isInitialized)
      return;

    _cameraController!.startImageStream((CameraImage image) async {
      if (_isDetecting) return;
      _isDetecting = true;

      try {
        final WriteBuffer allBytes = WriteBuffer();
        for (Plane plane in image.planes) {
          allBytes.putUint8List(plane.bytes);
        }
        final bytes = allBytes.done().buffer.asUint8List();

        final inputImage = InputImage.fromBytes(
          bytes: bytes,
          metadata: InputImageMetadata(
            size: Size(image.width.toDouble(), image.height.toDouble()),
            rotation: InputImageRotation.rotation0deg,
            format: InputImageFormat.nv21,
            bytesPerRow: image.planes[0].bytesPerRow,
          ),
        );

        final List<Face> faces = await _faceDetector.processImage(inputImage);

        if (mounted) {
          setState(() {
            _faceDetected = faces.isNotEmpty;
          });
        }
      } catch (e) {
        print('Error detecting face: $e');
      }

      _isDetecting = false;
    });
  }

  Future<void> _captureFace() async {
    if (_cameraController == null || !_faceDetected) return;

    setState(() => _isSaving = true);

    try {
      // Stop image stream
      await _cameraController!.stopImageStream();

      // Take picture
      final XFile photo = await _cameraController!.takePicture();

      // In a real app, you would:
      // 1. Extract face embeddings using ML
      // 2. Store embeddings in database
      // For now, we'll just store a placeholder

      final faceData = {
        'face_captured': true,
        'timestamp': DateTime.now().toIso8601String(),
        'image_path': photo.path,
      };

      // Update user with face data
      await SupabaseConfig.client
          .from('users')
          .update({'face_data': faceData.toString()})
          .eq('id', widget.userId);

      // Reload user data
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      await authProvider.checkAuthStatus();

      setState(() => _isSaving = false);

      // Show success dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => SuccessDialog(
          onContinue: () {
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => MainNavigation()),
              (route) => false,
            );
          },
        ),
      );
    } catch (e) {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to capture face: ${e.toString()}'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      // Restart detection
      _startFaceDetection();
    }
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    _faceDetector.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return Scaffold(
        backgroundColor: AppTheme.darkColor,
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.redColor),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.darkColor,
      body: Stack(
        children: [
          // Camera Preview
          SizedBox.expand(child: CameraPreview(_cameraController!)),

          // Face Overlay
          Center(
            child: Container(
              width: 250,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: _faceDetected ? Colors.green : AppTheme.redColor,
                  width: 4,
                ),
              ),
            ),
          ),

          // Top Instructions
          Positioned(
            top: 60,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              margin: EdgeInsets.symmetric(horizontal: 24),
              decoration: BoxDecoration(
                color: AppTheme.darkColor.withOpacity(0.8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    'Face Registration',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.whiteColor,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Position your face within the circle',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppTheme.whiteColor.withOpacity(0.8),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bottom Status and Button
          Positioned(
            bottom: 60,
            left: 0,
            right: 0,
            child: Column(
              children: [
                // Status
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  margin: EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: _faceDetected ? Colors.green : AppTheme.redColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _faceDetected ? Icons.check_circle : Icons.face,
                        color: AppTheme.whiteColor,
                      ),
                      SizedBox(width: 12),
                      Text(
                        _faceDetected ? 'Face Detected!' : 'No Face Detected',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.whiteColor,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 24),

                // Capture Button
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: (_faceDetected && !_isSaving)
                          ? _captureFace
                          : null,
                      icon: _isSaving
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: AppTheme.whiteColor,
                                strokeWidth: 2,
                              ),
                            )
                          : Icon(Icons.camera),
                      label: Text(
                        _isSaving ? 'Processing...' : 'Capture Face',
                        style: TextStyle(fontSize: 16),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        backgroundColor: AppTheme.redColor,
                        disabledBackgroundColor: AppTheme.greenLightColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
