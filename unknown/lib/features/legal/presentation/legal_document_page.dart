import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/legal/application/legal_document.dart';

/// Renders a bundled legal document (privacy policy, terms) in-app.
///
/// Google Play requires a privacy policy to be linked from inside the app as
/// well as from the store listing. Shipping the text with the app keeps it
/// readable offline and guaranteed to match the published revision.
class LegalDocumentPage extends StatefulWidget {
  const LegalDocumentPage({
    super.key,
    required this.title,
    required this.assetPath,
  });

  static const privacyPolicyAsset = 'assets/legal/privacy_policy.md';

  final String title;
  final String assetPath;

  @override
  State<LegalDocumentPage> createState() => _LegalDocumentPageState();
}

class _LegalDocumentPageState extends State<LegalDocumentPage> {
  late Future<List<LegalBlock>> _document;

  @override
  void initState() {
    super.initState();
    _document = _load();
  }

  Future<List<LegalBlock>> _load() async {
    final source = await rootBundle.loadString(widget.assetPath);
    return parseLegalDocument(source);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
      ),
      body: FutureBuilder<List<LegalBlock>>(
        future: _document,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _LegalLoadError();
          }
          final blocks = snapshot.data;
          if (blocks == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            itemCount: blocks.length,
            itemBuilder: (context, index) {
              return _LegalBlockView(block: blocks[index]);
            },
          );
        },
      ),
    );
  }
}

class _LegalBlockView extends StatelessWidget {
  const _LegalBlockView({required this.block});

  final LegalBlock block;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return switch (block) {
      LegalHeading(:final text, :final level) => Padding(
        padding: EdgeInsets.only(top: level == 1 ? 8 : 24, bottom: 8),
        child: Text(
          text,
          style: level == 1
              ? theme.textTheme.headlineSmall?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                )
              : theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
        ),
      ),
      LegalParagraph(:final text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          text,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppColors.mutedInk,
            height: 1.45,
          ),
        ),
      ),
      LegalBullet(:final text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 7, right: 10),
              child: SizedBox(
                width: 5,
                height: 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.outline,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.mutedInk,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    };
  }
}

class _LegalLoadError extends StatelessWidget {
  const _LegalLoadError();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.description_outlined, size: 40),
            const SizedBox(height: 12),
            Text(
              'This document could not be opened.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Please update the app, or contact support if this continues.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
