import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/l10n/language_picker.dart';
import 'package:unknown/core/l10n/locale_controller.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/l10n/app_localizations.dart';

const profileSwitchStoreKey = ValueKey('profile-switch-store');
const profileLanguageKey = ValueKey('profile-language');
const profilePrivacyPolicyKey = ValueKey('profile-privacy-policy');
const profileSignOutKey = ValueKey('profile-sign-out');
const profileDeleteAccountKey = ValueKey('profile-delete-account');

/// The account surface behind the home avatar.
///
/// A dedicated page rather than a popup menu: the destructive delete action is
/// kept apart from sign out, the deletion flow gets room for its explanation,
/// and Google Play's account-deletion requirement gets a discoverable in-app
/// path. It also gives future profile features a home.
class ProfilePage extends StatelessWidget {
  const ProfilePage({
    super.key,
    required this.user,
    required this.selectedStore,
    required this.hasMultipleStores,
    required this.onSwitchStore,
    required this.onOpenStoreDetail,
    required this.onOpenPrivacyPolicy,
    required this.onSignOut,
    required this.onDeleteAccount,
  });

  final UserProfile user;
  final StoreMembershipSummary selectedStore;
  final bool hasMultipleStores;
  final VoidCallback onSwitchStore;
  final VoidCallback onOpenStoreDetail;
  final VoidCallback onOpenPrivacyPolicy;
  final VoidCallback onSignOut;
  final VoidCallback onDeleteAccount;

  String _displayName(AppLocalizations l10n) {
    final name = user.displayName.trim();
    if (name.isNotEmpty) return name;
    final phone = user.phoneNumber.trim();
    return phone.isNotEmpty ? phone : l10n.profileYourAccount;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Text(context.l10n.profileTitle),
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Text(
            _displayName(context.l10n),
            style: theme.textTheme.headlineSmall?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            user.phoneNumber,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.mutedInk,
            ),
          ),
          const SizedBox(height: 28),
          _SectionTitle(context.l10n.profileCurrentShop),
          const SizedBox(height: 10),
          _CurrentShop(store: selectedStore, onTap: onOpenStoreDetail),
          const SizedBox(height: 28),
          if (hasMultipleStores) ...[
            _ActionRow(
              key: profileSwitchStoreKey,
              icon: Icons.storefront_outlined,
              label: context.l10n.profileSwitchStore,
              onTap: onSwitchStore,
            ),
            const SizedBox(height: 10),
          ],
          Consumer(
            builder: (context, ref, _) => _ActionRow(
              key: profileLanguageKey,
              icon: Icons.translate_rounded,
              label: context.l10n.languageTitle,
              detail: currentAppLanguage(
                context,
                ref.watch(localeControllerProvider),
              ).nativeName,
              onTap: () => showLanguagePicker(context),
            ),
          ),
          const SizedBox(height: 10),
          _ActionRow(
            key: profilePrivacyPolicyKey,
            icon: Icons.privacy_tip_outlined,
            label: context.l10n.profilePrivacyPolicy,
            onTap: onOpenPrivacyPolicy,
          ),
          const SizedBox(height: 10),
          _ActionRow(
            key: profileSignOutKey,
            icon: Icons.logout_rounded,
            label: context.l10n.profileSignOut,
            onTap: onSignOut,
          ),
          const SizedBox(height: 10),
          _ActionRow(
            key: profileDeleteAccountKey,
            icon: Icons.delete_outline_rounded,
            label: context.l10n.profileDeleteAccount,
            onTap: onDeleteAccount,
            destructive: true,
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700),
    );
  }
}

class _CurrentShop extends StatelessWidget {
  const _CurrentShop({required this.store, required this.onTap});

  final StoreMembershipSummary store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  store.storeName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.actionContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    store.roleBadgeLabelFor(context.l10n),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.action,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.detail,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = destructive ? AppColors.error : AppColors.ink;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Icon(icon, color: color),
        title: Text(
          label,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: detail == null ? null : Text(detail!),
        trailing: destructive
            ? null
            : const Icon(Icons.chevron_right_rounded, color: AppColors.outline),
      ),
    );
  }
}
