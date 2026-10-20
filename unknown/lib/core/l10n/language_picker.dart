import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/app_languages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/l10n/locale_controller.dart';

/// Opens the language picker as a bottom sheet.
///
/// [languages] defaults to every listed language; tests pass a smaller list.
Future<void> showLanguagePicker(
  BuildContext context, {
  List<AppLanguage> languages = appLanguages,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => LanguagePickerSheet(languages: languages),
  );
}

/// The language the app is showing right now, as a listed [AppLanguage].
AppLanguage currentAppLanguage(
  BuildContext context,
  Locale? chosen, {
  List<AppLanguage> languages = appLanguages,
}) {
  final active = chosen ?? Localizations.maybeLocaleOf(context);
  for (final language in languages) {
    if (language.locale.languageCode == active?.languageCode) return language;
  }
  return languages.first;
}

/// Each language is named in its own script so people can find theirs without
/// reading English. Languages without a shipped translation are visible but
/// not selectable, so the roadmap is honest instead of hidden.
class LanguagePickerSheet extends ConsumerWidget {
  const LanguagePickerSheet({super.key, this.languages = appLanguages});

  final List<AppLanguage> languages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(localeControllerProvider);
    final l10n = context.l10n;
    final theme = Theme.of(context);

    Future<void> choose(Locale? locale) async {
      await ref.read(localeControllerProvider.notifier).select(locale);
      if (context.mounted) Navigator.of(context).pop();
    }

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(l10n.languageTitle, style: theme.textTheme.titleLarge),
        ),
        _LanguageTile(
          key: const ValueKey('language-device-default'),
          title: l10n.languageDeviceDefault,
          selected: chosen == null,
          onTap: () => choose(null),
        ),
        for (final language in languages)
          _LanguageTile(
            key: ValueKey('language-${language.locale.languageCode}'),
            title: language.nativeName,
            subtitle: language.available ? null : l10n.languageComingSoon,
            selected: chosen?.languageCode == language.locale.languageCode,
            onTap: language.available ? () => choose(language.locale) : null,
          ),
      ],
    );
  }
}

class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      selected: selected,
      enabled: onTap != null,
      onTap: onTap,
      trailing: selected ? const Icon(Icons.check_rounded) : null,
    );
  }
}

/// Compact language control for sign-in screens: a globe and the current
/// language in its own script.
class LanguageButton extends ConsumerWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = currentAppLanguage(
      context,
      ref.watch(localeControllerProvider),
    );
    return Tooltip(
      message: context.l10n.languageChangeTooltip,
      child: TextButton.icon(
        key: const ValueKey('language-button'),
        onPressed: () => showLanguagePicker(context),
        icon: const Icon(Icons.translate_rounded),
        label: Text(current.nativeName),
      ),
    );
  }
}
