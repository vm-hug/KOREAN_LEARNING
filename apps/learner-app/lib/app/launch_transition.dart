import 'package:flutter/material.dart';
import 'package:platform_client/platform_client.dart';

class LaunchTransition extends StatefulWidget {
  const LaunchTransition({required this.child, super.key});

  final Widget child;

  @override
  State<LaunchTransition> createState() => _LaunchTransitionState();
}

class _LaunchTransitionState extends State<LaunchTransition>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 740),
  )..addStatusListener(_finish);
  late final _scale = _animation.drive(
    Tween(begin: 1.0, end: 1.10).chain(CurveTween(curve: Curves.easeOutCubic)),
  );
  late final _opacity = _animation.drive(
    Tween(begin: 1.0, end: 0.0).chain(
      CurveTween(curve: const Interval(0.45, 1.0, curve: Curves.easeInOut)),
    ),
  );

  bool _visible = true;

  void _finish(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      setState(() => _visible = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_visible) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.stop();
      _visible = false;
    } else if (!_animation.isAnimating) {
      _animation.forward();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeFocus(
        excluding: _visible,
        child: ExcludeSemantics(excluding: _visible, child: widget.child),
      ),
      if (_visible)
        Positioned.fill(
          child: AbsorbPointer(
            child: FadeTransition(
              opacity: _opacity,
              child: ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: Center(
                  child: ScaleTransition(
                    scale: _scale,
                    child: const BrandLogo(size: 132),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
