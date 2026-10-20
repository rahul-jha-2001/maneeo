import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/l10n/language_picker.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/presentation/widgets/onboarding_scaffold.dart';

class PhoneSignInPage extends ConsumerStatefulWidget {
  const PhoneSignInPage({super.key});

  @override
  ConsumerState<PhoneSignInPage> createState() => _PhoneSignInPageState();
}

class _PhoneSignInPageState extends ConsumerState<PhoneSignInPage> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _otpFocusNode = FocusNode();

  bool _isCodeSent = false;
  bool _isLoading = false;
  String? _verificationId;
  String? _errorMessage;
  bool _otpSubmissionStarted = false;

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    _otpFocusNode.dispose();
    super.dispose();
  }

  String _formatPhoneNumber(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    return '+91$digits';
  }

  String _maskedPhoneNumber() {
    final digits = _phoneController.text;
    if (digits.length < 4) return '+91 ••••••••••';
    return '+91 ••••••${digits.substring(digits.length - 4)}';
  }

  Future<void> _sendOtp() async {
    final rawNumber = _phoneController.text.trim();
    if (!RegExp(r'^\d{10}$').hasMatch(rawNumber)) {
      setState(() => _errorMessage = context.l10n.authPhoneInvalid);
      return;
    }

    final fullNumber = _formatPhoneNumber(rawNumber);
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final authGateway = ref.read(authGatewayProvider);
    await authGateway.verifyPhoneNumber(
      phoneNumber: fullNumber,
      onCodeSent: (verificationId, resendToken) {
        if (!mounted) return;
        setState(() {
          _isCodeSent = true;
          _isLoading = false;
          _verificationId = verificationId;
          _otpSubmissionStarted = false;
        });
      },
      onVerificationFailed: (error) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _errorMessage = userMessageFor(context.l10n, error);
        });
      },
      onCodeAutoRetrievalTimeout: (verificationId) {
        if (!mounted) return;
        _verificationId = verificationId;
      },
    );
  }

  Future<void> _verifyOtp() async {
    if (_otpSubmissionStarted || _isLoading) return;
    final code = _otpController.text.trim();
    if (code.isEmpty || code.length < 6) {
      setState(() => _errorMessage = context.l10n.authOtpTooShort);
      return;
    }

    if (_verificationId == null) {
      setState(() => _errorMessage = context.l10n.authOtpSessionExpired);
      return;
    }

    setState(() {
      _otpSubmissionStarted = true;
      _isLoading = true;
      _errorMessage = null;
    });

    final authGateway = ref.read(authGatewayProvider);
    try {
      await authGateway.signInWithOtp(
        verificationId: _verificationId!,
        smsCode: code,
      );
      // SessionController reacts automatically to authStateChanges
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _otpSubmissionStarted = false;
        _isLoading = false;
        _errorMessage = userMessageFor(context.l10n, e);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _otpSubmissionStarted = false;
        _isLoading = false;
        _errorMessage = userMessageForError(context.l10n, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return OnboardingScaffold(
      actions: const [LanguageButton(), SizedBox(width: 8)],
      title: _isCodeSent
          ? context.l10n.authEnterCodeTitle
          : context.l10n.authEnterPhoneTitle,
      body: _isCodeSent
          ? context.l10n.authCodeSentBody(_maskedPhoneNumber())
          : context.l10n.authSmsNotice,
      content: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_errorMessage != null) ...[
              Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (!_isCodeSent) ...[
              TextField(
                key: const ValueKey('phone-number-field'),
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                autofocus: true,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: InputDecoration(
                  labelText: context.l10n.authMobileNumberLabel,
                  prefixText: '+91  ',
                  hintText: '9977636633',
                ),
                onChanged: (_) {
                  if (_errorMessage != null) {
                    setState(() => _errorMessage = null);
                  }
                },
                onSubmitted: (_) => _sendOtp(),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _isLoading ? null : _sendOtp,
                child: _isLoading
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.l10n.authSendCode),
              ),
            ] else ...[
              _OtpCodeInput(
                controller: _otpController,
                focusNode: _otpFocusNode,
                autofocus: true,
                enabled: !_isLoading,
                onChanged: (code) {
                  if (_errorMessage != null) {
                    setState(() => _errorMessage = null);
                  }
                  if (code.length == 6 && !_otpSubmissionStarted) {
                    _verifyOtp();
                  }
                },
                onSubmitted: (_) => _verifyOtp(),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _isLoading ? null : _verifyOtp,
                child: _isLoading
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.l10n.authVerifyContinue),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: _isLoading
                    ? null
                    : () {
                        setState(() {
                          _isCodeSent = false;
                          _otpSubmissionStarted = false;
                          _otpController.clear();
                          _errorMessage = null;
                        });
                      },
                child: Text(context.l10n.authChangeNumber),
              ),
              Text(
                context.l10n.authResendNotice,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OtpCodeInput extends StatelessWidget {
  const _OtpCodeInput({
    required this.controller,
    required this.focusNode,
    required this.autofocus,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      label: context.l10n.authOtpSemanticsLabel,
      hint: context.l10n.authOtpSemanticsHint,
      child: AnimatedBuilder(
        animation: Listenable.merge([controller, focusNode]),
        builder: (context, _) {
          final code = controller.text;
          final activeIndex = code.length.clamp(0, 5);

          return Stack(
            alignment: Alignment.center,
            children: [
              ExcludeSemantics(
                child: Opacity(
                  opacity: 0,
                  child: TextField(
                    key: const ValueKey('otp-code-field'),
                    controller: controller,
                    focusNode: focusNode,
                    autofocus: autofocus,
                    enabled: enabled,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    maxLength: 6,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: const InputDecoration(counterText: ''),
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                  ),
                ),
              ),
              IgnorePointer(
                child: Row(
                  children: [
                    for (var index = 0; index < 6; index++) ...[
                      if (index > 0) const SizedBox(width: 8),
                      Expanded(
                        child: AnimatedContainer(
                          key: ValueKey('otp-digit-$index'),
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 140),
                          height: 58,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: index < code.length
                                ? theme.colorScheme.primaryContainer.withValues(
                                    alpha: 0.35,
                                  )
                                : theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: focusNode.hasFocus && index == activeIndex
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.outlineVariant,
                              width: focusNode.hasFocus && index == activeIndex
                                  ? 2
                                  : 1,
                            ),
                          ),
                          child: Text(
                            index < code.length ? code[index] : '',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
