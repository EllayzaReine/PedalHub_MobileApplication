import 'package:flutter/foundation.dart';
import '../models/face_prompt.dart';
import 'face_mesh_service.dart';
import '../services/liveness_validator.dart' show ValidationResult;

class MeshLivenessValidator {
  final FaceMeshService _service = FaceMeshService();

  // ── Blink thresholds ───────────────────────────────────────────────────────
  static const double earClosedThreshold = 0.18; // easier to trigger close
  static const double earOpenThreshold = 0.20; // faster to confirm reopen

  // ── Smile threshold ────────────────────────────────────────────────────────
  static const double smileThreshold =
      0.38; // lowered from 0.42 — more forgiving

  // ── Head movement thresholds ───────────────────────────────────────────────
  static const double pitchRangeThreshold =
      16.0; // lowered from 24 — easier nod
  static const double yawRangeThreshold =
      20.0; // lowered from 30 — easier shake

  // ── Distance ───────────────────────────────────────────────────────────────
  static const double distanceChangeThresh = 0.18; // slightly more forgiving

  // ── Timeout ────────────────────────────────────────────────────────────────
  static const int promptTimeoutSeconds = 30; // raised from 20

  // ── State ──────────────────────────────────────────────────────────────────
  bool _eyesWereOpen = false;
  bool _blinkDetected = false;
  int _blinkConfirmFrames = 0;
  int _smileFrames = 0;
  List<double> _pitchHistory = [];
  List<double> _yawHistory = [];
  double? _initialFaceArea;
  DateTime? _startTime;

  // ── Main entry ─────────────────────────────────────────────────────────────

  ValidationResult validatePrompt(FaceMeshResult mesh, PromptType promptType) {
    _startTime ??= DateTime.now();

    final elapsed = DateTime.now().difference(_startTime!).inSeconds;
    if (elapsed >= promptTimeoutSeconds) {
      return ValidationResult(isValid: false, progress: 0.0, timedOut: true);
    }

    switch (promptType) {
      case PromptType.blink:
        return _validateBlink(mesh);
      case PromptType.smile:
        return _validateSmile(mesh);
      case PromptType.headShakeVertical:
        return _validatePitch(mesh);
      case PromptType.headShakeHorizontal:
        return _validateYaw(mesh);
      case PromptType.moveCloser:
        return _validateDistance(mesh, shouldMoveCloser: true);
      case PromptType.moveFarther:
        return _validateDistance(mesh, shouldMoveCloser: false);
    }
  }

  // ── Blink ──────────────────────────────────────────────────────────────────

  ValidationResult _validateBlink(FaceMeshResult mesh) {
    final leftEAR = _service.computeEAR(mesh.points, leftEye: true);
    final rightEAR = _service.computeEAR(mesh.points, leftEye: false);
    final avgEAR = (leftEAR + rightEAR) / 2;

    final eyesOpen = avgEAR > earOpenThreshold;
    final eyesClosed = avgEAR < earClosedThreshold;

    debugPrint(
      '👁 EAR avg=${avgEAR.toStringAsFixed(3)} '
      'open=$eyesOpen closed=$eyesClosed '
      'wereOpen=$_eyesWereOpen blinkDetected=$_blinkDetected',
    );

    if (eyesOpen && !_eyesWereOpen) _eyesWereOpen = true;

    if (eyesClosed && _eyesWereOpen && !_blinkDetected) {
      _blinkDetected = true;
      _blinkConfirmFrames = 0;
      debugPrint('👁 BLINK DETECTED — eyes closed');
    }

    // Use else-if so close and reopen can't both fire on the same frame
    if (_blinkDetected && !eyesClosed && avgEAR > earOpenThreshold) {
      _blinkConfirmFrames++;
      // Match MLKit fallback — 1 re-open frame is enough.
      // Fast natural blinks (~150ms) often only produce 1 frame at stream rate.
      if (_blinkConfirmFrames >= 1) {
        return ValidationResult(isValid: true, progress: 1.0);
      }
    }

    double progress = 0.0;
    if (_eyesWereOpen && !_blinkDetected)
      progress = 0.3;
    else if (_blinkDetected && !eyesOpen)
      progress = 0.6;
    else if (_blinkDetected && eyesOpen)
      progress = 0.9;

    return ValidationResult(isValid: false, progress: progress);
  }

  // ── Smile ──────────────────────────────────────────────────────────────────

