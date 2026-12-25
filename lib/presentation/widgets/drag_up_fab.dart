import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/haptics/haptics.dart';
import '../../core/theme/app_theme.dart';
import 'pressable_scale.dart';

/// Builds the sheet page, given a [close] callback that dismisses it with a
/// result (mirrors `Navigator.pop`). Wire it into the entry screen's `onClose`.
typedef SheetPageBuilder = Widget Function(
    BuildContext context, void Function(Object? result) close);

/// Tells a page hosted by [DragUpAction] when its sheet has finished opening.
class SheetOpening extends InheritedWidget {
  const SheetOpening({super.key, required this.opened, required super.child});

  final ValueNotifier<bool> opened;

  /// Runs [action] once the page is in place: when the hosting sheet has
  /// settled open, or after the current frame for a page that isn't in one.
  ///
  /// Use it for whatever would fight the opening animation, above all focusing
  /// a field: the keyboard rising mid-drag re-lays out the page every frame.
  static void whenOpened(BuildContext context, VoidCallback action) {
    final opened = context.getInheritedWidgetOfExactType<SheetOpening>()?.opened;
    void run() => WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) action();
        });
    if (opened == null || opened.value) return run();
    void listener() {
      if (!opened.value) return;
      opened.removeListener(listener);
      run();
    }

    opened.addListener(listener);
  }

  @override
  bool updateShouldNotify(SheetOpening old) => opened != old.opened;
}

/// What the button does while the sheet moves.
enum _ButtonMode {
  /// At its place.
  home,

  /// Moves with the sheet, which itself moves with the finger or springs back.
  follow,

  /// Stays where it was let go; the opening sheet passes over it.
  held,
}

/// A floating "add" button that is the **motor** of the entry screen's opening
/// animation:
/// - **tap** — opens the sheet, and
/// - **drag up** — the button and the sheet follow the finger 1:1. Letting go
///   past a threshold, or flinging up, opens it; anything else sends both back.
///   Release continues at the finger's speed, on a spring, and touching the
///   button's place while they go back catches them again.
///
/// One value drives everything: [_sheet], the open fraction. The button's
/// offset derives from it, so the two can't drift apart, and a drag frame only
/// moves two already painted layers: nothing is rebuilt.
///
/// The page is built on touch down, below the screen, so its cost is paid
/// before the finger starts moving instead of in the first drag frame.
///
/// The sheet is shown in an [OverlayEntry] driven by a controller here — **not**
/// a pushed route. Pushing a route mid-drag cancels the active drag gesture
/// (the recognizer is torn down when the navigator restacks), which is why this
/// uses an overlay instead. The hosted page closes via the `close` callback
/// (wired to the entry screen's `onClose`), so it never needs `Navigator.pop`.
/// The page is hosted in a nested [Navigator] so its own dialogs show above it.
///
/// [onResult] receives the value the page closes with (e.g. `true` on save).
class DragUpAction extends ConsumerStatefulWidget {
  const DragUpAction({
    super.key,
    required this.pageBuilder,
    required this.builder,
    this.onResult,
  });

  final SheetPageBuilder pageBuilder;
  final Widget Function(BuildContext context, VoidCallback onTap) builder;
  final ValueChanged<Object?>? onResult;

  @override
  ConsumerState<DragUpAction> createState() => _DragUpActionState();
}

