import 'package:flutter/material.dart';

class OnboardingScaffold extends StatelessWidget {
  const OnboardingScaffold({
    super.key,
    required this.title,
    required this.body,
    required this.content,
    this.illustration,
    this.footer,
    this.actions = const [],
  });

  final String title;
  final String body;
  final Widget content;
  final Widget? illustration;
  final Widget? footer;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboardOpen = media.viewInsets.bottom > 0;
    final largeText = media.textScaler.scale(16) >= 27;

    return Scaffold(
      appBar: actions.isEmpty
          ? null
          : AppBar(automaticallyImplyLeading: false, actions: actions),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showIllustration =
                illustration != null &&
                !keyboardOpen &&
                !largeText &&
                constraints.maxHeight >= 700;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                24,
                24,
                24,
                24 + media.viewInsets.bottom,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 440,
                    minHeight: constraints.maxHeight - 48,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (showIllustration) ...[
                        SizedBox(height: 220, child: illustration),
                        const SizedBox(height: 28),
                      ],
                      Text(
                        title,
                        style: Theme.of(context).textTheme.headlineLarge
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                            ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        body,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 28),
                      content,
                      if (footer != null) ...[
                        const SizedBox(height: 16),
                        footer!,
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
