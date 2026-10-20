import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/features/auth/domain/store_type.dart';

Future<StoreType?> showStoreTypeSheet(
  BuildContext context, {
  StoreType? selected,
}) {
  return showModalBottomSheet<StoreType>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.authStoreTypeSheetTitle,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            context.l10n.authStoreTypeSheetBody,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          for (final type in StoreType.values)
            Semantics(
              selected: selected == type,
              button: true,
              child: ListTile(
                minTileHeight: 52,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                selected: selected == type,
                selectedTileColor: Theme.of(context)
                    .colorScheme
                    .primaryContainer,
                title: Text(type.localizedLabel(context.l10n)),
                trailing: selected == type
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.of(context).pop(type),
              ),
            ),
        ],
      ),
    ),
  );
}
