import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import '../config/supabase_config.dart';
import '../models/face_prompt.dart';
import '../services/liveness_validator.dart';
import '../services/face_mesh_service.dart';
import '../services/mesh_liveness_validator.dart';
import 'package:google_mlkit_face_mesh_detection/google_mlkit_face_mesh_detection.dart';
import '../services/face_recognition_service.dart';
import '../widgets/face_overlay_painter.dart';
import 'main/main_navigation.dart';
import '../services/face_perf_logger.dart'; // ← ADD THIS LINE HERE

class FaceRegistrationScreenAdvanced extends StatefulWidget {
  final String userId;

  const FaceRegistrationScreenAdvanced({Key? key, required this.userId})
    : super(key: key);

  @override
  State<FaceRegistrationScreenAdvanced> createState() =>
      _FaceRegistrationScreenAdvancedState();
}

class _FaceRegistrationScreenAdvancedState
    extends State<FaceRegistrationScreenAdvanced>
    with SingleTickerProviderStateMixin {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isDetecting = false;

  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      enableLandmarks: true,
      enableTracking: true,
      performanceMode: FaceDetectorMode.accurate,
    ),
  );

  final FaceRecognitionService _faceRecognition = FaceRecognitionService();
  final LivenessValidator _livenessValidator = LivenessValidator();
  final FaceMeshService _faceMeshService = FaceMeshService();
  final MeshLivenessValidator _meshValidator = MeshLivenessValidator();
  bool _useMesh = false;
  final FacePerfLogger _perf = FacePerfLogger('registration'); // ← TO HERE

  List<FacePrompt> _prompts = [];
  int _currentPromptIndex = 0;
  FacePrompt? get _currentPrompt =>
      _prompts.isNotEmpty ? _prompts[_currentPromptIndex] : null;

  bool _faceInBounds = false;
  Face? _detectedFace;
  bool _isSaving = false;
  bool _showWelcome = true;
  bool _registrationComplete = false;
  List<double>? _finalEmbedding;

  // Store multiple embeddings for better accuracy
  List<List<double>> _capturedEmbeddings = [];
  List<List<double>> _steadyEmbeddings = []; // anchor frames — weighted heavier
  bool _isSteadyCapture = false;
  static const int _steadyCaptureCount = 5;
  late AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: Duration(seconds: 2),
    )..repeat();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showWelcomeDialog();
    });
  }

  void _showWelcomeDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: Color(0xFFBBC5AA), width: 2),
        ),
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.face_retouching_natural,
                size: 64,
                color: Color(0xFFA72608),
              ),
              SizedBox(height: 24),
              Text(
                'Face Registration',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF090C02),
                ),
              ),
              SizedBox(height: 16),
              Text(
                'We\'ll capture your face from multiple angles to ensure accurate recognition in various lighting conditions.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Color(0xFF090C02).withOpacity(0.8),
                ),
              ),
              SizedBox(height: 24),
              _buildWelcomeStep(Icons.face, 'Position your face in the frame'),
              SizedBox(height: 12),
              _buildWelcomeStep(
                Icons.visibility,
                'Follow the prompts (blink, smile, etc.)',
              ),
              SizedBox(height: 12),
              _buildWelcomeStep(
                Icons.check_circle,
                'Complete all verification steps',
              ),
              SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _showStayStillDialog();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFFA72608),
                    padding: EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Start Registration',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStayStillDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: Color(0xFFBBC5AA), width: 2),
        ),
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Color(0xFFA72608).withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.accessibility_new,
                  size: 60,
                  color: Color(0xFFA72608),
                ),
              ),
              SizedBox(height: 24),
              Text(
                'Good Lighting is Important',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF090C02),
                ),
              ),
              SizedBox(height: 16),
              Text(
                'Please ensure you\'re in a well-lit area. The system will capture your face from different angles for better accuracy.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Color(0xFF090C02).withOpacity(0.8),
                ),
              ),
              SizedBox(height: 24),
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange, width: 1),
                ),
                child: Row(
                  children: [
                    Icon(Icons.wb_sunny, color: Colors.orange, size: 24),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Face the light source directly',
                        style: TextStyle(
                          fontSize: 14,
                          color: Color(0xFF090C02),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    setState(() => _showWelcome = false);
                    _initializeCamera();
                    _initializePrompts();
                    _faceRecognition.initialize();
                    try {
                      _faceMeshService.initialize();
                      setState(() => _useMesh = true);
                      print('✅ FaceMesh initialized');
                    } catch (e) {
                      print('⚠️ FaceMesh failed — using MLKit fallback: $e');
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFFA72608),
                    padding: EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'I\'m Ready',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeStep(IconData icon, String text) {
    return Row(
      children: [
        Container(
          padding: EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Color(0xFFA72608).withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Color(0xFFA72608), size: 24),
        ),
        SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 14, color: Color(0xFF090C02)),
          ),
        ),
      ],
    );
  }

  void _initializePrompts() {
    final allPrompts = [
      FacePrompt(type: PromptType.blink, instruction: 'Blink your eyes'),
      FacePrompt(type: PromptType.smile, instruction: 'Smile'),
      FacePrompt(
        type: PromptType.headShakeVertical,
        instruction: 'Nod your head up and down',
      ),
      FacePrompt(
        type: PromptType.headShakeHorizontal,
        instruction: 'Shake your head left and right',
      ),
      FacePrompt(
        type: PromptType.moveFarther,
        instruction: 'Move camera farther',
      ),
      FacePrompt(
        type: PromptType.moveCloser,
        instruction: 'Move camera closer',
      ),
    ];

    allPrompts.shuffle(math.Random());
    // Take only 3-4 random prompts instead of all 6
    final count = 3 + math.Random().nextInt(2); // randomly 3 or 4
    _prompts = allPrompts.take(count).toList();

    setState(() {});
  }

  Future<void> _initializeCamera() async {
    _perf.begin('total'); // ── PERF
    _perf.begin('camera_init'); // ── PERF

    try {
      if (_cameraController != null) {
        try {
          await _cameraController!.stopImageStream();
        } catch (_) {}
        await _cameraController!.dispose();
        _cameraController = null;
      }

      _cameras = await availableCameras();
      if (_cameras!.isNotEmpty) {
        final frontCamera = _cameras!.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.front,
          orElse: () => _cameras!.first,
        );

        _cameraController = CameraController(
          frontCamera,
          ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.nv21,
        );

        await _cameraController!.initialize();
        _perf.end('camera_init'); // ── PERF

        if (mounted) {
          setState(() {});
          _startFaceDetection();
        }
      }
    } catch (e) {
      _perf.end('camera_init'); // ── PERF: always end
      debugPrint('❌ Camera initialization error: $e');
      _showError('Failed to initialize camera');
    }
  }

  void _startFaceDetection() {
    if (_cameraController == null || !_cameraController!.value.isInitialized)
      return;

    _cameraController!.startImageStream((CameraImage image) async {
      if (_isDetecting || _currentPrompt == null) return;
      if (_currentPrompt!.state == PromptState.success) return;
      if (_currentPrompt!.state == PromptState.failed) return;

      _isDetecting = true;

      try {
        final inputImage = _convertCameraImage(image);
        if (inputImage == null) return;

        final faces = await _faceDetector.processImage(inputImage);

        if (mounted) {
          setState(() {
            if (faces.isNotEmpty) {
              // ── PERF: record first face detection once ───────────────────────
              if (!_perf.snapshot.containsKey('first_face_detected')) {
                _perf.end('camera_init'); // guard
                _perf.begin('first_face_detected');
                _perf.end('first_face_detected');
                _perf.begin('liveness_prompts'); // start prompts phase timer
              }

              _detectedFace = faces.first;
              _checkFaceInBounds();
              if (_faceInBounds) {
                if (_useMesh) {
                  _runMeshValidation(inputImage);
                } else {
                  _validateCurrentPrompt();
                }
              }
            } else {
              _detectedFace = null;
              _faceInBounds = false;
            }
          });
        }
      } catch (e) {
        debugPrint('Detection error: $e');
      } finally {
        _isDetecting = false;
      }
    });
  }

  InputImage? _convertCameraImage(CameraImage image) {
    try {
      final camera = _cameras!.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
      );

      final sensorOrientation = camera.sensorOrientation;
      InputImageRotation? rotation;

      if (sensorOrientation == 90) {
        rotation = InputImageRotation.rotation90deg;
      } else if (sensorOrientation == 270) {
        rotation = InputImageRotation.rotation270deg;
      } else if (sensorOrientation == 180) {
        rotation = InputImageRotation.rotation180deg;
      } else {
        rotation = InputImageRotation.rotation0deg;
      }

      final format = InputImageFormatValue.fromRawValue(image.format.raw);
      if (format == null) {
        print('❌ Unsupported image format: ${image.format.raw}');
        return null;
      }

      final plane = image.planes.first;

      return InputImage.fromBytes(
        bytes: plane.bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: format,
          bytesPerRow: plane.bytesPerRow,
        ),
      );
    } catch (e) {
      print('❌ Image conversion error: $e');
      return null;
    }
  }

  void _checkFaceInBounds() {
    if (_detectedFace == null || _cameraController == null) {
      _faceInBounds = false;
      return;
    }

    final faceBounds = _detectedFace!.boundingBox;
    _faceInBounds = faceBounds.width > 50 && faceBounds.height > 50;
  }

  void _validateCurrentPrompt() {
    if (_detectedFace == null || _currentPrompt == null) return;

    if (_currentPrompt!.state == PromptState.waiting) {
      setState(() {
        _currentPrompt!.state = PromptState.inProgress;
      });
    }

    if (_currentPrompt!.state == PromptState.inProgress) {
      final result = _livenessValidator.validatePrompt(
        _detectedFace!,
        _currentPrompt!.type,
      );

      if (result.isValid) {
        setState(() {
          _currentPrompt!.state = PromptState.success;
        });
        // Liveness confirmed — no embedding here, steady phase owns all captures
        Future.delayed(Duration(milliseconds: 1500), () {
          _nextPrompt();
        });
      }
    }
  }

  Future<void> _runMeshValidation(InputImage inputImage) async {
    if (_currentPrompt == null) return;
    if (_currentPrompt!.state == PromptState.success) return;
    if (_currentPrompt!.state == PromptState.failed) return;

    final meshResult = await _faceMeshService.detectMesh(inputImage);

    if (!mounted) return;

    if (meshResult == null) {
      _validateCurrentPrompt();
      return;
    }

    if (_currentPrompt!.state == PromptState.waiting) {
      setState(() => _currentPrompt!.state = PromptState.inProgress);
    }

    if (_currentPrompt!.state != PromptState.inProgress) return;

    final result = _meshValidator.validatePrompt(
      meshResult,
      _currentPrompt!.type,
    );

    if (!mounted) return;

    if (result.timedOut == true) {
      setState(() => _currentPrompt!.state = PromptState.failed);
      return;
    }

    if (result.isValid) {
      setState(() => _currentPrompt!.state = PromptState.success);

      // ── Capture a liveness embedding at the moment of success ─────────────
      // This gives us a frame with a different expression/angle than steady
      // phase, making the stored gallery more robust to variation.
      _captureLivenessEmbedding();

      if (!mounted) return;
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) _nextPrompt();
      });
    }
  }

  Future<void> _captureLivenessEmbedding() async {
    if (_cameraController == null || _detectedFace == null) return;
    try {
      final XFile photo = await _cameraController!.takePicture();
      final bytes = await photo.readAsBytes();
      final fullImage = img.decodeImage(bytes);
      if (fullImage == null) return;

      final inputImageFromFile = InputImage.fromFilePath(photo.path);
      final facesInPhoto = await _faceDetector.processImage(inputImageFromFile);
      if (facesInPhoto.isEmpty) return;

      final cropped = _faceRecognition.cropFace(
        fullImage,
        facesInPhoto.first.boundingBox,
      );
      if (cropped.width < 50 || cropped.height < 50) return;

      final embedding = await _faceRecognition.generateEmbedding(cropped);
      _capturedEmbeddings.add(embedding);
      debugPrint(
        '🎭 Liveness embedding captured — total: ${_capturedEmbeddings.length}',
      );
    } catch (e) {
      debugPrint('⚠️ Liveness embedding capture failed: $e');
    }
  }

  void _nextPrompt() {
    if (_currentPromptIndex < _prompts.length - 1) {
      setState(() {
        _currentPromptIndex++;
        _livenessValidator.reset();
        _meshValidator.reset();
      });
    } else {
      _perf.end('liveness_prompts'); // ── PERF: all prompts done
      setState(() => _isSteadyCapture = true);
      _runSteadyCapture();
    }
  }

  void _retryPrompt() {
    setState(() {
      _currentPrompt!.state = PromptState.waiting;
      _livenessValidator.reset();
      _meshValidator.reset();
    });
    // Restart stream in case it stopped
    if (_cameraController != null &&
        _cameraController!.value.isInitialized &&
        !_cameraController!.value.isStreamingImages) {
      _startFaceDetection();
    }
  }

  Future<void> _runSteadyCapture() async {
    if (_cameraController == null) {
      _finalizeRegistration();
      return;
    }

    try {
      _perf.begin('stream_stop'); // ── PERF
      await _cameraController!.stopImageStream();
      _perf.end('stream_stop'); // ── PERF

      _perf.begin('sensor_stabilize'); // ── PERF
      await Future.delayed(const Duration(milliseconds: 100));
      _perf.end('sensor_stabilize'); // ── PERF
      final lastFace = _detectedFace;
      if (lastFace == null) {
        _finalizeRegistration();
        return;
      }

      _perf.begin('steady_capture_5_frames'); // ── PERF
      // Capture all photos first (fast), then run inference in parallel
      final List<XFile> photos = [];
      for (int i = 0; i < _steadyCaptureCount; i++) {
        if (!mounted) break;
        final XFile photo = await _cameraController!.takePicture();
        photos.add(photo);
        // Minimal gap — just enough for the sensor to re-expose
        if (i < _steadyCaptureCount - 1) {
          await Future.delayed(const Duration(milliseconds: 80));
        }
      }

      debugPrint('📷 ${photos.length} photos taken — running inference...');

      // Run face detect + embedding in parallel across all photos
      final futures = photos.map((photo) async {
        final bytes = await photo.readAsBytes();
        final fullImage = img.decodeImage(bytes);
        if (fullImage == null) return null;

        final inputImageFromFile = InputImage.fromFilePath(photo.path);
        final facesInPhoto = await _faceDetector.processImage(
          inputImageFromFile,
        );
        if (facesInPhoto.isEmpty) {
          debugPrint('⚠️ No face in photo — skipping');
          return null;
        }

        final cropped = _faceRecognition.cropFace(
          fullImage,
          facesInPhoto.first.boundingBox,
        );
        if (cropped.width < 50 || cropped.height < 50) {
          debugPrint('⚠️ Crop too small — skipping');
          return null;
        }

        return await _faceRecognition.generateEmbedding(cropped);
      });

      final results = await Future.wait(futures);
      for (final emb in results) {
        if (emb != null) {
          _steadyEmbeddings.add(emb);
          debugPrint(
            '📸 Steady frame ${_steadyEmbeddings.length}/$_steadyCaptureCount',
          );
        }
      }

      _perf.end('steady_capture_5_frames'); // ── PERF
    } catch (e) {
      _perf.end('steady_capture_5_frames'); // ── PERF: always end
      debugPrint('⚠️ Steady capture partial failure: $e');
    }

    _finalizeRegistration();
  }

  Future<void> _finalizeRegistration() async {
    setState(() => _isSaving = true);

    try {
      try {
        if (_cameraController!.value.isStreamingImages) {
          await _cameraController!.stopImageStream();
        }
      } catch (_) {}

      if (_steadyEmbeddings.isEmpty) {
        throw Exception('No steady frames captured — please retry');
      }

      // ── Merge liveness + steady embeddings into one gallery ───────────────
      // Liveness frames: different expressions/angles (smile, nod, etc.)
      // Steady frames: front-facing, neutral — good baseline
      // Together they cover more variation than steady-only.
      final allEmbeddings = [..._capturedEmbeddings, ..._steadyEmbeddings];
      debugPrint(
        '📊 Gallery: ${_capturedEmbeddings.length} liveness + '
        '${_steadyEmbeddings.length} steady = ${allEmbeddings.length} total',
      );

      _perf.begin('average_and_normalize');
      // Average uses all frames; stored gallery uses all frames individually
      final avgEmbedding = _calculateAverageEmbedding(allEmbeddings);
      _perf.end('average_and_normalize');

      _perf.begin('supabase_upsert');
      await _saveFaceData(avgEmbedding, allEmbeddings);
      _perf.end('supabase_upsert');
      _perf.end('total'); // ── PERF: full flow done
      await _perf.report();

      setState(() {
        _isSaving = false;
        _registrationComplete = true;
        _finalEmbedding = avgEmbedding;
      });
    } catch (e) {
      _perf.end('total');
      await _perf.report();
      setState(() => _isSaving = false);
      _showError('Failed to finalize registration: ${e.toString()}');
      _startFaceDetection();
    }
  }

  List<double> _calculateAverageEmbedding(List<List<double>> embeddings) {
    final dimensions = embeddings.first.length;
    final avgEmbedding = List<double>.filled(dimensions, 0.0);

    for (var embedding in embeddings) {
      for (int i = 0; i < dimensions; i++) {
        avgEmbedding[i] += embedding[i];
      }
    }

    for (int i = 0; i < dimensions; i++) {
      avgEmbedding[i] /= embeddings.length;
    }

    // Normalize
    final norm = avgEmbedding.fold<double>(0.0, (s, v) => s + v * v);
    final magnitude = math.sqrt(norm);

    return avgEmbedding.map((v) => v / magnitude).toList();
  }

  Future<void> _saveFaceData(
    List<double> embedding,
    List<List<double>> allEmbeddings,
  ) async {
    final existing = await SupabaseConfig.client
        .from('face_embeddings')
        .select('id')
        .eq('user_id', widget.userId)
        .maybeSingle();

    if (existing != null) {
      print('⚠️ Re-enrollment detected for user ${widget.userId}');
    }

    await SupabaseConfig.client.from('face_embeddings').upsert({
      'user_id': widget.userId,
      'embedding': embedding, // averaged (fallback)
      'embeddings': allEmbeddings, // full gallery (liveness + steady)
      'model': 'facenet',
      'version': '1.0',
      'dimensions': embedding.length,
      'capture_count': allEmbeddings.length,
      'updated_at': DateTime.now().toIso8601String(),
    }, onConflict: 'user_id');

    print(
      '✅ Saved to face_embeddings — '
      '${embedding.length} dims, ${allEmbeddings.length} total captures '
      '(${_capturedEmbeddings.length} liveness + ${_steadyEmbeddings.length} steady)',
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Color(0xFFA72608)),
    );
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    _faceDetector.close();
    _animationController.dispose();
    _faceRecognition.dispose();
    _faceMeshService.dispose();
    super.dispose();
  }

  // CONTINUE TO PART 2 FOR BUILD METHOD AND UI WIDGETS
  // CONTINUED FROM PART 1
  // ADD THIS TO THE END OF THE CLASS (before the last closing brace)

  @override
  Widget build(BuildContext context) {
    if (_showWelcome) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFA72608)),
        ),
      );
    }

    if (_registrationComplete) {
      return _buildResultsScreen();
    }

    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFA72608)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(height: 20),
            _buildInstructionCard(),
            SizedBox(height: 20),
            Expanded(child: _buildCameraBox()),
            SizedBox(height: 20),
            _buildProgressIndicator(),
            SizedBox(height: 20),
            if (_currentPrompt?.state == PromptState.failed)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: _buildRetryButton(),
              ),
            SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildInstructionCard() {
    // ── Steady capture phase ──────────────────────────────────────────────────
    if (_isSteadyCapture) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        margin: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.green, width: 3),
          boxShadow: [
            BoxShadow(
              color: Colors.green.withOpacity(0.2),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.face_retouching_natural,
                color: Colors.green,
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            const Expanded(
              child: Text(
                'Hold Steady — Final Capture',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF090C02),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // ── Brief success transition between prompts ───────────────────────────────
    // Shows while the 1500ms delay runs after a prompt succeeds
    if (_currentPrompt?.state == PromptState.success) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        margin: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.green, width: 3),
          boxShadow: [
            BoxShadow(
              color: Colors.green.withOpacity(0.2),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.check_circle,
                color: Colors.green,
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _currentPrompt!.displayText,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Animated dots to signal "loading next step"
                  AnimatedBuilder(
                    animation: _animationController,
                    builder: (context, child) {
                      final phase = _animationController.value;
                      return Row(
                        children: List.generate(3, (i) {
                          final active = (phase * 3).floor() % 3 == i;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.only(right: 4),
                            width: active ? 10 : 6,
                            height: active ? 10 : 6,
                            decoration: BoxDecoration(
                              color: active
                                  ? Colors.green
                                  : Colors.green.withOpacity(0.3),
                              shape: BoxShape.circle,
                            ),
                          );
                        }),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (_currentPrompt == null) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      margin: EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _getPromptColor(), width: 3),
        boxShadow: [
          BoxShadow(
            color: _getPromptColor().withOpacity(0.2),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _getPromptColor().withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _getPromptIcon(),
                  color: _getPromptColor(),
                  size: 32,
                ),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Text(
                  _currentPrompt!.displayText,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF090C02),
                  ),
                ),
              ),
            ],
          ),
          if (!_faceInBounds && _currentPrompt!.state != PromptState.success)
            Padding(
              padding: EdgeInsets.only(top: 12),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange, width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning_amber, color: Colors.orange, size: 16),
                    SizedBox(width: 8),
                    Text(
                      'Position your face in the frame',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.orange[900],
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCameraBox() {
    return Center(
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: _faceInBounds ? Colors.green : Color(0xFFBBC5AA),
            width: 4,
          ),
          boxShadow: [
            BoxShadow(
              color: (_faceInBounds ? Colors.green : Color(0xFFBBC5AA))
                  .withOpacity(0.3),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: AspectRatio(
          aspectRatio: 0.75,
          child: Stack(
            children: [
              Positioned.fill(child: CameraPreview(_cameraController!)),
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _animationController,
                  builder: (context, child) {
                    return CustomPaint(
                      painter: FaceOverlayPainter(
                        state: _currentPrompt?.state ?? PromptState.waiting,
                        currentPrompt: _currentPrompt?.type,
                        progress: 0.0,
                        animationValue: _animationController.value,
                        faceInBounds: _faceInBounds,
                      ),
                    );
                  },
                ),
              ),
              if (_isSaving)
                Positioned.fill(
                  child: Container(
                    color: Colors.black87,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            color: Color(0xFFA72608),
                            strokeWidth: 3,
                          ),
                          SizedBox(height: 24),
                          Text(
                            'Processing ${_steadyEmbeddings.length} steady captures...',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressIndicator() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(_prompts.length, (index) {
          final prompt = _prompts[index];
          final isActive = index == _currentPromptIndex;
          final isCompleted = prompt.state == PromptState.success;

          return AnimatedContainer(
            duration: Duration(milliseconds: 300),
            margin: EdgeInsets.symmetric(horizontal: 4),
            width: isActive ? 40 : 12,
            height: 12,
            decoration: BoxDecoration(
              color: isCompleted
                  ? Colors.green
                  : (isActive ? Color(0xFFA72608) : Colors.white),
              borderRadius: BorderRadius.circular(6),
              boxShadow: isActive || isCompleted
                  ? [
                      BoxShadow(
                        color: (isCompleted ? Colors.green : Color(0xFFA72608))
                            .withOpacity(0.4),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
          );
        }),
      ),
    );
  }

  Widget _buildRetryButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: _retryPrompt,
        icon: Icon(Icons.refresh, color: Colors.white),
        label: Text(
          'Retry',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Color(0xFFA72608),
          padding: EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildResultsScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 16),

              // ── Success badge ───────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      Colors.green.withOpacity(0.15),
                      Colors.green.withOpacity(0.04),
                    ],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.green.shade300, width: 2),
                ),
                child: const Icon(
                  Icons.verified_user_rounded,
                  size: 72,
                  color: Colors.green,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Registration Complete!',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF090C02),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Your face has been securely enrolled.',
                style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),

              // ── Summary card ────────────────────────────────────────────────
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Card header
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 18,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFA72608),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.analytics_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Registration Summary',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Stats grid
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _buildStatTile(
                                  icon: Icons.camera_alt_rounded,
                                  label: 'Frames Captured',
                                  value: '${_steadyEmbeddings.length}',
                                  color: Colors.blue,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildStatTile(
                                  icon: Icons.straighten_rounded,
                                  label: 'Embedding Dims',
                                  value: '${_finalEmbedding?.length ?? 0}',
                                  color: Colors.purple,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _buildStatTile(
                                  icon: Icons.psychology_rounded,
                                  label: 'Model',
                                  value: 'FaceNet',
                                  color: const Color(0xFFA72608),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildStatTile(
                                  icon: Icons.task_alt_rounded,
                                  label: 'Checks Passed',
                                  value:
                                      '${_prompts.length}/${_prompts.length}',
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Liveness steps passed
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Liveness Challenges',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ..._prompts.map(
                              (p) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                        color: Colors.green,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.check,
                                        color: Colors.white,
                                        size: 12,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      p.instruction,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: Color(0xFF090C02),
                                      ),
                                    ),
                                  ],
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

              const SizedBox(height: 32),

              // ── Action buttons ──────────────────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        if (_cameraController != null) {
                          try {
                            await _cameraController!.stopImageStream();
                          } catch (_) {}
                          await _cameraController!.dispose();
                          _cameraController = null;
                        }
                        setState(() {
                          _registrationComplete = false;
                          _finalEmbedding = null;
                          _capturedEmbeddings.clear();
                          _steadyEmbeddings.clear();
                          _isSteadyCapture = false;
                          _currentPromptIndex = 0;
                          for (final p in _prompts) {
                            p.state = PromptState.waiting;
                          }
                        });
                        await _initializeCamera();
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text(
                        'Repeat',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFA72608),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: const BorderSide(
                          color: Color(0xFFA72608),
                          width: 2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _showSetupCompleteDialog,
                      icon: const Icon(
                        Icons.arrow_forward_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                      label: const Text(
                        'Continue',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFA72608),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  void _showSetupCompleteDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Color(0xFFDDE2C6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: Color(0xFFBBC5AA), width: 2),
        ),
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.check_circle, size: 60, color: Colors.green),
              ),
              SizedBox(height: 24),
              Text(
                'Setup Complete!',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF090C02),
                ),
              ),
              SizedBox(height: 16),
              Text(
                'Your face registration is complete. You are now ready to borrow bikes!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Color(0xFF090C02).withOpacity(0.8),
                ),
              ),
              SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    if (_cameraController != null) {
                      try {
                        await _cameraController!.stopImageStream();
                      } catch (_) {}
                      await _cameraController!.dispose();
                      _cameraController = null;
                    }

                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => MainNavigation()),
                      (route) => false,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFFA72608),
                    padding: EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Go to Home',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatTile({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Color _getPromptColor() {
    if (_currentPrompt == null) return Color(0xFFBBC5AA);

    switch (_currentPrompt!.state) {
      case PromptState.waiting:
        return Color(0xFFBBC5AA);
      case PromptState.inProgress:
        return Colors.orange;
      case PromptState.success:
        return Colors.green;
      case PromptState.failed:
        return Color(0xFFA72608);
    }
  }

  IconData _getPromptIcon() {
    if (_currentPrompt == null) return Icons.face;

    switch (_currentPrompt!.type) {
      case PromptType.blink:
        return Icons.remove_red_eye;
      case PromptType.smile:
        return Icons.sentiment_satisfied;
      case PromptType.headShakeVertical:
        return Icons.unfold_more;
      case PromptType.headShakeHorizontal:
        return Icons.unfold_more_double;
      case PromptType.moveFarther:
        return Icons.zoom_out;
      case PromptType.moveCloser:
        return Icons.zoom_in;
    }
  }
}
