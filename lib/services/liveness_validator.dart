import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import '../models/face_prompt.dart';

class LivenessValidator {
  // Thresholds
  static const double blinkThreshold = 0.3;
  static const double smileThreshold = 0.5;
  static const double headShakeThreshold = 15.0; // degrees for shake detection
  static const double distanceChangeThreshold = 0.2;

  // State tracking
  double? _initialFaceSize;
  List<double> _verticalRotations = [];
  List<double> _horizontalRotations = [];
  bool _blinkDetected = false;
  bool _eyesWereOpen = false;
  int _blinkFrameCount = 0;
  int _smileFrameCount = 0;

  ValidationResult validatePrompt(Face face, PromptType promptType) {
    switch (promptType) {
      case PromptType.blink:
        return _validateBlink(face);
      case PromptType.smile:
        return _validateSmile(face);
      case PromptType.headShakeVertical:
        return _validateHeadShakeVertical(face);
      case PromptType.headShakeHorizontal:
        return _validateHeadShakeHorizontal(face);
      case PromptType.moveFarther:
        return _validateDistance(face, shouldMoveCloser: false);
      case PromptType.moveCloser:
        return _validateDistance(face, shouldMoveCloser: true);
    }
  }

  ValidationResult _validateBlink(Face face) {
    final leftEyeOpen = face.leftEyeOpenProbability ?? 1.0;
    final rightEyeOpen = face.rightEyeOpenProbability ?? 1.0;

    final eyesOpen = (leftEyeOpen + rightEyeOpen) / 2 > blinkThreshold;

    if (eyesOpen && !_eyesWereOpen) {
      _eyesWereOpen = true;
    }

    if (!eyesOpen && _eyesWereOpen && !_blinkDetected) {
      _blinkDetected = true;
      _blinkFrameCount = 0;
    }

    if (_blinkDetected && eyesOpen) {
      _blinkFrameCount++;
      if (_blinkFrameCount > 2) {
        return ValidationResult(isValid: true, progress: 1.0);
      }
    }

    double progress = 0.0;
    if (_eyesWereOpen && !_blinkDetected) {
      progress = 0.3;
    } else if (_blinkDetected && !eyesOpen) {
      progress = 0.6;
    } else if (_blinkDetected && eyesOpen) {
      progress = 0.9;
    }

    return ValidationResult(isValid: false, progress: progress);
  }

  ValidationResult _validateSmile(Face face) {
    final smileProbability = face.smilingProbability ?? 0.0;

    if (smileProbability > smileThreshold) {
      _smileFrameCount++;
      if (_smileFrameCount > 5) {
        return ValidationResult(isValid: true, progress: 1.0);
      }
      return ValidationResult(
        isValid: false,
        progress: 0.5 + (_smileFrameCount / 10),
      );
    } else {
      _smileFrameCount = 0;
    }

    return ValidationResult(
      isValid: false,
      progress: (smileProbability / smileThreshold).clamp(0.0, 0.5),
    );
  }

  ValidationResult _validateHeadShakeVertical(Face face) {
    final pitch = face.headEulerAngleX ?? 0.0; // Vertical rotation (nod)

    _verticalRotations.add(pitch);

    if (_verticalRotations.length > 30) {
      _verticalRotations.removeAt(0);
    }

    if (_verticalRotations.length >= 20) {
      final maxPitch = _verticalRotations.reduce((a, b) => a > b ? a : b);
      final minPitch = _verticalRotations.reduce((a, b) => a < b ? a : b);
      final range = maxPitch - minPitch;

      // Need at least 30 degrees range for nodding
      if (range > 30) {
        // Check if there were multiple direction changes (actual shake)
        int directionChanges = 0;
        for (int i = 1; i < _verticalRotations.length - 1; i++) {
          final prev = _verticalRotations[i - 1];
          final curr = _verticalRotations[i];
          final next = _verticalRotations[i + 1];

          // Peak detection
          if ((curr > prev && curr > next) || (curr < prev && curr < next)) {
            directionChanges++;
          }
        }

        if (directionChanges >= 2) {
          return ValidationResult(isValid: true, progress: 1.0);
        }
      }

      return ValidationResult(
        isValid: false,
        progress: (range / 30).clamp(0.0, 0.95),
      );
    }

    return ValidationResult(
      isValid: false,
      progress: (_verticalRotations.length / 20.0).clamp(0.0, 0.5),
    );
  }

  ValidationResult _validateHeadShakeHorizontal(Face face) {
    final yaw = face.headEulerAngleY ?? 0.0; // Horizontal rotation (shake)

    _horizontalRotations.add(yaw);

    if (_horizontalRotations.length > 30) {
      _horizontalRotations.removeAt(0);
    }

    if (_horizontalRotations.length >= 20) {
      final maxYaw = _horizontalRotations.reduce((a, b) => a > b ? a : b);
      final minYaw = _horizontalRotations.reduce((a, b) => a < b ? a : b);
      final range = maxYaw - minYaw;

      // Need at least 40 degrees range for shaking
      if (range > 40) {
        // Check if there were multiple direction changes
        int directionChanges = 0;
        for (int i = 1; i < _horizontalRotations.length - 1; i++) {
          final prev = _horizontalRotations[i - 1];
          final curr = _horizontalRotations[i];
          final next = _horizontalRotations[i + 1];

          if ((curr > prev && curr > next) || (curr < prev && curr < next)) {
            directionChanges++;
          }
        }

        if (directionChanges >= 2) {
          return ValidationResult(isValid: true, progress: 1.0);
        }
      }

      return ValidationResult(
        isValid: false,
        progress: (range / 40).clamp(0.0, 0.95),
      );
    }

    return ValidationResult(
      isValid: false,
      progress: (_horizontalRotations.length / 20.0).clamp(0.0, 0.5),
    );
  }

  ValidationResult _validateDistance(
    Face face, {
    required bool shouldMoveCloser,
  }) {
    final currentSize = face.boundingBox.width * face.boundingBox.height;

    if (_initialFaceSize == null) {
      _initialFaceSize = currentSize;
      return ValidationResult(isValid: false, progress: 0.0);
    }

    final sizeChange = (currentSize - _initialFaceSize!) / _initialFaceSize!;

    if (shouldMoveCloser) {
      if (sizeChange > distanceChangeThreshold) {
        return ValidationResult(isValid: true, progress: 1.0);
      }
      return ValidationResult(
        isValid: false,
        progress: (sizeChange / distanceChangeThreshold).clamp(0.0, 0.95),
      );
    } else {
      if (sizeChange < -distanceChangeThreshold) {
        return ValidationResult(isValid: true, progress: 1.0);
      }
      return ValidationResult(
        isValid: false,
        progress: (-sizeChange / distanceChangeThreshold).clamp(0.0, 0.95),
      );
    }
  }

  void reset() {
    _initialFaceSize = null;
    _verticalRotations.clear();
    _horizontalRotations.clear();
    _blinkDetected = false;
    _eyesWereOpen = false;
    _blinkFrameCount = 0;
    _smileFrameCount = 0;
  }
}

class ValidationResult {
  final bool isValid;
  final double progress;
  final bool timedOut;

  ValidationResult({
    required this.isValid,
    required this.progress,
    this.timedOut = false, // optional, defaults to false
  });
}
