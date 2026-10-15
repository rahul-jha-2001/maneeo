import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/core/theme/app_theme.dart';

void main() {
  test('Ink Ledger theme exposes the approved color tokens', () {
    final theme = AppTheme.light();

    expect(theme.colorScheme.primary, AppColors.action);
    expect(theme.colorScheme.surface, AppColors.surface);
    expect(theme.scaffoldBackgroundColor, AppColors.canvas);
    expect(theme.colorScheme.onSurface, AppColors.ink);
    expect(theme.colorScheme.secondary, AppColors.copper);
    expect(theme.colorScheme.secondaryContainer, AppColors.copperContainer);
    expect(theme.colorScheme.tertiary, AppColors.success);
    expect(theme.colorScheme.tertiaryContainer, AppColors.successContainer);
    expect(theme.colorScheme.error, AppColors.error);
    expect(theme.colorScheme.surfaceContainerHigh, AppColors.surfaceHigh);
  });

  test('filled buttons preserve a minimum 48 pixel touch target', () {
    final minimumSize = AppTheme.light().filledButtonTheme.style?.minimumSize
        ?.resolve(<WidgetState>{});

    expect(minimumSize, isNotNull);
    expect(minimumSize!.height, greaterThanOrEqualTo(48));
  });
}
