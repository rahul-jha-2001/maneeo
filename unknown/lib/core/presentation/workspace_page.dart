import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unknown/core/theme/app_colors.dart';

/// Shared route chrome for top-level workspaces opened from Home.
///
/// Feature pages own their content. This shell owns the route background,
/// system-bar appearance, safe areas, title, and Back navigation.
class WorkspacePage extends StatelessWidget {
  const WorkspacePage({
    required this.title,
    required this.child,
    this.immersive = false,
    this.actions = const [],
    super.key,
  });

  final String title;
  final Widget child;
  final bool immersive;
  final List<Widget> actions;

  static const backgroundColor = AppColors.canvas;

  @override
  Widget build(BuildContext context) {
    const overlayStyle = SystemUiOverlayStyle(
      statusBarColor: backgroundColor,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: backgroundColor,
      systemNavigationBarIconBrightness: Brightness.dark,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: backgroundColor,
        appBar: immersive
            ? null
            : AppBar(
                title: Text(title),
                actions: actions,
                backgroundColor: backgroundColor,
                surfaceTintColor: Colors.transparent,
                systemOverlayStyle: overlayStyle,
              ),
        body: immersive ? child : SafeArea(top: false, child: child),
      ),
    );
  }
}
