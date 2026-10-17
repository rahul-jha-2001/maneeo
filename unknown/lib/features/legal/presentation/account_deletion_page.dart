import 'package:flutter/material.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/legal/presentation/legal_document_page.dart';

/// In-app path to delete an account, required by Google Play for any app that
/// lets users create accounts.
///
/// The screen explains exactly what is removed and what is retained, captures an
/// explicit confirmation, and then calls the backend, which erases the personal
/// data and deletes the sign-in account. The user is signed out on success.
///
/// Deletion can be refused: a user who is the only owner of a shop that still
/// has other staff would leave those staff with a shop nobody can administer.
/// The refusal is shown here with the offending shop names.
class AccountDeletionPage extends StatefulWidget {
  const AccountDeletionPage({
    super.key,
    required this.phoneNumber,
    required this.displayName,
    required this.onDeleteAccount,
  });

  /// Contact for privacy questions. Replace with the published grievance
  /// address before release.
  static const privacySupportEmail = 'privacy@example.com';

  final String phoneNumber;
  final String displayName;

  /// Deletes the account and personal data on the server, then signs the user
  /// out. Throws an [AppException] when the server refuses.
  final Future<void> Function() onDeleteAccount;

  @override
  State<AccountDeletionPage> createState() => _AccountDeletionPageState();
}

class _AccountDeletionPageState extends State<AccountDeletionPage> {
  bool _isDeleting = false;
  AppException? _error;

  Future<void> _confirmAndDelete() async {
    final messenger = ScaffoldMessenger.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this account?'),
        content: Text(
          'Your account for ${widget.phoneNumber} will be closed, your personal '
          'data will be deleted and you will be signed out. Bills and stock '
          'records for the shop are kept, as explained above. This cannot be '
          'undone.',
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

    if (confirmed != true || !mounted) return;

    setState(() {
      _isDeleting = true;
      _error = null;
    });

    try {
      await widget.onDeleteAccount();
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _error = error;
      });
      return;
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _error = UnexpectedServerException(error.toString());
      });
      return;
    }

    if (!mounted) return;
    // The session is signed out, so the root route below already shows the
    // welcome screen. Popping this page returns the user to it.
    Navigator.of(context).pop();
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Your account and personal data were deleted.'),
      ),
    );
  }

  String _errorMessage(AppException error) {
    if (error is SoleStoreOwnerCannotDeleteAccountException &&
        error.storeNames.isNotEmpty) {
      return '${error.message} Shops: ${error.storeNames.join(', ')}.';
    }
    return error.message;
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
                'your phone number, your sign-in credentials, your membership in '
                'each shop and any join requests you have pending.',
          ),
          _Section(
            title: 'What is kept',
            body:
                'Bills, payments and stock records stay with the shop, because '
                'other staff rely on them and tax and accounting rules require '
                'them to be kept. These records are no longer linked to you as '
                'a person.',
          ),
          if (widget.phoneNumber.isNotEmpty)
            _Section(
              title: 'The account being deleted',
              body: '${widget.displayName}\n${widget.phoneNumber}',
            ),
          const _Section(
            title: 'Before you continue',
            body:
                'If you are the only owner of a shop that has other staff, '
                'transfer ownership or remove those staff first. Otherwise those '
                'staff would be left with a shop nobody can administer, so '
                'deletion is refused until you do.',
          ),
          if (_error != null) ...[
            _ErrorNotice(message: _errorMessage(_error!)),
            const SizedBox(height: 20),
          ],
          Text(
            'Privacy contact: ${AccountDeletionPage.privacySupportEmail}',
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
            onPressed: _isDeleting ? null : _confirmAndDelete,
            child: _isDeleting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Delete my account'),
          ),
        ],
      ),
    );
  }
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('account-deletion-error'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 20, color: AppColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.ink,
                height: 1.4,
              ),
            ),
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
