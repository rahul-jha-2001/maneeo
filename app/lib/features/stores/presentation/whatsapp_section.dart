import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/features/stores/data/store_settings_repository.dart';

class WhatsAppSection extends ConsumerStatefulWidget {
  const WhatsAppSection({super.key, required this.isOwner});
  final bool isOwner;
  @override
  ConsumerState<WhatsAppSection> createState() => _WhatsAppSectionState();
}

class _WhatsAppSectionState extends ConsumerState<WhatsAppSection>
    with WidgetsBindingObserver {
  WhatsAppStatus? _route;
  bool _busy = false;
  bool _error = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final generation = ++_generation;
    try {
      final route = await ref.read(storeSettingsRepositoryProvider).status();
      if (mounted && generation == _generation) {
        setState(() {
          _route = route;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted && generation == _generation) setState(() => _error = true);
    }
  }

  Future<void> _act(String action) async {
    if (_busy || !widget.isOwner) return;
    final repo = ref.read(storeSettingsRepositoryProvider);
    final route = _route!;
    final l = context.l10n;
    if (action == 'disconnect') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.waConfirm),
          content: Text(l.waHint),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.authCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.waDisconnect),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    setState(() {
      _busy = true;
      _error = false;
    });
    try {
      if (action == 'disconnect') {
        await repo.disconnect(route.id!);
      } else if (action == 'retry') {
        await repo.retry(route.id!);
      } else {
        final launch = ref.read(whatsappLauncherProvider);
        final uri = await repo.start();
        if (!mounted) return;
        if (!await launch(uri)) throw StateError('Browser unavailable');
        return;
      }
      if (mounted) await _refresh();
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final route = _route;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(l.waTitle, style: theme.textTheme.titleMedium),
            ),
            IconButton(
              onPressed: _busy ? null : _refresh,
              tooltip: l.waRefresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_error)
          Text(l.waError, style: TextStyle(color: theme.colorScheme.error)),
        if (route != null) ...[
          Text(switch (route.status) {
            'active' => l.waActive,
            'connecting' => l.waConnecting,
            'needs_attention' => l.waAttention,
            _ => l.waDisconnected,
          }, style: theme.textTheme.titleSmall),
          if (route.name != null) Text(route.name!),
          if (route.number != null) Text(route.number!),
          if (route.status == 'active')
            Text(route.verified ? l.waDelivered : l.waTest),
          if (route.next == 'add_payment_method') Text(l.waPayment),
          if (route.next == 'open_business_app') Text(l.waOpen),
          if (widget.isOwner) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                if (route.next == 'connect' || route.next == 'reauthorize')
                  FilledButton(
                    onPressed: _busy ? null : () => _act('connect'),
                    child: Text(
                      route.next == 'connect' ? l.waConnect : l.waReconnect,
                    ),
                  ),
                if (route.id != null &&
                    route.next != 'reauthorize' &&
                    ['connecting', 'needs_attention'].contains(route.status))
                  FilledButton(
                    onPressed: _busy ? null : () => _act('retry'),
                    child: Text(l.appRetry),
                  ),
                if (route.id != null)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _act('disconnect'),
                    child: Text(l.waDisconnect),
                  ),
              ],
            ),
            if (route.id != null)
              Text(l.waHint, style: theme.textTheme.bodySmall),
          ],
        ],
      ],
    );
  }
}
