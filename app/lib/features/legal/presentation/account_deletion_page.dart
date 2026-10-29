import 'package:flutter/material.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/errors/error_messages.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/legal/legal_details.dart';
import 'package:maneeo/features/legal/presentation/legal_document_page.dart';
import 'package:maneeo/l10n/app_localizations.dart';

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

  /// Contact for privacy questions, sourced from [legalGrievanceEmail] so the
  /// app and the privacy policy cannot drift apart.
  static const privacySupportEmail = legalGrievanceEmail;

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
    final l10n = context.l10n;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.legalDeleteConfirmTitle),
        content: Text(l10n.legalDeleteConfirmBody(widget.phoneNumber)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.legalKeepAccount),
          ),
          FilledButton(
            key: const ValueKey('confirm-delete-account'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.legalDeleteAccountButton),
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
    messenger.showSnackBar(SnackBar(content: Text(l10n.legalDeleteSucceeded)));
  }

  String _errorMessage(AppLocalizations l10n, AppException error) {
    if (error is SoleStoreOwnerCannotDeleteAccountException) {
      if (error.storeNames.isEmpty) return l10n.legalSoleOwnerBlocked;
      return l10n.legalDeleteBlockedShops(
        l10n.legalSoleOwnerBlocked,
        error.storeNames.join(', '),
      );
    }
    return userMessageFor(l10n, error);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Text(l10n.legalDeleteAccountButton),
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          _Section(
            title: l10n.legalWhatIsDeletedTitle,
            body: l10n.legalWhatIsDeletedBody,
          ),
          _Section(
            title: l10n.legalWhatIsKeptTitle,
            body: l10n.legalWhatIsKeptBody,
          ),
          if (widget.phoneNumber.isNotEmpty)
            _Section(
              title: l10n.legalAccountBeingDeletedTitle,
              body: '${widget.displayName}\n${widget.phoneNumber}',
            ),
          _Section(
            title: l10n.legalBeforeContinueTitle,
            body: l10n.legalBeforeContinueBody,
          ),
          if (_error != null) ...[
            _ErrorNotice(message: _errorMessage(l10n, _error!)),
            const SizedBox(height: 20),
          ],
          Text(
            l10n.legalPrivacyContact(AccountDeletionPage.privacySupportEmail),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.mutedInk,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LegalDocumentPage(
                  title: l10n.legalPrivacyPolicyTitle,
                  assetPath: LegalDocumentPage.privacyPolicyAsset,
                ),
              ),
            ),
            child: Text(l10n.legalReadPrivacyPolicy),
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
                : Text(l10n.legalDeleteMyAccount),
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
