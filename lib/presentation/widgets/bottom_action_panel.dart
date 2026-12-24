import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Animated bottom panel embedded in the form screen (not a
/// [showModalBottomSheet]). Slides between closed and [maxHeight]:
///
/// - swapping [child] while open cross-fades the content in place, so chained
///   steps never close and reopen the panel;
/// - closing keeps the last content until the panel is gone;
/// - opening over the system keyboard starts at the keyboard's height and only
///   takes the space it has already freed, so the form above doesn't bounce.
class BottomActionPanel extends StatefulWidget {
  const BottomActionPanel({
    super.key,
    required this.isOpen,
    required this.child,
    this.maxHeight = 340,
    this.onOpened,
  });

  final bool isOpen;
  final Widget? child;
  final double maxHeight;

  /// Called when the panel has finished opening.
  final VoidCallback? onOpened;

  @override
  State<BottomActionPanel> createState() => _BottomActionPanelState();
}

class _BottomActionPanelState extends State<BottomActionPanel>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// Panel height in px, counting the part still covered by the keyboard.
  late final AnimationController _height =
      AnimationController.unbounded(vsync: this, value: widget.isOpen ? widget.maxHeight : 0);
  Widget? _content;
  late double _contentHeight = widget.maxHeight;
  double _keyboardHeight = 0;

  @override
  void initState() {
    super.initState();
    _content = widget.child;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keyboardHeight = _readKeyboardHeight();
  }

  @override
  void didUpdateWidget(BottomActionPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen) {
      _content = widget.child;
      _contentHeight = widget.maxHeight;
    }
    if (widget.isOpen != oldWidget.isOpen || (widget.isOpen && widget.maxHeight != oldWidget.maxHeight)) {
      _animate();
    }
  }

  Future<void> _animate() async {
    final opening = widget.isOpen;
    if (opening) {
      _height.value = math.min(widget.maxHeight, math.max(_height.value, _keyboardHeight));
    }
    try {
      await _height
          .animateTo(
            opening ? widget.maxHeight : 0,
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : AppDimens.animNormal,
            // Slow start on the way out: a keyboard replacing the panel has
            // time to come up behind it.
            curve: opening ? AppDimens.animCurve : Curves.easeInCubic,
          )
          .orCancel;
    } on TickerCanceled {
      return; // Superseded by a newer open/close.
    }
    if (!mounted) return;
    if (opening) {
      widget.onOpened?.call();
    } else {
      setState(() => _content = null);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _height.dispose();
    super.dispose();
  }

  /// Read from the view: the Scaffold strips the keyboard inset from the
  /// MediaQuery its body sees.
  double _readKeyboardHeight() {
    final view = View.of(context);
    return view.viewInsets.bottom / view.devicePixelRatio;
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final height = _readKeyboardHeight();
    if (height == _keyboardHeight) return;
    // Closed, it takes no space whatever the keyboard does: skip the rebuild.
    if (_content == null) {
      _keyboardHeight = height;
    } else {
      setState(() => _keyboardHeight = height);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AnimatedBuilder(
      animation: _height,
      builder: (context, content) {
        final height = math.max(0.0, _height.value - _keyboardHeight);
        if (height == 0) return const SizedBox(width: double.infinity);
        return Container(
          height: height,
          width: double.infinity,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(AppDimens.radiusSheet)),
            border: Border(top: BorderSide(color: colors.border, width: 1)),
            boxShadow: AppShadows.sheet(colors),
          ),
          clipBehavior: Clip.antiAlias,
          // Laid out at full height from the start: the panel uncovers its
          // content instead of squeezing it.
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: _contentHeight,
            maxHeight: _contentHeight,
            child: content,
          ),
        );
      },
      child: IgnorePointer(
        ignoring: !widget.isOpen,
        child: SafeArea(
          top: false,
          // Rows need a Material above the panel's own background.
          child: Material(
            type: MaterialType.transparency,
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : AppDimens.animFast,
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [
                  for (final child in previous) IgnorePointer(child: child),
                  ?current,
                ],
              ),
              child: _content,
            ),
          ),
        ),
      ),
    );
  }
}
