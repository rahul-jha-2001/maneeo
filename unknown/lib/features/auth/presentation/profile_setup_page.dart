import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/presentation/widgets/onboarding_scaffold.dart';

const profileNameInputKey = ValueKey('profile-name-input');
const submitProfileButtonKey = ValueKey('submit-profile');

class ProfileSetupPage extends ConsumerStatefulWidget {
  const ProfileSetupPage({super.key});

  @override
  ConsumerState<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

class _ProfileSetupPageState extends ConsumerState<ProfileSetupPage> {
  final _nameController = TextEditingController();
  String? _localError;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _localError = 'Enter your name to continue.');
      return;
    }
    if (name.length > 100) {
      setState(() => _localError = 'Use 100 characters or fewer.');
      return;
    }
    setState(() => _localError = null);
    ref.read(sessionControllerProvider.notifier).submitProfile(name);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final submitting = session is SessionNeedsProfile && session.isSubmitting;
    final providerError = session is SessionNeedsProfile
        ? session.error?.message
        : null;
    final error = _localError ?? providerError;

    return OnboardingScaffold(
      title: 'What should we call you?',
      body: 'This name will be visible to your store owner and team.',
      actions: [
        PopupMenuButton<String>(
          tooltip: 'More options',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (value) {
            if (value == 'sign_out') {
              ref.read(sessionControllerProvider.notifier).signOut();
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'sign_out', child: Text('Sign out')),
          ],
        ),
      ],
      content: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null) ...[
              Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              key: profileNameInputKey,
              controller: _nameController,
              autofocus: true,
              enabled: !submitting,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.name],
              maxLength: 100,
              maxLengthEnforcement: MaxLengthEnforcement.none,
              decoration: const InputDecoration(
                labelText: 'Your name',
                hintText: 'Ramesh Kumar',
              ),
              buildCounter:
                  (
                    context, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) => currentLength >= 80
                  ? Text('$currentLength / $maxLength')
                  : null,
              onChanged: (_) {
                if (_localError != null) {
                  setState(() => _localError = null);
                }
              },
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: submitProfileButtonKey,
              onPressed: submitting ? null : _submit,
              child: submitting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}
