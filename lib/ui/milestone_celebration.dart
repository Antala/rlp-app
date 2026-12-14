import 'dart:math';

import 'package:flutter/material.dart';

import 'common.dart';

/// Thanks a speaker for reaching [count] items, with a silent burst of
/// confetti unless the phone asks for less motion. Completes when dismissed.
Future<void> celebrateMilestone(BuildContext context, int count) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: context.strings.keepGoing,
  barrierColor: Colors.black54,
  pageBuilder: (_, _, _) => _Celebration(count: count),
);

class _Celebration extends StatefulWidget {
  const _Celebration({required this.count});

  final int count;

  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..forward();
  late final _grow = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.4, curve: Curves.elasticOut),
  );
  late final _pieces = _Piece.burst(Random(widget.count), widget.count >= 100 ? 140 : 70);

  @override
  void dispose() {
    _grow.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final theme = Theme.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        if (!still)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(key: const ValueKey('confetti'), painter: _ConfettiPainter(_pieces, _controller)),
              ),
            ),
          ),
        Center(
          child: Semantics(
            namesRoute: true,
            scopesRoute: true,
            explicitChildNodes: true,
            label: strings.milestoneThanks(widget.count),
            child: Card(
              margin: const EdgeInsets.all(32),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 16,
                  children: [
                    ScaleTransition(
                      scale: still ? const AlwaysStoppedAnimation(1) : _grow,
                      child: const CircleAvatar(
                        radius: 40,
                        backgroundColor: Colors.amber,
                        child: Icon(Icons.star, size: 48, color: Colors.black87),
                      ),
                    ),
                    Text(
                      strings.milestoneThanks(widget.count),
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(strings.keepGoing)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One piece of confetti, thrown from the middle of the screen.
class _Piece {
  _Piece(Random random)
    : angle = random.nextDouble() * 2 * pi,
      speed = 0.3 + random.nextDouble() * 0.5,
      spin = (random.nextDouble() - 0.5) * 12,
      size = 6 + random.nextDouble() * 6,
      colour = _colours[random.nextInt(_colours.length)];

  static List<_Piece> burst(Random random, int count) => [for (var i = 0; i < count; i++) _Piece(random)];

  static const _colours = [Colors.amber, Colors.teal, Colors.redAccent, Colors.lightGreen, Colors.white];

  final double angle;
  final double speed;
  final double spin;
  final double size;
  final Color colour;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.progress) : super(repaint: progress);

  final List<_Piece> pieces;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final fade = t < 0.7 ? 1.0 : (1 - t) / 0.3;
    final paint = Paint();
    for (final piece in pieces) {
      // Fly outwards, then fall as if under gravity.
      final x = size.width / 2 + cos(piece.angle) * piece.speed * t * size.width;
      final y = size.height * 0.4 + sin(piece.angle) * piece.speed * t * size.height * 0.6 + t * t * size.height * 0.5;
      paint.color = piece.colour.withValues(alpha: fade);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(piece.spin * t)
        ..drawRect(Rect.fromCenter(center: Offset.zero, width: piece.size, height: piece.size * 0.6), paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) => oldDelegate.pieces != pieces;
}
