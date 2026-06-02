import 'package:flutter/material.dart';
import '../models/face_prompt.dart';
import 'dart:math' as math;

class FaceOverlayPainter extends CustomPainter {
  final PromptState state;
  final PromptType? currentPrompt;
  final double progress;
  final double animationValue;
  final bool faceInBounds;

  FaceOverlayPainter({
    required this.state,
    this.currentPrompt,
    required this.progress,
    required this.animationValue,
    required this.faceInBounds,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    final oblongWidth = size.width * 0.75;
    final oblongHeight = size.height * 0.6;

    final oblongRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: oblongWidth, height: oblongHeight),
      Radius.circular(oblongHeight / 2),
    );

    _drawOblong(canvas, oblongRect);

    if (state == PromptState.waiting || state == PromptState.inProgress) {
      if (faceInBounds) {
        _drawGreenTrace(canvas, oblongRect);
      }

      if (currentPrompt != null) {
        _drawPromptAnimation(canvas, center, oblongRect, currentPrompt!);
      }
    } else if (state == PromptState.success) {
      _drawGreenTrace(canvas, oblongRect);
      _drawCheckMark(canvas, center);
    }
  }

  void _drawOblong(Canvas canvas, RRect rect) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;

    canvas.drawRRect(rect, paint);
  }

  void _drawGreenTrace(Canvas canvas, RRect rect) {
    final paint = Paint()
      ..color = Colors.green
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0;

    canvas.drawRRect(rect, paint);
  }

  void _drawCheckMark(Canvas canvas, Offset center) {
    final paint = Paint()
      ..color = Colors.green
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.0
      ..strokeCap = StrokeCap.round;

    final size = 60.0;
    final path = Path()
      ..moveTo(center.dx - size / 2, center.dy)
      ..lineTo(center.dx - size / 6, center.dy + size / 3)
      ..lineTo(center.dx + size / 2, center.dy - size / 3);

    canvas.drawPath(path, paint);
  }

  void _drawPromptAnimation(
    Canvas canvas,
    Offset center,
    RRect oblongRect,
    PromptType prompt,
  ) {
    switch (prompt) {
      case PromptType.blink:
        _drawBlinkAnimation(canvas, center);
        break;
      case PromptType.smile:
        _drawSmileAnimation(canvas, center);
        break;
      case PromptType.headShakeVertical:
        _drawVerticalShakeAnimation(canvas, center);
        break;
      case PromptType.headShakeHorizontal:
        _drawHorizontalShakeAnimation(canvas, center);
        break;
      case PromptType.moveFarther:
        _drawExpandAnimation(canvas, oblongRect);
        break;
      case PromptType.moveCloser:
        _drawContractAnimation(canvas, oblongRect);
        break;
    }
  }

  void _drawBlinkAnimation(Canvas canvas, Offset center) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;

    final eyeSize = 40.0 * (0.7 + 0.3 * math.sin(animationValue * 2 * math.pi));

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx - 50, center.dy - 20),
        width: eyeSize,
        height: eyeSize / 2,
      ),
      paint,
    );

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx + 50, center.dy - 20),
        width: eyeSize,
        height: eyeSize / 2,
      ),
      paint,
    );
  }

  void _drawSmileAnimation(Canvas canvas, Offset center) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: 'SMILE',
        style: TextStyle(
          color: Colors.white,
          fontSize: 40 + 10 * math.sin(animationValue * 2 * math.pi),
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    );

    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(
        center.dx - textPainter.width / 2,
        center.dy - textPainter.height / 2,
      ),
    );
  }

  void _drawVerticalShakeAnimation(Canvas canvas, Offset center) {
    final arrowPaint = Paint()
      ..color = Colors.yellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    // Animate up and down
    final offset = 40 * math.sin(animationValue * 2 * math.pi);
    final arrowY = center.dy + offset;

    // Draw arrow pointing up
    final upArrowPath = Path()
      ..moveTo(center.dx, arrowY - 30)
      ..lineTo(center.dx - 15, arrowY - 15)
      ..moveTo(center.dx, arrowY - 30)
      ..lineTo(center.dx + 15, arrowY - 15)
      ..moveTo(center.dx, arrowY - 30)
      ..lineTo(center.dx, arrowY);

    // Draw arrow pointing down
    final downArrowPath = Path()
      ..moveTo(center.dx, arrowY + 30)
      ..lineTo(center.dx - 15, arrowY + 15)
      ..moveTo(center.dx, arrowY + 30)
      ..lineTo(center.dx + 15, arrowY + 15)
      ..moveTo(center.dx, arrowY + 30)
      ..lineTo(center.dx, arrowY);

    canvas.drawPath(upArrowPath, arrowPaint);
    canvas.drawPath(downArrowPath, arrowPaint);
  }

  void _drawHorizontalShakeAnimation(Canvas canvas, Offset center) {
    final arrowPaint = Paint()
      ..color = Colors.yellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    // Animate left and right
    final offset = 40 * math.sin(animationValue * 2 * math.pi);
    final arrowX = center.dx + offset;

    // Draw arrow pointing left
    final leftArrowPath = Path()
      ..moveTo(arrowX - 30, center.dy)
      ..lineTo(arrowX - 15, center.dy - 15)
      ..moveTo(arrowX - 30, center.dy)
      ..lineTo(arrowX - 15, center.dy + 15)
      ..moveTo(arrowX - 30, center.dy)
      ..lineTo(arrowX, center.dy);

    // Draw arrow pointing right
    final rightArrowPath = Path()
      ..moveTo(arrowX + 30, center.dy)
      ..lineTo(arrowX + 15, center.dy - 15)
      ..moveTo(arrowX + 30, center.dy)
      ..lineTo(arrowX + 15, center.dy + 15)
      ..moveTo(arrowX + 30, center.dy)
      ..lineTo(arrowX, center.dy);

    canvas.drawPath(leftArrowPath, arrowPaint);
    canvas.drawPath(rightArrowPath, arrowPaint);
  }

  void _drawExpandAnimation(Canvas canvas, RRect oblongRect) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final scale = 1.0 + 0.2 * math.sin(animationValue * 2 * math.pi);
    final expandedRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: oblongRect.center,
        width: oblongRect.width * scale,
        height: oblongRect.height * scale,
      ),
      oblongRect.tlRadius * scale,
    );

    canvas.drawRRect(expandedRect, paint);
  }

  void _drawContractAnimation(Canvas canvas, RRect oblongRect) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final scale = 1.0 - 0.2 * math.sin(animationValue * 2 * math.pi);
    final contractedRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: oblongRect.center,
        width: oblongRect.width * scale,
        height: oblongRect.height * scale,
      ),
      oblongRect.tlRadius * scale,
    );

    canvas.drawRRect(contractedRect, paint);
  }

  @override
  bool shouldRepaint(FaceOverlayPainter oldDelegate) => true;
}