  ValidationResult _validateSmile(FaceMeshResult mesh) {
    final ratio = _service.computeSmileRatio(mesh.points);

    if (ratio > smileThreshold) {
      _smileFrames++;
      // Reduced from 8 to 5 frames
      if (_smileFrames >= 5) {
        return ValidationResult(isValid: true, progress: 1.0);
      }
      return ValidationResult(
        isValid: false,
        progress: 0.4 + (_smileFrames / 12.0),
      );
    } else {
      // Gradual decay instead of hard reset — feels more natural
      if (_smileFrames > 0) _smileFrames--;
    }

    return ValidationResult(
      isValid: false,
      progress: (ratio / smileThreshold).clamp(0.0, 0.4),
    );
  }

  // ── Pitch (nod up/down) ────────────────────────────────────────────────────

  ValidationResult _validatePitch(FaceMeshResult mesh) {
    final pitch = _service.computePitch(mesh.points);
    _pitchHistory.add(pitch);
    if (_pitchHistory.length > 20) _pitchHistory.removeAt(0);

    if (_pitchHistory.length >= 10) {
      final maxP = _pitchHistory.reduce((a, b) => a > b ? a : b);
      final minP = _pitchHistory.reduce((a, b) => a < b ? a : b);
      final range = maxP - minP;

      // Removed direction changes requirement — range alone is sufficient
      // User just needs to move head enough in either direction
      if (range > pitchRangeThreshold) {
        return ValidationResult(isValid: true, progress: 1.0);
      }

      return ValidationResult(
        isValid: false,
        progress: (range / pitchRangeThreshold).clamp(0.0, 0.95),
      );
    }

    return ValidationResult(
      isValid: false,
      progress: (_pitchHistory.length / 10.0).clamp(0.0, 0.3),
    );
  }

  // ── Yaw (shake left/right) ─────────────────────────────────────────────────

  ValidationResult _validateYaw(FaceMeshResult mesh) {
    final yaw = _service.computeYaw(mesh.points);
    _yawHistory.add(yaw);
    if (_yawHistory.length > 20) _yawHistory.removeAt(0);

    if (_yawHistory.length >= 10) {
      final maxY = _yawHistory.reduce((a, b) => a > b ? a : b);
      final minY = _yawHistory.reduce((a, b) => a < b ? a : b);
      final range = maxY - minY;

      // Removed direction changes requirement — range alone is sufficient
      if (range > yawRangeThreshold) {
        return ValidationResult(isValid: true, progress: 1.0);
      }

      return ValidationResult(
        isValid: false,
        progress: (range / yawRangeThreshold).clamp(0.0, 0.95),
      );
    }

    return ValidationResult(
      isValid: false,
      progress: (_yawHistory.length / 10.0).clamp(0.0, 0.3),
    );
  }

  // ── Distance ───────────────────────────────────────────────────────────────

  ValidationResult _validateDistance(
    FaceMeshResult mesh, {
    required bool shouldMoveCloser,
  }) {
    final area = mesh.boundingBox.width * mesh.boundingBox.height;

    if (_initialFaceArea == null) {
      _initialFaceArea = area;
      return ValidationResult(isValid: false, progress: 0.0);
    }

    final ratio = area / _initialFaceArea!;
    if (ratio < 0.3 || ratio > 3.0) {
      _initialFaceArea = area;
      return ValidationResult(isValid: false, progress: 0.0);
    }

    final change = (area - _initialFaceArea!) / _initialFaceArea!;

    if (shouldMoveCloser) {
      if (change > distanceChangeThresh) {
        return ValidationResult(isValid: true, progress: 1.0);
      }
      return ValidationResult(
        isValid: false,
        progress: (change / distanceChangeThresh).clamp(0.0, 0.95),
      );
    } else {
      if (change < -distanceChangeThresh) {
        return ValidationResult(isValid: true, progress: 1.0);
      }
      return ValidationResult(
        isValid: false,
        progress: (-change / distanceChangeThresh).clamp(0.0, 0.95),
      );
    }
  }

  // ── Reset ──────────────────────────────────────────────────────────────────

  void reset() {
    _eyesWereOpen = false;
    _blinkDetected = false;
    _blinkConfirmFrames = 0;
    _smileFrames = 0;
    _pitchHistory.clear();
    _yawHistory.clear();
    _initialFaceArea = null;
    _startTime = null;
  }
}
