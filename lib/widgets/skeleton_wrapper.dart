import 'package:flutter/material.dart';

class SkeletonWrapper extends StatefulWidget {
  final bool loading;
  final Widget skeleton;
  final Widget child;

  const SkeletonWrapper({
    super.key,
    required this.loading,
    required this.skeleton,
    required this.child,
  });

  @override
  State<SkeletonWrapper> createState() => _SkeletonWrapperState();
}

class _SkeletonWrapperState extends State<SkeletonWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _opacity = Tween(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    if (widget.loading) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant SkeletonWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loading && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.loading && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.loading) return widget.child;
    return FadeTransition(
      opacity: _opacity,
      child: widget.skeleton,
    );
  }
}
