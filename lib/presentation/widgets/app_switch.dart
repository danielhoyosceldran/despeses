import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/haptics/haptics.dart';
import '../../core/theme/app_theme.dart';

/// App-styled toggle replacing Material [Switch]. Pill track fills with [accent]
/// when on / a gray when off, thumb slides across with a soft shadow.
/// Animates on the shared [AppDimens.animFast]/[AppDimens.animCurve] tokens and
/// routes its tick through [HapticsService].
class AppSwitch extends ConsumerWidget {
  const AppSwitch({super.key, required this.value, required this.onChanged, this.semanticLabel, this.onColor});

  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Localized accessible name announced along with the on/off state.
  final String? semanticLabel;

  /// Fill when on, instead of the accent.
  final Color? onColor;

  static const double _width = 46;
  static const double _height = 28;
  static const double _thumb = 22;
  static const double _pad = 3;
  static const double _tapTarget = 48;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final enabled = onChanged != null;

    void toggle() {
      if (!enabled) return;
      ref.read(hapticsProvider).selection();
      onChanged!(!value);
    }

    // Off is a solid gray, so the switch is still seen on a plain background.
    final trackColor =
        value ? onColor ?? colors.accentFill : colors.textDisabled;
    final thumbColor = value ? colors.onAccent : colors.surface;

    return Semantics(
      toggled: value,
      enabled: enabled,
      label: semanticLabel,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: GestureDetector(
          onTap: toggle,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: _tapTarget,
            height: _tapTarget,
            child: Center(
              child: AnimatedContainer(
                duration: AppDimens.animFast,
                curve: AppDimens.animCurve,
                width: _width,
                height: _height,
                padding: const EdgeInsets.all(_pad),
                decoration: BoxDecoration(
                  color: trackColor,
                  borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                ),
                child: AnimatedAlign(
                  duration: AppDimens.animFast,
                  curve: AppDimens.animCurve,
                  alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    width: _thumb,
                    height: _thumb,
                    decoration: BoxDecoration(
                      color: thumbColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                          color: colors.shadow,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
