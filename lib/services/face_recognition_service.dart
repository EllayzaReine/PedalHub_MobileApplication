import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class FaceRecognitionService {
  Interpreter? _interpreter;
  bool _isInitialized = false;

  static const int inputSize = 160; // FaceNet expects 160×160
  static const int embeddingSize = 128; // FaceNet outputs 128-dim

  Future<void> initialize() async {
    if (_isInitialized) return;

    _interpreter = await Interpreter.fromAsset('assets/models/facenet.tflite');

    _isInitialized = true;
  }

  Future<List<double>> generateEmbedding(img.Image face) async {
    if (!_isInitialized) await initialize();

    // ── Pass 1: original ─────────────────────────────────────────────────────
    final output1 = List.filled(embeddingSize, 0.0).reshape([1, embeddingSize]);
    _interpreter!.run(_preprocessFace(face), output1);
    final emb1 = List<double>.from(output1[0] as List<double>);

    // ── Pass 2: horizontally flipped (test-time augmentation) ────────────────
    final flipped = img.flipHorizontal(face);
    final output2 = List.filled(embeddingSize, 0.0).reshape([1, embeddingSize]);
    _interpreter!.run(_preprocessFace(flipped), output2);
    final emb2 = List<double>.from(output2[0] as List<double>);

    // ── Average then L2-normalize ─────────────────────────────────────────────
    final averaged = List<double>.generate(
      embeddingSize,
      (i) => (emb1[i] + emb2[i]) / 2.0,
    );
    return _normalizeEmbedding(averaged);
  }

  List<List<List<List<double>>>> _preprocessFace(img.Image face) {
    final resized = img.copyResize(face, width: inputSize, height: inputSize);

    // ── Contrast stretch before standardization ───────────────────────────────
    // Boosts detail in dark/overexposed regions before FaceNet sees the image.
    // Helps with side-lit faces and low-light conditions.
    // contrast: 1.15 is mild — enough to help without distorting features.
    final enhanced = img.adjustColor(resized, contrast: 1.15);

    final rVals = <double>[], gVals = <double>[], bVals = <double>[];
    for (int y = 0; y < inputSize; y++) {
      for (int x = 0; x < inputSize; x++) {
        final p = enhanced.getPixel(x, y);
        rVals.add(p.r.toDouble());
        gVals.add(p.g.toDouble());
        bVals.add(p.b.toDouble());
      }
    }
    for (int y = 0; y < inputSize; y++) {
      for (int x = 0; x < inputSize; x++) {
        final p = resized.getPixel(x, y);
        rVals.add(p.r.toDouble());
        gVals.add(p.g.toDouble());
        bVals.add(p.b.toDouble());
      }
    }

    // Compute per-channel mean
    double mean(List<double> v) => v.fold(0.0, (a, b) => a + b) / v.length;

    // Compute per-channel std with minimum floor = 1/sqrt(N)
    // This matches facenet's prewhiten: std = max(std, 1/sqrt(pixel_count))
    double std(List<double> v, double m) {
      final n = v.length;
      final variance = v.fold(0.0, (a, b) => a + (b - m) * (b - m)) / n;
      final minStd = 1.0 / math.sqrt(n.toDouble());
      return math.max(math.sqrt(variance), minStd);
    }

    final rM = mean(rVals), gM = mean(gVals), bM = mean(bVals);
    final rS = std(rVals, rM), gS = std(gVals, gM), bS = std(bVals, bM);

    return [
      List.generate(inputSize, (y) {
        return List.generate(inputSize, (x) {
          final p = enhanced.getPixel(x, y);
          return [(p.r - rM) / rS, (p.g - gM) / gS, (p.b - bM) / bS];
        });
      }),
    ];
  }

  List<double> _normalizeEmbedding(List<double> embedding) {
    final norm = embedding.fold<double>(0.0, (s, v) => s + v * v);
    final magnitude = math.sqrt(norm);

    return embedding.map((v) => v / magnitude).toList();
  }

  img.Image cropFace(img.Image fullImage, ui.Rect faceRect) {
    const padding =
        0.4; // increased from 0.3 — preserves more context for tilted faces
    final expandedRect = _expandRect(faceRect, fullImage, padding);

    // MobileFaceNet was trained on 112×112 square inputs.
    // A non-square crop gets stretched by copyResize, distorting facial geometry
    // and degrading embedding quality — especially for non-frontal faces.
    // Force a square by taking the longer side and re-centering.
    final side = math.max(expandedRect.width, expandedRect.height);
    final cx = expandedRect.left + expandedRect.width / 2;
    final cy = expandedRect.top + expandedRect.height / 2;

    final left = (cx - side / 2).clamp(0.0, fullImage.width.toDouble());
    final top = (cy - side / 2).clamp(0.0, fullImage.height.toDouble());
    final clampedSide = math.min(
      side,
      math.min(
        fullImage.width.toDouble() - left,
        fullImage.height.toDouble() - top,
      ),
    );

    return img.copyCrop(
      fullImage,
      x: left.toInt(),
      y: top.toInt(),
      width: clampedSide.toInt(),
      height: clampedSide.toInt(),
    );
  }

  ui.Rect _expandRect(ui.Rect rect, img.Image image, double padding) {
    final expandX = rect.width * padding;
    final expandY = rect.height * padding;

    return ui.Rect.fromLTRB(
      (rect.left - expandX).clamp(0, image.width.toDouble()),
      (rect.top - expandY).clamp(0, image.height.toDouble()),
      (rect.right + expandX).clamp(0, image.width.toDouble()),
      (rect.bottom + expandY).clamp(0, image.height.toDouble()),
    );
  }

  void dispose() {
    _interpreter?.close();
    _isInitialized = false;
  }
}
