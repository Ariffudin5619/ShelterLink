import 'package:flutter/material.dart';

/// Lightweight Skeletonizer + Bone primitives.
/// Usage: wrap main content with `Skeletonizer(enabled: isLoading, child: ...)`
class Skeletonizer extends StatefulWidget {
  final bool enabled;
  final Widget child;
  final Widget? skeleton;

  const Skeletonizer({super.key, required this.enabled, required this.child, this.skeleton});

  @override
  State<Skeletonizer> createState() => _SkeletonizerState();
}

class _SkeletonizerState extends State<Skeletonizer> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  }

  @override
  void didUpdateWidget(covariant Skeletonizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !_ctl.isAnimating) _ctl.repeat();
    if (!widget.enabled && _ctl.isAnimating) _ctl.stop();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return _Shimmer(controller: _ctl, child: widget.skeleton ?? _DefaultSkeleton());
  }
}

class _Shimmer extends AnimatedWidget {
  final Widget child;

  const _Shimmer({super.key, required Animation<double> controller, required this.child}) : super(listenable: controller);

  @override
  Widget build(BuildContext context) {
    final Animation<double> a = listenable as Animation<double>;
    return ShaderMask(
      shaderCallback: (rect) {
        final width = rect.width;
        final gradient = LinearGradient(
          begin: Alignment(-1 - 0.5 + a.value * 2, 0),
          end: Alignment(1 + 0.5 + a.value * 2, 0),
          colors: [
            Colors.grey.shade300,
            Colors.grey.shade200,
            Colors.grey.shade300,
          ],
          stops: const [0.0, 0.5, 1.0],
        );
        return gradient.createShader(Rect.fromLTWH(0, 0, width, rect.height));
      },
      blendMode: BlendMode.srcATop,
      child: child,
    );
  }
}

class Bone extends StatelessWidget {
  final double height;
  final double? width;
  final double radius;

  const Bone({super.key, this.height = 12, this.width, this.radius = 12});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width ?? double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class _DefaultSkeleton extends StatelessWidget {
  const _DefaultSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Bone(height: 18, width: 160, radius: 8),
          SizedBox(height: 12),
          Bone(height: 140, radius: 16),
          SizedBox(height: 12),
          Bone(height: 48, radius: 12),
        ],
      ),
    );
  }
}
