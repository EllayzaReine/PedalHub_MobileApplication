import 'dart:math' as math;
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_face_mesh_detection/google_mlkit_face_mesh_detection.dart';
import 'package:image/image.dart' as img;
import '../../config/supabase_config.dart';
import '../../services/face_recognition_service.dart';
import '../../services/face_mesh_service.dart';
import '../../services/mesh_liveness_validator.dart';
import '../../models/face_prompt.dart';
import '../../services/face_perf_logger.dart';
import '../face_registration_screen_advanced.dart'; // DEV: for re-enroll button

class QuickFaceVerificationScreen extends StatefulWidget {
  final String userId;
  final int sessionId;
  final String sessionType; // 'short_term' or 'semestral'
  final VoidCallback onVerified;

  const QuickFaceVerificationScreen({
    Key? key,
    required this.userId,
    required this.sessionId,
    required this.sessionType,
    required this.onVerified,
  }) : super(key: key);

  @override
  State<QuickFaceVerificationScreen> createState() =>
      _QuickFaceVerificationScreenState();
}

class _QuickFaceVerificationScreenState
    extends State<QuickFaceVerificationScreen>
    with SingleTickerProviderStateMixin {
  // ── Camera ─────────────────────────────────────────────────────────────────
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isDetecting = false;
  bool _isVerifying = false;

  // ── Detectors ──────────────────────────────────────────────────────────────
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      enableLandmarks: true,
      performanceMode: FaceDetectorMode.accurate,
    ),
  );

  final FaceRecognitionService _faceRecognition = FaceRecognitionService();
  final FaceMeshService _faceMeshService = FaceMeshService();
  final MeshLivenessValidator _meshValidator = MeshLivenessValidator();
  bool _useMesh = false;
  // ── Blink challenge (phase 1) ───────────────────────────────────────────────
  bool _blinkPassed = false;

  // ── Smile state (phase 2) ──────────────────────────────────────────────────
  int _smileFrameCount = 0;
  bool _smilePassed = false;

  // ── Second challenge (phase 3) ─────────────────────────────────────────────
  PromptType? _secondChallenge;
  bool _secondChallengePassed = false;

  // ── Steady capture phase (phase 4) ────────────────────────────────────────
  bool _steadyPhase = false;
  bool _steadyPassed = false;
  int _steadyFrameCount = 0;
  static const int _steadyFramesRequired = 5;
  // ── Retry / lockout ────────────────────────────────────────────────────────
  int _retryCount = 0;
  static const int maxRetries = 3;
  bool _isLockedOut = false;

  // ── Perf logging ───────────────────────────────────────────────────────────  ← ADD FROM HERE
  final FacePerfLogger _perf = FacePerfLogger('verification');
  final List<Map<String, int>> _perfRuns = [];

  // ── Face state ─────────────────────────────────────────────────────────────
  Face? _detectedFace;
  bool _faceInFrame = false;

  // ── Threshold ──────────────────────────────────────────────────────────────
  static const double SIMILARITY_THRESHOLD = 0.75;
  static const int _verifyFrames = 3;

  // ── TEST MODE ───────────────────────────────────────────────────────────────
  bool _testMode = false; // toggled at runtime via button
  static const int _totalAttempts = 20;
  static const int _registeredAttempts = 10;
  static const int _impostorAttempts = 10;

  int _attemptNo = 0;
  String _currentUserType = 'registered'; // 'registered' or 'impostor'
  final List<Map<String, dynamic>> _testResults = [];

  late AnimationController _animationController;
  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _faceRecognition.initialize();
      _pickSecondChallenge();
      _initializeMesh();
      if (_testMode) {
        _showUserTypeDialog();
      } else {
        _initializeCamera();
      }
    });
  }

  void _initializeMesh() {
    try {
      _faceMeshService.initialize();
      setState(() => _useMesh = true);
      print('✅ FaceMesh initialized for verification');
    } catch (e) {
      print('⚠️ FaceMesh failed — using MLKit fallback: $e');
    }
  }

  void _pickSecondChallenge() {
    final options = [
      PromptType.headShakeHorizontal,
      PromptType.headShakeVertical,
      PromptType.blink,
    ];
    options.shuffle(math.Random());
    setState(() => _secondChallenge = options.first);
  }

  // ── Camera ─────────────────────────────────────────────────────────────────

  Future<void> _initializeCamera() async {
    _perf.begin('total'); // ── PERF: total flow start
    _perf.begin('camera_init'); // ── PERF

    try {
      await _cameraController?.dispose();
      _cameraController = null;

      _cameras = await availableCameras();
      if (_cameras == null || _cameras!.isEmpty) {
        throw Exception('No cameras available');
      }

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

      if (!mounted) return;
      setState(() {});
      _startFaceDetection();
    } catch (e) {
      _perf.end('camera_init'); // ── PERF: end even on error
      debugPrint('❌ Camera error: $e');
      _showError('Failed to initialize camera');
    }
  }

  void _startFaceDetection() {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }

    _cameraController!.startImageStream((CameraImage image) async {
      if (_isDetecting || _isVerifying || _isLockedOut) return;
      _isDetecting = true;

      try {
        final inputImage = _convertCameraImage(image);
        if (inputImage == null) {
          _isDetecting = false;
          return;
        }

        final faces = await _faceDetector.processImage(inputImage);

        if (mounted) {
          if (faces.isNotEmpty) {
            _detectedFace = faces.first;
            if (mounted) setState(() => _faceInFrame = true);
            if (_useMesh) {
              _runMeshLiveness(inputImage);
            } else {
              _detectSmileFallback();
            }
          } else {
            _detectedFace = null;
            if (mounted) setState(() => _faceInFrame = false);
          }
        }
      } catch (e) {
        print('Detection error: $e');
      }

      _isDetecting = false;
    });
  }

  InputImage? _convertCameraImage(CameraImage image) {
    try {
      final camera = _cameras!.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );

      InputImageRotation rotation;
      switch (camera.sensorOrientation) {
        case 90:
          rotation = InputImageRotation.rotation90deg;
          break;
        case 270:
          rotation = InputImageRotation.rotation270deg;
          break;
        case 180:
          rotation = InputImageRotation.rotation180deg;
          break;
        default:
          rotation = InputImageRotation.rotation0deg;
      }

      final format = InputImageFormatValue.fromRawValue(image.format.raw);
      if (format == null) return null;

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

  // ── Mesh liveness (primary) ────────────────────────────────────────────────
  Future<void> _runMeshLiveness(InputImage inputImage) async {
    if (_isLockedOut || _isVerifying) return;

    if (!_perf.snapshot.containsKey('first_face_detected')) {
      _perf.end('camera_init');
      _perf.begin('first_face_detected');
      _perf.end('first_face_detected');
    }

    final meshResult = await _faceMeshService.detectMesh(inputImage);

    if (meshResult == null) {
      _detectSmileFallback();
      return;
    }

    // ── Phase 1: Smile ────────────────────────────────────────────────────────
    if (!_smilePassed) {
      if (!_perf.snapshot.containsKey('phase1_smile')) {
        _perf.begin('phase1_smile');
      }

      final result = _meshValidator.validatePrompt(
        meshResult,
        PromptType.smile,
      );
      if (result.timedOut == true) {
        _smileFrameCount = 0;
        _meshValidator.reset();
        return;
      }

      if (result.isValid) {
        _smileFrameCount++;
        debugPrint('😁 Mesh smile confirmed — frame $_smileFrameCount/5');
        if (_smileFrameCount >= 5) {
          // must hold smile across 5 consecutive valid frames
          _perf.end('phase1_smile');
          _perf.begin('phase2_challenge');
          setState(() {
            _smilePassed = true;
            _blinkPassed = true;
          });
          _meshValidator.reset();
          _smileFrameCount = 0;
        }
      } else {
        _smileFrameCount = 0; // not smiling — reset streak
      }
      return;
    }

    // ── Phase 2: Random challenge (blink / head shake L-R / head shake U-D) ──
    if (!_secondChallengePassed && _secondChallenge != null) {
      final result = _meshValidator.validatePrompt(
        meshResult,
        _secondChallenge!,
      );
      if (result.timedOut == true) {
        _meshValidator.reset();
        return;
      }

      if (result.isValid) {
        _perf.end('phase2_challenge');
        _perf.begin('phase3_steady');
        setState(() {
          _secondChallengePassed = true;
          _steadyPhase = true;
        });
        _meshValidator.reset();
      }
      return;
    }

    // ── Phase 4: Steady capture ───────────────────────────────────────────────
    if (_steadyPhase && !_steadyPassed) {
      _steadyFrameCount++;
      if (_steadyFrameCount >= _steadyFramesRequired) {
        _perf.end('phase4_steady');
        setState(() => _steadyPassed = true);
        _verifyFace();
      }
    }
  }

  // ── MLKit blink fallback ───────────────────────────────────────────────────
  void _detectSmileFallback() {
    if (_detectedFace == null || _isLockedOut) return;

    if (_smilePassed && _secondChallengePassed) {
      _detectSteadyFallback();
      return;
    }

    if (_smilePassed) {
      _detectSecondChallengeFallback();
      return;
    }

    // ── Phase 1 fallback: smile (requires sustained detection) ───────────────
    if (!_smilePassed) {
      final smile = _detectedFace!.smilingProbability ?? 0.0;
      if (smile > 0.75) {
        // raised from 0.5
        _smileFrameCount++;
        if (_smileFrameCount >= 8) {
          // raised from 3
          setState(() {
            _smilePassed = true;
            _blinkPassed = true;
          });
        }
      } else {
        _smileFrameCount = 0; // hard reset instead of gradual decay
      }
      return;
    }
  }

  void _detectSecondChallengeFallback() {
    if (_detectedFace == null) return;
    final smile = _detectedFace!.smilingProbability ?? 0.0;
    if (smile > 0.75) {
      setState(() {
        _secondChallengePassed = true;
        _steadyPhase = true;
      });
      // _verifyFace() will be triggered by _detectSteadyFallback
    }
  }

  // NEW method
  void _detectSteadyFallback() {
    if (_steadyPassed || _isVerifying) return;
    if (_faceInFrame) {
      _steadyFrameCount++;
      if (_steadyFrameCount >= _steadyFramesRequired) {
        setState(() => _steadyPassed = true);
        _verifyFace();
      }
    } else {
      _steadyFrameCount = 0; // face left — reset countdown
    }
  }

  // ── Face verification ──────────────────────────────────────────────────────
  Future<void> _verifyFace() async {
    if (_isVerifying || _cameraController == null || _detectedFace == null)
      return;
    setState(() => _isVerifying = true);

    try {
      _perf.begin('stream_stop');
      await _cameraController!.stopImageStream();
      _perf.end('stream_stop');

      final faceBox = _detectedFace!.boundingBox;
      if (faceBox.width < 60 || faceBox.height < 60) {
        throw Exception('Face too small — please move closer');
      }

      // ── Multi-shot: capture photos, re-detect face on each still ──────────
      // We do NOT reuse the stream bounding box — the still image has different
      // resolution and orientation than the stream, so the box is wrong.
      // Instead we run the face detector directly on each decoded photo.
      _perf.begin('take_picture');
      final List<List<double>> capturedEmbeddings = [];

      for (int i = 0; i < _verifyFrames; i++) {
        final XFile photo = await _cameraController!.takePicture();
        final bytes = await photo.readAsBytes();
        img.Image? fullImage = img.decodeImage(bytes);
        if (fullImage == null) continue;

        // Detect face directly on the still photo bytes (correct resolution)
        final inputImageFromFile = InputImage.fromFilePath(photo.path);
        final facesInPhoto = await _faceDetector.processImage(
          inputImageFromFile,
        );

        if (facesInPhoto.isEmpty) {
          debugPrint('⚠️ No face in still photo $i — skipping');
          continue;
        }

        // Use the bounding box from the still photo's own detection
        final stillFaceBox = facesInPhoto.first.boundingBox;

        final croppedFace = _faceRecognition.cropFace(fullImage, stillFaceBox);
        if (croppedFace.width < 50 || croppedFace.height < 50) {
          debugPrint('⚠️ Crop too small on photo $i — skipping');
          continue;
        }

        final embedding = await _faceRecognition.generateEmbedding(croppedFace);
        capturedEmbeddings.add(embedding);
        debugPrint(
          '📸 Verify frame ${capturedEmbeddings.length}/$_verifyFrames captured',
        );

        if (i < _verifyFrames - 1) {
          await Future.delayed(const Duration(milliseconds: 150));
        }
      }
      _perf.end('take_picture');

      if (capturedEmbeddings.isEmpty) {
        throw Exception(
          'No face detected in photos — ensure good lighting and face the camera',
        );
      }

      // Average captured embeddings then normalize
      _perf.begin('mobilefacenet_inference');
      final dims = capturedEmbeddings.first.length;
      final avgEmbedding = List<double>.filled(dims, 0.0);
      for (final emb in capturedEmbeddings) {
        for (int i = 0; i < dims; i++) avgEmbedding[i] += emb[i];
      }
      for (int i = 0; i < dims; i++)
        avgEmbedding[i] /= capturedEmbeddings.length;
      final norm = avgEmbedding.fold<double>(0.0, (s, v) => s + v * v);
      final magnitude = math.sqrt(norm);
      final currentEmbedding = avgEmbedding.map((v) => v / magnitude).toList();
      _perf.end('mobilefacenet_inference');

      // ── Fetch stored embeddings (multi + fallback to single) ──────────────
      _perf.begin('supabase_fetch');
      final embeddingData = await SupabaseConfig.client
          .from('face_embeddings')
          .select('embedding, embeddings, model, version, dimensions')
          .eq('user_id', widget.userId)
          .single();
      _perf.end('supabase_fetch');

      if (embeddingData['model'] != 'facenet') {
        throw Exception('Model mismatch — please re-enroll your face');
      }
      if (embeddingData['dimensions'] != 128) {
        throw Exception('Dimension mismatch — please re-enroll your face');
      }

      // ── Similarity: compare against all stored frames, take best match ───
      _perf.begin('cosine_similarity');
      double similarity = 0.0;

      final rawMulti = embeddingData['embeddings'];
      if (rawMulti != null) {
        // New accounts: stored as array of 5 embeddings — best match wins
        final storedEmbeddings = (rawMulti as List)
            .map((e) => List<double>.from(e as List))
            .toList();

        for (final stored in storedEmbeddings) {
          final s = _calculateSimilarity(currentEmbedding, stored);
          if (s > similarity) similarity = s;
        }
        debugPrint(
          '📊 Compared against ${storedEmbeddings.length} stored frames (max match)',
        );
      } else {
        // Old accounts: single averaged embedding — direct comparison
        final storedEmbedding = List<double>.from(embeddingData['embedding']);
        similarity = _calculateSimilarity(currentEmbedding, storedEmbedding);
        debugPrint('📊 Old account: single embedding comparison');
      }
      _perf.end('cosine_similarity');

      _perf.end('total');
      _perfRuns.add(Map.from(_perf.snapshot));
      await _perf.report();
      if (_perfRuns.length >= 3) {
        FacePerfLogger.aggregateRuns('verification', _perfRuns);
      }

      debugPrint('✅ Similarity: ${(similarity * 100).toStringAsFixed(2)}%');
      debugPrint(
        '✅ Threshold:  ${(SIMILARITY_THRESHOLD * 100).toStringAsFixed(2)}%',
      );

      final accepted = similarity >= SIMILARITY_THRESHOLD;

      if (_testMode) {
        setState(() => _isVerifying = false);
        await _saveTestResult(similarity: similarity, accepted: accepted);
      } else {
        if (accepted) {
          setState(() => _isVerifying = false);
          _showSuccessDialog(similarity);
        } else {
          setState(() => _isVerifying = false);
          _handleFailure(
            'Verification failed (${(similarity * 100).toStringAsFixed(1)}% / '
            '${(SIMILARITY_THRESHOLD * 100).toStringAsFixed(0)}% required). '
            'Ensure good lighting and face the camera directly.',
          );
        }
      }
    } catch (e) {
      _perf.end('total');
      await _perf.report();
      setState(() => _isVerifying = false);
      if (_testMode) {
        // Count errors as rejected for test purposes
        await _saveTestResult(similarity: 0.0, accepted: false);
      } else {
        _handleFailure('Verification error: ${e.toString()}');
      }
    }
  }

  double _calculateSimilarity(
    List<double> embedding1,
    List<double> embedding2,
  ) {
    double dotProduct = 0.0;
    double norm1 = 0.0;
    double norm2 = 0.0;

    for (int i = 0; i < embedding1.length; i++) {
      dotProduct += embedding1[i] * embedding2[i];
      norm1 += embedding1[i] * embedding1[i];
      norm2 += embedding2[i] * embedding2[i];
    }

    final mag1 = math.sqrt(norm1);
    final mag2 = math.sqrt(norm2);

    if (mag1 == 0 || mag2 == 0) return 0.0;
    return dotProduct / (mag1 * mag2);
  }

  // ── Retry / failure handling ───────────────────────────────────────────────

  void _handleFailure(String message) {
    _retryCount++;

    if (_retryCount >= maxRetries) {
      setState(() => _isLockedOut = true);
      _showError('Too many failed attempts. Locked out for 5 minutes.');
      // Show countdown dialog then pop after 5 minutes
      _showLockoutDialog();
      return;
    }

    _showError(
      '$message (${maxRetries - _retryCount} attempt'
      '${maxRetries - _retryCount == 1 ? '' : 's'} remaining)',
    );
    _resetDetection();
  }

  void _showLockoutDialog() {
    const lockoutDuration = Duration(minutes: 5);
    final unlockTime = DateTime.now().add(lockoutDuration);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            // Tick every second
            Future.delayed(const Duration(seconds: 1), () {
              if (context.mounted) setDialogState(() {});
            });

            final remaining = unlockTime.difference(DateTime.now());
            final done = remaining.isNegative;

            if (done) {
              // Auto-dismiss and pop verification screen
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  Navigator.of(context).pop(); // dialog
                  if (mounted)
                    Navigator.of(context).pop(); // verification screen
                }
              });
            }

            final minutes = remaining.inMinutes.clamp(0, 5);
            final seconds = remaining.inSeconds.remainder(60).clamp(0, 59);

            return Dialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFA72608).withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.lock_clock,
                        size: 40,
                        color: Color(0xFFA72608),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Account Locked',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF090C02),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Too many failed verification attempts.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: Colors.black54),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFA72608),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      done
                          ? 'Redirecting...'
                          : 'Please wait before trying again',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _resetDetection() {
    _blinkPassed = false;
    _smileFrameCount = 0;
    _smilePassed = false;
    _secondChallengePassed = false;
    _steadyPhase = false;
    _steadyPassed = false;
    _steadyFrameCount = 0;
    _meshValidator.reset();
    _pickSecondChallenge();
    _startFaceDetection();
  }

  // ── Success dialog ─────────────────────────────────────────────────────────
  void _showSuccessDialog(double similarity) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: const Color(0xFFDDE2C6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Color(0xFFBBC5AA), width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle,
                  size: 60,
                  color: Colors.green,
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Verification Successful!',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF090C02),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              // ── Dev score readout — remove before production ──
              const SizedBox(height: 16),
              const Text(
                'Your identity has been verified.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Color(0xFF090C02)),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    await _updateSessionAfterVerification();
                    if (mounted) {
                      Navigator.of(context).pop(); // pops dialog
                      Navigator.of(context).pop(); // pops face screen
                      widget.onVerified();
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFA72608),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Continue',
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

  Future<void> _updateSessionAfterVerification() async {
    // Login verification — no session to update
    if (widget.sessionType == 'login') return;

    try {
      if (widget.sessionType == 'short_term') {
        await SupabaseConfig.client
            .from('borrowing_sessions')
            .update({'ready_for_scanning': true})
            .eq('id', widget.sessionId);
      } else if (widget.sessionType == 'semestral') {
        final existingEvent = await SupabaseConfig.client
            .from('parking_events')
            .select('id')
            .eq('session_id', widget.sessionId)
            .eq('status', 'parked')
            .maybeSingle();

        if (existingEvent != null) {
          await SupabaseConfig.client
              .from('parking_events')
              .update({'ready_for_scanning': true})
              .eq('session_id', widget.sessionId)
              .eq('status', 'parked')
              .order('created_at', ascending: false)
              .limit(1);
        }
      }
    } catch (e) {
      print('❌ Error updating session: $e');
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  String _getSecondChallengeText() {
    switch (_secondChallenge) {
      case PromptType.blink:
        return 'Blink Your Eyes';
      case PromptType.headShakeHorizontal:
        return 'Shake Head Left & Right';
      case PromptType.headShakeVertical:
        return 'Nod Head Up & Down';
      default:
        return 'Hold Still...';
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFA72608),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ── TEST MODE: user type picker ────────────────────────────────────────────
  void _showUserTypeDialog() {
    // Guard: don't show if already at max attempts
    if (_testResults.length >= _totalAttempts) {
      _showTestSummaryDialog();
      return;
    }
    _attemptNo = _testResults.length + 1;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.science, color: Colors.blue, size: 36),
              ),
              const SizedBox(height: 16),
              Text(
                'Test Attempt $_attemptNo / $_totalAttempts',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF090C02),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Registered remaining: ${_registeredAttempts - _testResults.where((r) => r['user_type'] == 'registered').length}  •  '
                'Impostor remaining: ${_impostorAttempts - _testResults.where((r) => r['user_type'] == 'impostor').length}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              const Text(
                'Who is attempting verification?',
                style: TextStyle(fontSize: 15, color: Color(0xFF090C02)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final remaining =
                            _registeredAttempts -
                            _testResults
                                .where((r) => r['user_type'] == 'registered')
                                .length;
                        if (remaining <= 0) {
                          _showError('No registered attempts remaining');
                          return;
                        }
                        _currentUserType = 'registered';
                        Navigator.of(context).pop();
                        _startTestAttempt();
                      },
                      icon: const Icon(
                        Icons.person,
                        color: Colors.white,
                        size: 18,
                      ),
                      label: const Text(
                        'Registered',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final remaining =
                            _impostorAttempts -
                            _testResults
                                .where((r) => r['user_type'] == 'impostor')
                                .length;
                        if (remaining <= 0) {
                          _showError('No impostor attempts remaining');
                          return;
                        }
                        _currentUserType = 'impostor';
                        Navigator.of(context).pop();
                        _startTestAttempt();
                      },
                      icon: const Icon(
                        Icons.person_off,
                        color: Colors.white,
                        size: 18,
                      ),
                      label: const Text(
                        'Impostor',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _startTestAttempt() {
    _resetDetection();
    if (_cameraController == null) {
      _initializeCamera();
    } else {
      _startFaceDetection();
    }
  }

  // ── TEST MODE: save result + decide next step ──────────────────────────────
  Future<void> _saveTestResult({
    required double similarity,
    required bool accepted,
  }) async {
    final result = accepted ? 'Accepted' : 'Rejected';
    String classification;

    if (_currentUserType == 'registered') {
      classification = accepted ? 'TP' : 'FN';
    } else {
      classification = accepted ? 'FP' : 'TN';
    }

    final record = {
      'attempt_no': _attemptNo,
      'user_type': _currentUserType,
      'similarity': double.parse((similarity * 100).toStringAsFixed(2)),
      'result': result,
      'classification': classification,
      'created_at': DateTime.now().toIso8601String(),
    };

    _testResults.add(record);

    try {
      await SupabaseConfig.client.from('face_test_results').insert(record);
      debugPrint(
        '✅ Test result saved: $classification — ${(similarity * 100).toStringAsFixed(1)}%',
      );
    } catch (e) {
      debugPrint('⚠️ Failed to save test result: $e');
    }

    if (_testResults.length >= _totalAttempts) {
      _showTestSummaryDialog();
    } else {
      // Reset for next attempt
      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted) {
        _resetDetection();
        _showUserTypeDialog();
      }
    }
  }

  // ── TEST MODE: final summary dialog ───────────────────────────────────────
  void _showTestSummaryDialog() {
    final tp = _testResults.where((r) => r['classification'] == 'TP').length;
    final tn = _testResults.where((r) => r['classification'] == 'TN').length;
    final fp = _testResults.where((r) => r['classification'] == 'FP').length;
    final fn = _testResults.where((r) => r['classification'] == 'FN').length;
    final total = _testResults.length;

    final accuracy = (tp + tn) / total * 100;
    final precision = (tp + fp) > 0 ? tp / (tp + fp) * 100 : 0.0;
    final recall = (tp + fn) > 0 ? tp / (tp + fn) * 100 : 0.0;
    final far = (fp + tn) > 0 ? fp / (fp + tn) * 100 : 0.0;
    final frr = (tp + fn) > 0 ? fn / (tp + fn) * 100 : 0.0;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.bar_chart_rounded,
                  color: Colors.blue,
                  size: 40,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Test Complete',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '$total attempts recorded',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 24),

              // Confusion matrix
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'CONFUSION MATRIX',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey,
                    letterSpacing: 1,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Table(
                border: TableBorder.all(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(8),
                ),
                children: [
                  // Header row
                  TableRow(
                    decoration: BoxDecoration(color: Colors.grey.shade100),
                    children: const [
                      _TableCell(text: '', isHeader: true),
                      _TableCell(text: 'Predicted\nAccepted', isHeader: true),
                      _TableCell(text: 'Predicted\nRejected', isHeader: true),
                    ],
                  ),
                  TableRow(
                    children: [
                      const _TableCell(text: 'Registered', isHeader: true),
                      _TableCell(
                        text: 'TP\n$tp',
                        color: Colors.green.shade50,
                        valueColor: Colors.green,
                      ),
                      _TableCell(
                        text: 'FN\n$fn',
                        color: Colors.orange.shade50,
                        valueColor: Colors.orange,
                      ),
                    ],
                  ),
                  TableRow(
                    children: [
                      const _TableCell(text: 'Impostor', isHeader: true),
                      _TableCell(
                        text: 'FP\n$fp',
                        color: Colors.red.shade50,
                        valueColor: Colors.red,
                      ),
                      _TableCell(
                        text: 'TN\n$tn',
                        color: Colors.blue.shade50,
                        valueColor: Colors.blue,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Metrics
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'METRICS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey,
                    letterSpacing: 1,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _buildMetricRow(
                'Accuracy',
                '${accuracy.toStringAsFixed(2)}%',
                Colors.green,
              ),
              _buildMetricRow(
                'Precision',
                '${precision.toStringAsFixed(2)}%',
                Colors.blue,
              ),
              _buildMetricRow(
                'Recall (TPR)',
                '${recall.toStringAsFixed(2)}%',
                Colors.purple,
              ),
              _buildMetricRow(
                'FAR (FPR)',
                '${far.toStringAsFixed(2)}%',
                Colors.red,
              ),
              _buildMetricRow(
                'FRR',
                '${frr.toStringAsFixed(2)}%',
                Colors.orange,
              ),
              const SizedBox(height: 24),

              // Individual results
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'ATTEMPT LOG',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey,
                    letterSpacing: 1,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade200),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: _testResults.asMap().entries.map((entry) {
                    final r = entry.value;
                    final cl = r['classification'] as String;
                    final color = cl == 'TP'
                        ? Colors.green
                        : cl == 'TN'
                        ? Colors.blue
                        : cl == 'FP'
                        ? Colors.red
                        : Colors.orange;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        border: entry.key < _testResults.length - 1
                            ? Border(
                                bottom: BorderSide(color: Colors.grey.shade100),
                              )
                            : null,
                      ),
                      child: Row(
                        children: [
                          Text(
                            '#${r['attempt_no']}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            r['user_type'] == 'registered'
                                ? Icons.person
                                : Icons.person_off,
                            size: 14,
                            color: Colors.grey,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              r['user_type'],
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ),
                          Text(
                            '${r['similarity']}%',
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              cl,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: color,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFA72608),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(
                      fontSize: 16,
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

  Widget _buildMetricRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ── DEV ONLY: force re-enrollment for old accounts ─────────────────────────
  // Remove this before production release
  void _showDevReenrollPrompt() {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.developer_mode, size: 40, color: Colors.orange),
              const SizedBox(height: 12),
              const Text(
                '[DEV] Re-enroll Face',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'This account has an old-format embedding. '
                'Re-enroll to upgrade to multi-embedding storage '
                'and fix match failures.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop(); // close dialog
                    Navigator.of(context).pop(); // close verification screen
                    // Push registration screen — import it at top of file
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => FaceRegistrationScreenAdvanced(
                          userId: widget.userId,
                        ),
                      ),
                    );
                  },
                  child: const Text(
                    'Re-enroll Now',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Dispose ────────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _cameraController?.dispose();
    _faceDetector.close();
    _animationController.dispose();
    _faceRecognition.dispose();
    _faceMeshService.dispose();
    super.dispose();
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return const Scaffold(
        backgroundColor: Color(0xFFDDE2C6),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFA72608)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Color(0xFF090C02)),
          onPressed: () async {
            await _cameraController?.stopImageStream();
            await _cameraController?.dispose();
            if (mounted) Navigator.pop(context);
          },
        ),
        title: const Text(
          'Face Verification',
          style: TextStyle(
            color: Color(0xFF090C02),
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 20),
            _buildInstructionCard(),
            const SizedBox(height: 20),
            Expanded(child: _buildCameraBox()),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  // ── Widgets ────────────────────────────────────────────────────────────────

  Widget _buildInstructionCard() {
    if (_testMode) {
      return Column(
        children: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.blue.shade700,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.science, color: Colors.white, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      'TEST MODE — Attempt $_attemptNo/$_totalAttempts',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: _currentUserType == 'registered'
                        ? Colors.green
                        : Colors.red.shade400,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _currentUserType.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _buildInstructionCardInner(),
        ],
      );
    }
    return _buildInstructionCardInner();
  }

  Widget _buildInstructionCardInner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      margin: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _faceInFrame ? Colors.green : const Color(0xFFBBC5AA),
          width: 3,
        ),
        boxShadow: [
          BoxShadow(
            color: (_faceInFrame ? Colors.green : const Color(0xFFBBC5AA))
                .withOpacity(0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          AnimatedBuilder(
            animation: _animationController,
            builder: (context, child) {
              // ── Compute directional offset for movement animation ───────────
              final t = _animationController.value; // 0.0 → 1.0 → 0.0 (reverse)
              final bounce = (t - 0.5) * 2; // -1.0 → 0.0 → 1.0

              // Only the challenge phase gets movement — others just pulse color
              final isHorizontalChallenge =
                  !_smilePassed == false &&
                  !_secondChallengePassed &&
                  _secondChallenge == PromptType.headShakeHorizontal;
              final isVerticalChallenge =
                  !_smilePassed == false &&
                  !_secondChallengePassed &&
                  _secondChallenge == PromptType.headShakeVertical;
              final isBlinkChallenge =
                  !_smilePassed == false &&
                  !_secondChallengePassed &&
                  _secondChallenge == PromptType.blink;

              final dx = isHorizontalChallenge ? bounce * 10.0 : 0.0;
              final dy = isVerticalChallenge ? bounce * 10.0 : 0.0;
              final scale = isBlinkChallenge
                  ? (1.0 - (t * 0.4)) // shrink to simulate eye closing
                  : 1.0;

              IconData icon;
              if (!_blinkPassed) {
                icon = Icons.remove_red_eye;
              } else if (!_smilePassed) {
                icon = Icons.sentiment_satisfied;
              } else if (!_secondChallengePassed) {
                if (_secondChallenge == PromptType.headShakeHorizontal) {
                  icon = Icons.swap_horiz;
                } else if (_secondChallenge == PromptType.headShakeVertical) {
                  icon = Icons.swap_vert;
                } else {
                  icon = Icons.remove_red_eye;
                }
              } else {
                icon = Icons.face_retouching_natural;
              }

              return Transform.translate(
                offset: Offset(dx, dy),
                child: Transform.scale(
                  scale: scale,
                  child: Icon(
                    icon,
                    color: const Color(
                      0xFFA72608,
                    ).withOpacity(0.5 + 0.5 * _animationController.value),
                    size: 40,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Text(
            !_faceInFrame
                ? 'Position Your Face'
                : !_smilePassed
                ? 'Please Smile'
                : !_secondChallengePassed
                ? _getSecondChallengeText()
                : 'Hold Steady...',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Color(0xFF090C02),
            ),
          ),
          // Step indicator
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildStepDot(completed: _smilePassed, active: !_smilePassed),
              const SizedBox(width: 8),
              _buildStepDot(
                completed: _secondChallengePassed,
                active: _smilePassed && !_secondChallengePassed,
              ),
              const SizedBox(width: 8),
              _buildStepDot(
                completed: _steadyPassed,
                active: _secondChallengePassed && !_steadyPassed,
              ),
            ],
          ),
          // Steady countdown progress — only visible during phase 3
          if (_steadyPhase && !_steadyPassed) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: LinearProgressIndicator(
                value: _steadyFrameCount / _steadyFramesRequired,
                backgroundColor: const Color(0xFFBBC5AA),
                color: const Color(0xFFA72608),
                borderRadius: BorderRadius.circular(4),
                minHeight: 6,
              ),
            ),
          ],
          if (_retryCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${maxRetries - _retryCount} attempt'
                '${maxRetries - _retryCount == 1 ? '' : 's'} remaining',
                style: const TextStyle(fontSize: 12, color: Color(0xFFA72608)),
              ),
            ),
          // ── DEV ONLY: remove before production ───────────────────────────
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton.icon(
                onPressed: _showDevReenrollPrompt,
                icon: const Icon(
                  Icons.developer_mode,
                  size: 16,
                  color: Colors.orange,
                ),
                label: const Text(
                  '[DEV] Re-enroll',
                  style: TextStyle(fontSize: 12, color: Colors.orange),
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () {
                  setState(() => _testMode = !_testMode);
                  if (_testMode) {
                    // Reset test state when enabling
                    _attemptNo = 0;
                    _testResults.clear();
                    _currentUserType = 'registered';
                    _showUserTypeDialog();
                  }
                },
                icon: Icon(
                  _testMode ? Icons.science : Icons.science_outlined,
                  size: 16,
                  color: _testMode ? Colors.blue : Colors.grey,
                ),
                label: Text(
                  _testMode ? '[DEV]Test' : '[DEV]Test',
                  style: TextStyle(
                    fontSize: 10,
                    color: _testMode ? Colors.blue : Colors.grey,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepDot({required bool completed, required bool active}) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: active ? 24 : 12,
      height: 12,
      decoration: BoxDecoration(
        color: completed
            ? Colors.green
            : active
            ? const Color(0xFFA72608)
            : const Color(0xFFBBC5AA),
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }

  Widget _buildCameraBox() {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: _faceInFrame ? Colors.green : const Color(0xFFBBC5AA),
            width: 4,
          ),
          boxShadow: [
            BoxShadow(
              color: (_faceInFrame ? Colors.green : const Color(0xFFBBC5AA))
                  .withOpacity(0.3),
              blurRadius: 20,
              offset: const Offset(0, 8),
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
                child: CustomPaint(
                  painter: _FaceOvalPainter(
                    faceDetected: _faceInFrame,
                    blinkPassed: _smilePassed,
                    secondChallengePassed: _secondChallengePassed,
                  ),
                ),
              ),
              if (_isVerifying)
                Positioned.fill(
                  child: Container(
                    color: Colors.black87,
                    child: const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            color: Color(0xFFA72608),
                            strokeWidth: 3,
                          ),
                          SizedBox(height: 24),
                          Text(
                            'Verifying your identity...',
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
}

// ── Face oval painter ──────────────────────────────────────────────────────────

class _FaceOvalPainter extends CustomPainter {
  final bool faceDetected;
  final bool blinkPassed;
  final bool secondChallengePassed;

  _FaceOvalPainter({
    required this.faceDetected,
    required this.blinkPassed,
    required this.secondChallengePassed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ovalWidth = size.width * 0.75;
    final ovalHeight = size.height * 0.6;

    final ovalRect = Rect.fromCenter(
      center: center,
      width: ovalWidth,
      height: ovalHeight,
    );

    final rrect = RRect.fromRectAndRadius(
      ovalRect,
      Radius.circular(ovalHeight / 2),
    );

    // Oval color: green when face detected, white outline otherwise
    Color ovalColor = Colors.white.withOpacity(0.3);
    if (secondChallengePassed)
      ovalColor = Colors.green;
    else if (blinkPassed)
      ovalColor = Colors.orange;
    else if (faceDetected)
      ovalColor = Colors.green;

    canvas.drawRRect(
      rrect,
      Paint()
        ..color = ovalColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0,
    );

    // Draw checkmark when both challenges passed
    if (secondChallengePassed) {
      final checkPaint = Paint()
        ..color = Colors.green
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8.0
        ..strokeCap = StrokeCap.round;

      final s = 60.0;
      final path = Path()
        ..moveTo(center.dx - s / 2, center.dy)
        ..lineTo(center.dx - s / 6, center.dy + s / 3)
        ..lineTo(center.dx + s / 2, center.dy - s / 3);

      canvas.drawPath(path, checkPaint);
    }
  }

  @override
  bool shouldRepaint(_FaceOvalPainter old) =>
      old.faceDetected != faceDetected ||
      old.blinkPassed != blinkPassed ||
      old.secondChallengePassed != secondChallengePassed;
}

class _TableCell extends StatelessWidget {
  final String text;
  final bool isHeader;
  final Color? color;
  final Color? valueColor;

  const _TableCell({
    required this.text,
    this.isHeader = false,
    this.color,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final parts = text.split('\n');
    return TableCell(
      child: Container(
        color: color,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: parts.asMap().entries.map((e) {
            final isValue = e.key == 1 && valueColor != null;
            return Text(
              e.value,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: isValue ? 18 : 11,
                fontWeight: isValue ? FontWeight.bold : FontWeight.w600,
                color: isValue ? valueColor : Colors.grey.shade700,
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
