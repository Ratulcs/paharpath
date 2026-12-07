import 'package:flutter/material.dart';

class AnimatedLikeButton extends StatefulWidget {
  const AnimatedLikeButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onPressed,
    this.selectedColor,
  });

  final String tooltip;
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback onPressed;
  final Color? selectedColor;

  @override
  State<AnimatedLikeButton> createState() => _AnimatedLikeButtonState();
}

class _AnimatedLikeButtonState extends State<AnimatedLikeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1, end: 1.28), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.28, end: 1), weight: 60),
    ]).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  void _handlePressed() {
    if (!MediaQuery.of(context).disableAnimations) {
      _controller.forward(from: 0);
    }
    widget.onPressed();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 240);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTransition(
          scale: _scale,
          child: IconButton(
            tooltip: widget.tooltip,
            onPressed: _handlePressed,
            icon: Icon(
              widget.icon,
              color: widget.selected ? widget.selectedColor : null,
            ),
          ),
        ),
        SizedBox(
          width: 28,
          child: AnimatedSwitcher(
            duration: duration,
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.25),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: Text(
              '${widget.count}',
              key: ValueKey(widget.count),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }
}
