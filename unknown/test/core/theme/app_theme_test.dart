import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/core/theme/app_theme.dart';

void main() {
  test('Maneeo theme exposes the approved color tokens', () {
    final theme = AppTheme.light();

    expect(AppColors.warmIvory, const Color(0xFFF7F3E9));
    expect(AppColors.white, const Color(0xFFFFFFFF));
    expect(AppColors.maneeoGreen, const Color(0xFF246B45));
    expect(AppColors.paleGreen, const Color(0xFFDCEBDF));
    expect(AppColors.turmeric, const Color(0xFFD8892B));
    expect(AppColors.charcoal, const Color(0xFF242722));
    expect(theme.colorScheme.primary, AppColors.action);
    expect(theme.colorScheme.surface, AppColors.surface);
    expect(theme.scaffoldBackgroundColor, AppColors.canvas);
    expect(theme.colorScheme.onSurface, AppColors.ink);
    expect(theme.colorScheme.secondary, AppColors.copper);
    expect(theme.colorScheme.onSecondary, AppColors.ink);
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
