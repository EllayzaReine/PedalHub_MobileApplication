enum PromptType {
  blink,
  smile,
  headShakeVertical,
  headShakeHorizontal,
  moveFarther,
  moveCloser,
}

enum PromptState { waiting, inProgress, success, failed }

class FacePrompt {
  final PromptType type;
  final String instruction;
  PromptState state;

  FacePrompt({
    required this.type,
    required this.instruction,
    this.state = PromptState.waiting,
  });

  String get displayText {
    switch (type) {
      case PromptType.blink:
        return 'Blink Your Eyes';
      case PromptType.smile:
        return 'Smile!';
      case PromptType.headShakeVertical:
        return 'Nod Your Head (Up & Down)';
      case PromptType.headShakeHorizontal:
        return 'Shake Your Head (Left & Right)';
      case PromptType.moveFarther:
        return 'Move Camera Farther';
      case PromptType.moveCloser:
        return 'Move Camera Closer';
    }
  }
}
