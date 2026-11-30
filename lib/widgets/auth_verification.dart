import 'dart:async';

import 'package:flutter/material.dart';

import '../models/auth_challenge.dart';
import '../models/auth_session.dart';
import '../services/api_service.dart';
import '../theme/app_icons.dart';

import 'otp_digit_field.dart';
import 'password_requirements.dart';
import 'smart_text_form_field.dart';

typedef _AuthResult = ({AuthSession? session, String? notice});

Future<AuthSession?> verifyEmailChallenge(
  BuildContext context, {
  required AuthChallenge challenge,
  required bool registration,
  required Future<AuthStart> Function() resend,
}) async {
  final result = await _open(
    context,
    _AuthDialog(
      challenge: challenge,
      registration: registration,
      resend: resend,
    ),
  );
  return result?.session;
}

Future<String?> openPasswordRecovery(BuildContext context, String email) async {
  final result = await _open(
    context,
    _AuthDialog(email: email.contains('@') ? email.trim() : ''),
  );
  return result?.notice;
}

Future<String?> openPasswordChange(BuildContext context) async {
  final result = await _open(
    context,
    const _AuthDialog(changingPassword: true),
  );
  return result?.notice;
}

Future<_AuthResult?> _open(BuildContext context, _AuthDialog dialog) =>
    showDialog<_AuthResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => dialog,
    );

enum _Step { email, code, password }

class _AuthDialog extends StatefulWidget {
  const _AuthDialog({
    this.challenge,
    this.registration = false,
    this.resend,
    this.email = '',
    this.changingPassword = false,
  });

  final AuthChallenge? challenge;
  final bool registration;
  final bool changingPassword;
  final Future<AuthStart> Function()? resend;
  final String email;

  @override
  State<_AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<_AuthDialog> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _currentPassword = TextEditingController();
  final _attemptedCodes = <String>{};
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  late _Step _step;
  late final Timer _timer;
  AuthChallenge? _challenge;
  PasswordResetGrant? _grant;
  DateTime? _codeExpires;
  DateTime? _grantExpires;
  DateTime? _resendAt;
  DateTime? _blockedUntil;
  bool _busy = false;
  bool _sending = false;
  bool _trust = false;
  bool _showPassword = false;
  bool _showConfirmation = false;
  bool _showCurrentPassword = false;
  String? _currentPasswordError;
  String? _error;
  String? _codeError;

  bool get _recovery => widget.resend == null;
  bool get _canTrust =>
      !_recovery &&
      !widget.registration &&
      _challenge != null &&
      ApiService.canTrustDevice(_challenge!);

