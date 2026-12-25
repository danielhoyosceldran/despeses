import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:despeses/core/theme/app_theme.dart';

void main() {
  test('status bar icons are readable over the transparent app bar', () {
    expect(AppTheme.light().appBarTheme.systemOverlayStyle!.statusBarIconBrightness, Brightness.dark);
    expect(AppTheme.dark().appBarTheme.systemOverlayStyle!.statusBarIconBrightness, Brightness.light);
  });
}
