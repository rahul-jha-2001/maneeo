import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/features/inventory/presentation/product_thumbnail.dart';
import 'package:unknown/features/suggestions/domain/product_suggestion.dart';

ValueKey<String> suggestionChipKey(String productId) =>
    ValueKey('suggestion-chip-$productId');

const suggestionChipsKey = ValueKey('suggestion-chips');

/// A single row of up to five likely products. Tapping one picks it.
class SuggestionChips extends StatelessWidget {
  const SuggestionChips({
    required this.suggestions,
    required this.onPick,
    required this.onDismiss,
    super.key,
  });

  final List<ProductSuggestion> suggestions;
  final ValueChanged<ProductSuggestion> onPick;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = suggestions.length > 5 ? 5 : suggestions.length;
    return Container(
      key: suggestionChipsKey,
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: shown,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final s = suggestions[index];
                  const fallback = Icon(Icons.inventory_2_outlined, size: 20);
                  return ActionChip(
                    key: suggestionChipKey(s.productId),
                    avatar: s.primaryImageId == null
                        ? fallback
                        : ClipOval(
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: ProductThumbnail(
                                productId: s.productId,
                                imageId: s.primaryImageId!,
                                fallback: fallback,
                              ),
                            ),
                          ),
                    label: Text(s.name, overflow: TextOverflow.ellipsis),
                    onPressed: () => onPick(s),
                  );
                },
              ),
            ),
          ),
          IconButton(
            tooltip: context.l10n.billingDismissSuggestions,
            icon: const Icon(Icons.close, size: 20),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