  @override
  void initState() {
    super.initState();
    _step = widget.changingPassword ? _Step.password : _Step.email;
    if (widget.challenge case final challenge?) _setChallenge(challenge);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    _codeFocus.dispose();
    _passwordFocus.dispose();
    for (final controller in [
      _email,
      _code,
      _password,
      _confirmation,
      _currentPassword,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  int _secondsLeft(DateTime? deadline) {
    final ms = deadline?.difference(DateTime.now()).inMilliseconds ?? 0;
    return ms <= 0 ? 0 : (ms + 999) ~/ 1000;
  }

  String _clock(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  void _setChallenge(AuthChallenge challenge) {
    final now = DateTime.now();
    if (_challenge?.id != challenge.id) {
      _code.clear();
      _attemptedCodes.clear();
      _codeExpires = now.add(challenge.expiresIn);
      _trust = _trust && ApiService.canTrustDevice(challenge);
    }
    _challenge = challenge;
    _resendAt = now.add(challenge.resendAfter);
    _step = _Step.code;
  }

  Future<void> _run(
    Future<void> Function() action, {
    bool sending = false,
  }) async {
    if (_busy || _secondsLeft(_blockedUntil) > 0) return;
    setState(() {
      _busy = true;
      _sending = sending;
      _error = null;
      _codeError = null;
      _currentPasswordError = null;
    });
    try {
      await action();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.code == 'INVALID_OTP') {
          _codeError =
              'Invalid or expired code. Check it or request a new one.';
        } else if (error.statusCode == 429) {
          _blockedUntil = DateTime.now().add(
            error.retryAfter ?? const Duration(minutes: 1),
          );
          _error = 'Too many requests. Try again when the timer ends.';
        } else if (error.code == 'INVALID_RESET_TOKEN') {
          _grantExpires = DateTime.now();
          _grant = null;
          _password.clear();
          _confirmation.clear();
          _error = 'Reset authorization expired or was already used.';
        } else if (error.code == 'OTP_DELIVERY_UNAVAILABLE') {
          if (error.retryAfter case final delay?) {
            _resendAt = DateTime.now().add(delay);
          }
          _error = error.message;
        } else if (error.code == 'INVALID_CURRENT_PASSWORD') {
          _currentPasswordError = error.message;
        } else if (widget.changingPassword && error.statusCode == 404) {
          _error = 'Password change is unavailable on this server.';
        } else if (_recovery && error.statusCode == 404) {
          _error = 'Password reset is unavailable on this server.';
        } else {
          _error = error.message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() => _run(() async {
    if (_recovery) {
      final challenge = await ApiService.requestPasswordReset(
        _email.text,
        previousChallengeId: _challenge?.id,
      );
      if (mounted) setState(() => _setChallenge(challenge));
      return;
    }
    final result = await widget.resend!();
    if (!mounted) return;
    if (result.session case final session?) {
      Navigator.pop(context, (session: session, notice: null));
    } else if (result.challenge case final challenge?) {
      setState(() => _setChallenge(challenge));
    }
  }, sending: true);

  Future<void> _verifyCode() async {
    final id = _challenge!.id;
    if (!_recovery) {
      final session = await ApiService.verifyAuthentication(
        challengeId: id,
        otp: _code.text,
        registration: widget.registration,
        trustDevice: _canTrust && _trust,
      );
      if (mounted) {
        _code.clear();
        Navigator.pop(context, (session: session, notice: null));
      }
      return;
    }
    final grant = await ApiService.verifyPasswordReset(
      challengeId: id,
      otp: _code.text,
    );
    if (!mounted) return;
    setState(() {
      _code.clear();
      _grant = grant;
      _grantExpires = DateTime.now().add(grant.expiresIn);
      _step = _Step.password;
    });
  }

  Future<void> _resetPassword() async {
    final cleared = widget.changingPassword
        ? await ApiService.changePassword(
            currentPassword: _currentPassword.text,
            password: _password.text,
          )
        : await ApiService.resetPassword(
            resetToken: _grant!.token,
            password: _password.text,
          );
    if (!mounted) return;
    _grant = null;
    _password.clear();
    _confirmation.clear();
    _currentPassword.clear();
    final success = widget.changingPassword
        ? 'Password changed. Sign in with your new password.'
        : 'Password reset. Sign in with your new password.';
    Navigator.pop(context, (
      session: null,
      notice: cleared
          ? success
          : '$success Secure storage could not be cleared.',
    ));
  }

  void _editRecoveryEmail() {
    setState(() {
      _grant = null;
      _challenge = null;
      _code.clear();
      _password.clear();
      _confirmation.clear();
      _error = null;
      _codeError = null;
      _step = _Step.email;
    });
  }

  Future<void> _submit() async {
    if (_busy || _secondsLeft(_blockedUntil) > 0) return;
    if (_step == _Step.password &&
        !widget.changingPassword &&
        _secondsLeft(_grantExpires) == 0) {
      _editRecoveryEmail();
      return;
    }
    if (_step == _Step.code) {
      if (_secondsLeft(_codeExpires) == 0) return;
      if (_code.text.length != 6) {
        setState(() => _codeError = 'Enter all six digits.');
        _codeFocus.requestFocus();
        return;
      }
      _attemptedCodes.add(_code.text);
    } else if (!validateFields(_form.currentState)) {
      return;
    }
    FocusScope.of(context).unfocus();
    await switch (_step) {
      _Step.email => _sendCode(),
      _Step.code => _run(_verifyCode),
      _Step.password => _run(_resetPassword),
    };
  }

  Widget _emailField() => SmartTextFormField(
    key: const ValueKey('recovery-email'),
    controller: _email,
    enabled: !_busy,
    keyboardType: TextInputType.emailAddress,
    textInputAction: TextInputAction.done,
    autofillHints: const [AutofillHints.email],
    onFieldSubmitted: (_) => _submit(),
    decoration: const InputDecoration(labelText: 'Email address'),
    validator: (value) =>
        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value?.trim() ?? '')
        ? null
        : 'Enter a valid email address.',
  );

  String? get _maskedRecipient {
    if (_challenge?.maskedEmail case final masked?) return masked;
    if (!_recovery) return null;
    final email = _email.text.trim();
    final at = email.lastIndexOf('@');
    return at > 0 ? '${email.characters.first}•••${email.substring(at)}' : null;
  }

  void _onCodeChanged(String value) {
    if (_codeError != null) setState(() => _codeError = null);
    if (value.length == 6 && !_attemptedCodes.contains(value)) _submit();
  }

  Widget _codeField(int seconds) => OtpDigitField(
    key: const ValueKey('email-otp'),
    controller: _code,
    focusNode: _codeFocus,
    enabled: !_busy && seconds > 0,
    error: seconds == 0 ? 'Code expired. Request a new code.' : _codeError,
    onChanged: _onCodeChanged,
    onSubmitted: (_) => _submit(),
  );

  Widget _passwordField({bool confirmation = false, bool current = false}) {
    final shown = current
        ? _showCurrentPassword
        : confirmation
        ? _showConfirmation
        : _showPassword;
    return SmartTextFormField(
      key: ValueKey((confirmation, current)),
      controller: current
          ? _currentPassword
          : confirmation
          ? _confirmation
          : _password,
      focusNode: current || confirmation ? null : _passwordFocus,
      recheckWhen: confirmation ? _password : null,
      enabled: !_busy,
      obscureText: !shown,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: current
          ? const [AutofillHints.password]
          : confirmation
          ? null
          : const [AutofillHints.newPassword],
      textInputAction: confirmation
          ? TextInputAction.done
          : TextInputAction.next,
      onFieldSubmitted: confirmation ? (_) => _submit() : null,
      onChanged: current
          ? (_) => setState(() => _currentPasswordError = null)
          : null,
      decoration: InputDecoration(
        labelText: current
            ? 'Current password'
            : confirmation
            ? 'Confirm new password'
            : 'New password',
        errorText: current ? _currentPasswordError : null,
        suffixIcon: IconButton(
          tooltip: shown ? 'Hide password' : 'Show password',
          icon: Icon(shown ? AppIcons.hidePassword : AppIcons.showPassword),
          onPressed: _busy
              ? null
              : () => setState(() {
                  if (current) {
                    _showCurrentPassword = !shown;
                  } else if (confirmation) {
                    _showConfirmation = !shown;
                  } else {
                    _showPassword = !shown;
                  }
                }),
        ),
      ),
      validateOnBlur: current,
      validator: current
          ? (value) => value == null || value.isEmpty
                ? 'Enter your current password.'
                : null
          : confirmation
          ? (value) => confirmNewPassword(value, _password.text)
          : validateNewPassword,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final code = _secondsLeft(_codeExpires);
    final resend = _secondsLeft(_resendAt);
    final blocked = _secondsLeft(_blockedUntil);
    final grantExpired =
        !widget.changingPassword && _secondsLeft(_grantExpires) == 0;
    final title = switch (_step) {
      _Step.email => 'Forgot password?',
      _Step.code => 'Verify your email',
      _Step.password =>
        widget.changingPassword ? 'Change password' : 'Create a new password',
    };
    final action = switch (_step) {
      _Step.email => 'Send code',
      _Step.code => widget.registration ? 'Verify email' : 'Verify code',
      _Step.password =>
        widget.changingPassword
            ? 'Change password'
            : grantExpired
            ? 'Get a new code'
            : 'Reset password',
    };
    final unavailable = _busy || blocked > 0;
    final linkStyle = TextButton.styleFrom(minimumSize: const Size(0, 48));

    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
        icon: _step == _Step.code
            ? ExcludeSemantics(
                child: Icon(AppIcons.email, color: colors.primary),
              )
            : null,
        title: Text(title),
        content: SizedBox(
          width: 384,
          child: AutofillGroup(
            onDisposeAction: AutofillContextAction.cancel,
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_step == _Step.email) ...[
                    const Text('Enter the email address for your account.'),
                    const SizedBox(height: 16),
                    _emailField(),
                  ],
                  if (_step == _Step.code) ...[
                    if (_maskedRecipient case final recipient?)
                      Text(
                        _recovery
                            ? 'Code requested for $recipient'
                            : 'Code sent to $recipient',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    const SizedBox(height: 8),
                    Text(
                      'Check your spam or junk folder if the email is missing.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    if (_canTrust)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text('Trust this device for 30 days'),
                        value: _trust,
                        onChanged: _busy
                            ? null
                            : (value) =>
                                  setState(() => _trust = value ?? false),
                      ),
                    _codeField(code),
                    if (code > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Code expires in ${_clock(code)}.',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ],
                  if (_step == _Step.password)
                    if (grantExpired)
                      const Text(
                        'Request a new code to continue resetting your password.',
                      )
                    else ...[
                      if (widget.changingPassword) ...[
                        _passwordField(current: true),
                        const SizedBox(height: 12),
                      ],
                      _passwordField(),
                      PasswordRequirements(
                        controller: _password,
                        focusNode: _passwordFocus,
                      ),
                      const SizedBox(height: 12),
                      _passwordField(confirmation: true),
                    ],
                  if (_error case final error?) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(error, style: TextStyle(color: colors.error)),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: unavailable || (_step == _Step.code && code == 0)
                        ? null
                        : _submit,
                    child: _busy && (!_sending || _step == _Step.email)
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              semanticsLabel: 'Verifying or submitting',
                            ),
                          )
                        : Text(
                            blocked > 0
                                ? 'Try again in ${_clock(blocked)}'
                                : action,
                            textAlign: TextAlign.center,
                          ),
                  ),
                  if (_step == _Step.code)
                    TextButton(
                      style: linkStyle,
                      onPressed: unavailable || resend > 0 ? null : _sendCode,
                      child: Text(
                        _busy && _sending
                            ? 'Sending code…'
                            : resend > 0
                            ? 'Resend in ${_clock(resend)}'
                            : 'Resend code',
                      ),
                    ),
                  if (_recovery && _step == _Step.code)
                    TextButton(
                      style: linkStyle,
                      onPressed: _busy ? null : _editRecoveryEmail,
                      child: const Text('Change email'),
                    ),
                  TextButton(
                    style: linkStyle,
                    onPressed: _busy ? null : () => Navigator.pop(context),
                    child: const Text('Back'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