class _DragUpActionState extends ConsumerState<DragUpAction>
    with SingleTickerProviderStateMixin {
  /// Finger travel (px, upward) past which letting go opens the sheet.
  static const double _kThresholdPx = 72;

  /// Vertical fling velocity (px/s) that decides regardless of distance.
  static const double _kFlingVelocity = 700;

  /// Critically damped: quick, no overshoot (a sheet has nowhere to bounce).
  static final _spring = SpringDescription.withDampingRatio(mass: 1, stiffness: 420);

  // Created lazily on first sheet interaction (not in a field initializer or
  // build): its ticker's TickerMode ancestor lookup is only valid while mounted.
  // A `late final` here would let dispose() force its creation — which crashes
  // if the sheet was never opened. So it's nullable and disposed only if built.
  AnimationController? _sheetController;
  AnimationController get _sheet => _sheetController ??= AnimationController(vsync: this)
    ..addListener(_moveButton);
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 1),
    end: Offset.zero,
  ).animate(_sheet);

  OverlayEntry? _entry;
  ValueNotifier<bool>? _opened;

  /// The page asked to close; its result is reported once it is out of sight.
  bool _closed = false;
  Object? _result;

  bool _dragging = false;
  double _height = 0;

  _ButtonMode _buttonMode = _ButtonMode.home;
  final _buttonLift = ValueNotifier<double>(0);

  @override
  void dispose() {
    _entry?.remove();
    _entry?.dispose();
    _opened?.dispose();
    _sheetController?.dispose();
    _buttonLift.dispose();
    super.dispose();
  }

  void _moveButton() {
    switch (_buttonMode) {
      case _ButtonMode.home:
        _buttonLift.value = 0;
      case _ButtonMode.follow:
        _buttonLift.value = _sheet.value * _height;
      case _ButtonMode.held:
        break;
    }
  }

  // --- sheet lifecycle -------------------------------------------------------

  /// Puts the page in the tree, out of sight. A page that is there already is
  /// kept, unless it has closed: that one is finished off first.
  void _present() {
    if (_closed) _remove();
    if (_entry != null) return;
    _height = MediaQuery.sizeOf(context).height;
    _sheet.value = 0;
    final opened = _opened = ValueNotifier(false);
    final entry = OverlayEntry(
      builder: (context) {
        // The page gets its own Navigator: the entry sits above every root
        // route, so a dialog pushed on the root navigator (e.g. "Discard
        // changes?") would render hidden behind the sheet. Dialogs opened with
        // `useRootNavigator: false` land here, on top of the page.
        final sheet = SlideTransition(
          position: _slide,
          // Own layer: a frame of the slide moves it without repainting it.
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(boxShadow: AppShadows.sheet(context.appColors)),
              child: SheetOpening(
                opened: opened,
                child: Navigator(
                  onGenerateRoute: (settings) => PageRouteBuilder<void>(
                    settings: settings,
                    transitionDuration: Duration.zero,
                    reverseTransitionDuration: Duration.zero,
                    pageBuilder: (context, _, _) => widget.pageBuilder(context, _dismiss),
                  ),
                ),
              ),
            ),
          ),
        );
        // Intercept Android system back to close the sheet (not the tab below).
        // Requires a Router ancestor (go_router provides one); skip otherwise.
        if (Router.maybeOf(context) == null) return sheet;
        return BackButtonListener(
          onBackButtonPressed: () async {
            _dismiss(null);
            return true;
          },
          child: sheet,
        );
      },
    );
    _entry = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
  }

  /// Springs to [target] from wherever the sheet is, at [velocity] (fractions
  /// of the height per second). [then] is skipped if something interrupts it.
  void _springTo(double target, {double velocity = 0, required VoidCallback then}) {
    void arrive() {
      if (!mounted) return;
      _sheet.value = target;
      then();
    }

    if (MediaQuery.disableAnimationsOf(context)) return arrive();
    _sheet
        .animateWith(SpringSimulation(
          _spring,
          _sheet.value,
          target,
          velocity,
          // In fractions of the height: under half a pixel on any phone.
          tolerance: const Tolerance(distance: 1e-4, velocity: 1e-2),
        ))
        .whenComplete(arrive);
  }

  void _open({double velocity = 0}) {
    _springTo(1, velocity: velocity, then: () {
      _buttonMode = _ButtonMode.home;
      _buttonLift.value = 0;
      // Nothing behind is visible: stop laying it out and painting it, above
      // all while the keyboard comes up.
      _entry?.opaque = true;
      _opened?.value = true;
    });
  }

  /// The page asked to close (save, discard, back).
  void _dismiss(Object? result) {
    if (_closed || _entry == null) return;
    _closed = true;
    _result = result;
    _entry!.opaque = false;
    _springTo(0, then: _remove);
  }

  /// Takes the page out of the tree and, if it had closed, reports its result.
  void _remove() {
    final entry = _entry;
    if (entry == null) return;
    final report = _closed;
    final result = _result;
    final opened = _opened;
    _entry = null;
    _opened = null;
    _closed = false;
    _result = null;
    _buttonMode = _ButtonMode.home;
    _buttonLift.value = 0;
    entry.remove();
    // The page is still mounted until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      entry.dispose();
      opened?.dispose();
    });
    if (report) widget.onResult?.call(result);
  }

  // --- interactions ----------------------------------------------------------

  void _onPointerDown(PointerDownEvent event) {
    // Touching a sheet on its way back holds it there.
    if (_entry != null && !_closed && _buttonMode == _ButtonMode.follow) _sheet.stop();
    _present();
  }

  /// Drops the page built (or held) on touch down when neither a tap nor a drag
  /// followed.
  /// Runs after the gesture recognizers have had their say on this pointer.
  void _onPointerGone(PointerEvent event) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _entry == null || _dragging || _closed || _sheet.isAnimating) return;
      if (_sheet.value == 0) {
        _remove();
      } else if (_sheet.value < 1) {
        _springTo(0, then: _remove);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _onTap() {
    _present();
    _buttonMode = _ButtonMode.home;
    _open();
  }

  void _start() {
    _present();
    _sheet.stop();
    _dragging = true;
    _buttonMode = _ButtonMode.follow;
    // The button "unsticks".
    ref.read(hapticsProvider).medium();
  }

  void _update(double dy) {
    if (!_dragging || _height == 0) return;
    _sheet.value -= dy / _height;
  }

  void _end(double velocity) {
    if (!_dragging) return;
    _dragging = false;
    final flung = velocity.abs() >= _kFlingVelocity;
    final open = flung ? velocity < 0 : _sheet.value * _height >= _kThresholdPx;
    final sheetVelocity = _height == 0 ? 0.0 : -velocity / _height;
    if (open) {
      _buttonMode = _ButtonMode.held;
      _open(velocity: sheetVelocity);
    } else {
      _springTo(0, velocity: sheetVelocity, then: _remove);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Tap is left to the child button; this detector only claims vertical
    // drags, which win the arena once the finger moves past slop.
    // Repaint boundaries (BL-070): the outer one keeps the moving button from
    // repainting the screen behind; the inner one lets it reuse its layer.
    return RepaintBoundary(
      child: Listener(
        // The button's place takes touches even while the button is away from it.
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onPointerDown,
        onPointerUp: _onPointerGone,
        onPointerCancel: _onPointerGone,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (_) => _start(),
          onVerticalDragUpdate: (d) => _update(d.delta.dy),
          onVerticalDragEnd: (d) => _end(d.primaryVelocity ?? 0),
          onVerticalDragCancel: () => _end(0),
          child: ValueListenableBuilder<double>(
            valueListenable: _buttonLift,
            builder: (context, lift, child) => Transform.translate(offset: Offset(0, -lift), child: child),
            child: RepaintBoundary(child: widget.builder(context, _onTap)),
          ),
        ),
      ),
    );
  }
}

/// A Material [FloatingActionButton] wired to [DragUpAction] (tap or drag-up to
/// open [pageBuilder]). With a [label] it is an extended one.
class DragUpFab extends StatelessWidget {
  const DragUpFab({
    super.key,
    required this.pageBuilder,
    required this.child,
    this.label,
    this.onResult,
    this.tooltip,
  });

  final SheetPageBuilder pageBuilder;

  /// The icon.
  final Widget child;
  final String? label;

  /// Names the button for screen readers and on long press.
  final String? tooltip;
  final ValueChanged<Object?>? onResult;

  @override
  Widget build(BuildContext context) {
    return DragUpAction(
      pageBuilder: pageBuilder,
      onResult: onResult,
      // No hero: several tab FABs stay mounted at once (StatefulShell), so a
      // shared default hero tag collides. We animate the sheet ourselves.
      builder: (context, onTap) => PressableScale(
        child: label == null
            ? FloatingActionButton(onPressed: onTap, tooltip: tooltip, heroTag: null, child: child)
            : FloatingActionButton.extended(
                onPressed: onTap,
                tooltip: tooltip,
                heroTag: null,
                icon: child,
                label: Text(label!),
              ),
      ),
    );
  }
}
