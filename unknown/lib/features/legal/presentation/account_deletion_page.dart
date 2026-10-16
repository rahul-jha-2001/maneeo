import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/legal/presentation/legal_document_page.dart';

/// In-app path to delete an account, required by Google Play for any app that
/// lets users create accounts.
///
/// This screen explains exactly what is removed and what is retained, captures
/// an explicit confirmation, and hands the user a ready-to-send request. The
/// account is signed out afterwards.
///
/// Self-serve deletion is not wired to the backend yet: deactivating a user has
/// real consequences for store ownership and for immutable billing history, so
/// it needs a deliberate backend contract. See
/// `docs/compliance/2026-10-16-google-play-india-compliance.md`.
class AccountDeletionPage extends StatelessWidget {
  const AccountDeletionPage({
    super.key,
    required this.phoneNumber,
    required this.displayName,
    required this.onSignOut,
    this.supportEmail = privacySupportEmail,
  });

  /// Contact that receives deletion requests. Replace with the published
  /// grievance address before release.
  static const privacySupportEmail = 'privacy@example.com';

  final String phoneNumber;
  final String displayName;
  final Future<void> Function() onSignOut;
  final String supportEmail;

  Future<void> _confirmAndSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this account?'),
        content: Text(
          'Your account for $phoneNumber will be closed and you will be signed '
          'out. Bills and stock records for the shop are kept, as explained '
          'above.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep my account'),
          ),
          FilledButton(
            key: const ValueKey('confirm-delete-account'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final request =
        'Account deletion request\n'
        'Name: ${displayName.trim().isEmpty ? '(not set)' : displayName.trim()}\n'
        'Phone: $phoneNumber\n'
        'Please delete my account and personal data.';

    await Clipboard.setData(ClipboardData(text: request));
    await onSignOut();

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Request copied. Send it to $supportEmail to complete deletion.',
        ),
        duration: const Duration(seconds: 8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: const Text('Delete account'),
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          _Section(
            title: 'What is deleted',
            body:
                'Your account and the personal data attached to it: your name, '
                'your phone number, and your membership in each store.',
          ),
          _Section(
            title: 'What is kept',
            body:
                'Bills, payments and stock records stay with the shop, because '
                'other staff rely on them and tax and accounting rules require '
                'them to be kept. These records are no longer linked to you as '
                'a person.',
          ),
          if (phoneNumber.isNotEmpty)
            _Section(
              title: 'The account being deleted',
              body: '$displayName\n$phoneNumber',
            ),
          const _Section(
            title: 'Before you continue',
            body:
                'If you are the only owner of a shop that has other staff, '
                'transfer ownership or delete the shop first. Otherwise those '
                'staff will lose access.',
          ),
          const _Section(
            title: 'How to finish',
            body:
                'Confirming signs you out and copies a deletion request to your '
                'clipboard. Send that request to the address below to complete '
                'deletion.',
          ),
          const SizedBox(height: 8),
          Text(
            'Privacy contact: $privacySupportEmail',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.mutedInk,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const LegalDocumentPage(
                  title: 'Privacy policy',
                  assetPath: LegalDocumentPage.privacyPolicyAsset,
                ),
              ),
            ),
            child: const Text('Read the privacy policy'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('request-account-deletion'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => _confirmAndSignOut(context),
            child: const Text('Delete my account'),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.mutedInk,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
