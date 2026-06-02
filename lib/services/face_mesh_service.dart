import 'dart:math' as math;
import 'dart:ui';
import 'package:google_mlkit_face_mesh_detection/google_mlkit_face_mesh_detection.dart';
import 'package:google_mlkit_commons/google_mlkit_commons.dart';

class FaceMeshService {
  FaceMeshDetector? _detector;
  bool _isInitialized = false;

  void initialize() {
    if (_isInitialized) return;
    _detector = FaceMeshDetector(option: FaceMeshDetectorOptions.faceMesh);
    _isInitialized = true;
  }

  Future<FaceMeshResult?> detectMesh(InputImage inputImage) async {
    if (!_isInitialized) initialize();
    try {
      final meshes = await _detector!.processImage(inputImage);
      if (meshes.isEmpty) return null;
      final mesh = meshes.first;
      return FaceMeshResult(points: mesh.points, boundingBox: mesh.boundingBox);
    } catch (e) {
      print('❌ FaceMesh detection error: $e');
      return null;
    }
  }

  // ── EAR (Eye Aspect Ratio) ────────────────────────────────────────────────
  // More accurate than MLKit probability — uses actual 3D geometry
  // Left eye indices:  362, 385, 387, 263, 373, 380
  // Right eye indices:  33, 160, 158, 133, 153, 144
  double computeEAR(List<FaceMeshPoint> points, {required bool leftEye}) {
    try {
      final idx = leftEye
          ? [362, 385, 387, 263, 373, 380]
          : [33, 160, 158, 133, 153, 144];

      final p = idx.map((i) => points[i]).toList();

      final v1 = _dist2D(p[1], p[5]);
      final v2 = _dist2D(p[2], p[4]);
      final h = _dist2D(p[0], p[3]);

      if (h == 0) return 1.0;
      return (v1 + v2) / (2.0 * h);
    } catch (e) {
      return 1.0;
    }
  }

  // ── Smile ratio ───────────────────────────────────────────────────────────
  // Lip corner distance normalized by face width
  // Lip corners: 61 (left), 291 (right)
  // Cheeks: 234 (left), 454 (right)
  double computeSmileRatio(List<FaceMeshPoint> points) {
    try {
      final leftLip = points[61];
      final rightLip = points[291];
      final leftCheek = points[234];
      final rightCheek = points[454];

      final lipWidth = _dist2D(leftLip, rightLip);
      final faceWidth = _dist2D(leftCheek, rightCheek);

      if (faceWidth == 0) return 0.0;
      return lipWidth / faceWidth;
    } catch (e) {
      return 0.0;
    }
  }

  // ── Head pitch (up/down nod) ──────────────────────────────────────────────
  // Nose tip: 1, Forehead: 10, Chin: 152
  double computePitch(List<FaceMeshPoint> points) {
    try {
      final nose = points[1];
      final forehead = points[10];
      final chin = points[152];

      final faceH = chin.y - forehead.y;
      if (faceH == 0) return 0.0;

      final normalized = (nose.y - forehead.y) / faceH;
      return (normalized - 0.5) * 90.0;
    } catch (e) {
      return 0.0;
    }
  }

  // ── Head yaw (left/right shake) ───────────────────────────────────────────
  // Nose tip: 1, Left cheek: 234, Right cheek: 454
  double computeYaw(List<FaceMeshPoint> points) {
    try {
      final nose = points[1];
      final leftEar = points[234];
      final rightEar = points[454];

      final faceW = _dist2D(leftEar, rightEar);
      if (faceW == 0) return 0.0;

      final midX = (leftEar.x + rightEar.x) / 2;
      final offset = nose.x - midX;
      return (offset / faceW) * 90.0;
    } catch (e) {
      return 0.0;
    }
  }

  double _dist2D(FaceMeshPoint a, FaceMeshPoint b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  void dispose() {
    _detector?.close();
    _isInitialized = false;
  }
}

class FaceMeshResult {
  final List<FaceMeshPoint> points;
  final Rect boundingBox;

  FaceMeshResult({required this.points, required this.boundingBox});
}
