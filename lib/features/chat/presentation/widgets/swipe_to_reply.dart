import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Pulls a row to the right until a reply arrow is armed.
///
/// Shared between group chat and direct messages for consistent Telegram-style
/// swipe-to-reply interaction.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({super.key, required this.onReply, required this.child});

  final VoidCallback onReply;
  final Widget child;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply>
    with SingleTickerProviderStateMixin {
  static const _maxDrag = 64.0;
  static const _trigger = 0.55;

  late final AnimationController _pull = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  bool _hapticSent = false;

  @override
  void dispose() {
    _pull.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails details) => _hapticSent = false;

  void _onDragUpdate(DragUpdateDetails details) {
    final next = (_pull.value + (details.primaryDelta ?? 0) / _maxDrag).clamp(
      0.0,
      1.0,
    );
    if (next == _pull.value) return;
    _pull.value = next;
    if (!_hapticSent && next >= _trigger) {
      _hapticSent = true;
      HapticFeedback.lightImpact();
    }
  }

  void _settle() {
    _hapticSent = false;
    _pull.animateTo(0, curve: Curves.easeOutCubic);
  }

  void _onDragEnd(DragEndDetails details) {
    final armed = _pull.value >= _trigger;
    _settle();
    if (armed) widget.onReply();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      onHorizontalDragCancel: _settle,
      child: AnimatedBuilder(
        animation: _pull,
        builder: (context, child) {
          final eased = Curves.easeOut.transform(_pull.value);
          return Stack(
            children: [
              Positioned(
                left: 10,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Opacity(
                    opacity: eased,
                    child: Transform.scale(
                      scale: 0.72 + eased * 0.28,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: scheme.primary.withValues(alpha: 0.14),
                        ),
                        child: Icon(
                          Icons.reply_rounded,
                          size: 17,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(eased * _maxDrag, 0),
                child: child,
              ),
            ],
          );
        },
        child: widget.child,
      ),
    );
  }
}
