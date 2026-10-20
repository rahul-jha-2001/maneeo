import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/language_picker.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/presentation/phone_sign_in_page.dart';
import 'package:unknown/features/auth/presentation/widgets/onboarding_scaffold.dart';
import 'package:unknown/features/legal/presentation/legal_document_page.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({
    super.key,
    required this.onContinue,
    required this.onOpenPrivacyPolicy,
  });

  final VoidCallback onContinue;
  final VoidCallback onOpenPrivacyPolicy;

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      actions: const [LanguageButton(), SizedBox(width: 8)],
      title: 'Your shop, organised.',
      body: 'Inventory, billing and your daily shop work in one place.',
      illustration: ExcludeSemantics(
        child: Image.asset(
          'assets/illustrations/onboarding/welcome_shop.png',
          fit: BoxFit.contain,
        ),
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Bill faster · Know your stock · Manage your team',
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(height: 1.5),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: onContinue,
            child: const Text('Set up my store'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onContinue,
            child: const Text('I already have an account'),
          ),
          const SizedBox(height: 4),
          TextButton(
            key: const ValueKey('welcome-privacy-policy'),
            onPressed: onOpenPrivacyPolicy,
            child: const Text('Privacy policy'),
          ),
        ],
      ),
    );
  }
}

class SignedOutWelcomeGate extends ConsumerStatefulWidget {
  const SignedOutWelcomeGate({super.key});

  @override
  ConsumerState<SignedOutWelcomeGate> createState() =>
      _SignedOutWelcomeGateState();
}

class _SignedOutWelcomeGateState extends ConsumerState<SignedOutWelcomeGate> {
  bool? _hasSeenWelcome;

  @override
  void initState() {
    super.initState();
    _loadPreference();
  }

  Future<void> _loadPreference() async {
    var seen = false;
    try {
      seen = await ref.read(onboardingPreferencesProvider).hasSeenWelcome();
    } catch (error) {
      debugPrint('Could not read Welcome preference: $error');
    }
    if (mounted) setState(() => _hasSeenWelcome = seen);
  }

  Future<void> _continue() async {
    if (!mounted) return;
    setState(() => _hasSeenWelcome = true);
    try {
      await ref.read(onboardingPreferencesProvider).markWelcomeSeen();
    } catch (error) {
      debugPrint('Could not save Welcome preference: $error');
    }
  }

  void _openPrivacyPolicy() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const LegalDocumentPage(
          title: 'Privacy policy',
          assetPath: LegalDocumentPage.privacyPolicyAsset,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return switch (_hasSeenWelcome) {
      null => const Scaffold(body: Center(child: CircularProgressIndicator())),
      true => const PhoneSignInPage(),
      false => WelcomePage(
        onContinue: _continue,
        onOpenPrivacyPolicy: _openPrivacyPolicy,
      ),
    };
  }
}
