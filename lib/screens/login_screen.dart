import 'package:flutter/material.dart';

import '../models/auth_session.dart';
import '../services/api_service.dart';
import '../theme/app_icons.dart';
import '../theme/app_colors.dart'; // only for status colors (error / success)
import '../theme/app_effects.dart';
import '../theme/landing_colors.dart';
import '../widgets/app_message.dart';
import '../widgets/auth_verification.dart';
import '../widgets/password_requirements.dart';
import '../widgets/smart_text_form_field.dart';
import 'admin_dashboard_screen.dart';
import 'dashboard_screen.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  final int initialTab;
  final bool sessionExpired;
  const LoginScreen({
    super.key,
    this.initialTab = 0,
    this.sessionExpired = false,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  final _signInForm = GlobalKey<FormState>();
  final _registerForm = GlobalKey<FormState>();
  final _newPasswordFocus = FocusNode();

  // Sign-in controllers
  final _signInIdentifierCtrl = TextEditingController();
  final _signInPassCtrl = TextEditingController();

  // Register controllers
  final _regUsernameCtrl = TextEditingController();
  final _regEmailCtrl = TextEditingController();
  final _regPassCtrl = TextEditingController();
  final _regConfirmPassCtrl = TextEditingController();

  // Visibility toggles (independent per field)
  bool _signInObscure = true;
  bool _regObscure = true;
  bool _regConfirmObscure = true;

  // Validation & loading state
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.sessionExpired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showSnackbar(
            'Your session has expired. Please sign in again.',
            isError: true,
          );
        }
      });
    }
    _tab = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
  }

  @override
  void dispose() {
    _tab.dispose();
    _newPasswordFocus.dispose();
    _signInIdentifierCtrl.dispose();
    _signInPassCtrl.dispose();
    _regUsernameCtrl.dispose();
    _regEmailCtrl.dispose();
    _regPassCtrl.dispose();
    _regConfirmPassCtrl.dispose();
    super.dispose();
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  void _showSnackbar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: LandingColors.background,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LandingRadius.control),
          side: BorderSide(
            color: isError
                ? AppColors.rose.withValues(alpha: 0.4)
                : AppColors.emerald.withValues(alpha: 0.4),
          ),
        ),
        content: Row(
          children: [
            Icon(
              isError ? AppIcons.error : AppIcons.successBold,
              color: isError ? AppColors.rose : AppColors.emerald,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: LandingColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _submitSignIn() async {
    if (_loading || !validateFields(_signInForm.currentState)) return;
    final identifier = _signInIdentifierCtrl.text.trim();
    final password = _signInPassCtrl.text;

    setState(() => _loading = true);

    try {
      final result = await ApiService.beginLogin(
        usernameOrEmail: identifier,
        password: password,
      );
      var session = result.session;
      if (result.challenge case final challenge?) {
        if (!mounted) return;
        session = await verifyEmailChallenge(
          context,
          challenge: challenge,
          registration: false,
          resend: () => ApiService.beginLogin(
            usernameOrEmail: identifier,
            password: password,
          ),
        );
      }
      if (mounted) _signInPassCtrl.clear();
      if (session == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      if (!_continueSignIn(session)) return;
      await ThemeController.loadForCurrentUser();

      if (!_continueSignIn(session) || !mounted) return;

      // Centered success popup. The dashboard opens after it closes.
      if (result.challenge == null) {
        await showSuccessPopup(context, message: 'Login successful!');
      }

      if (!_continueSignIn(session) || !mounted) return;

      final role = session.role;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => _destination(role)),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _loading = false);

      _showSnackbar(
        e is ApiException ? e.message : 'Sign-in failed. Please try again.',
        isError: true,
      );
    }
  }

  Future<void> _submitRegister() async {
    if (_loading || !validateFields(_registerForm.currentState)) return;
    final username = _regUsernameCtrl.text.trim();
    final email = _regEmailCtrl.text.trim();
    final password = _regPassCtrl.text;
    setState(() => _loading = true);

    try {
      final result = await ApiService.beginRegistration(
        username: username,
        email: email,
        password: password,
      );
      var session = result.session;
      if (result.challenge case final challenge?) {
        if (!mounted) return;
        session = await verifyEmailChallenge(
          context,
          challenge: challenge,
          registration: true,
          resend: () => ApiService.beginRegistration(
            username: username,
            email: email,
            password: password,
          ),
        );
      }
      if (mounted) {
        _regPassCtrl.clear();
        _regConfirmPassCtrl.clear();
      }
      if (session == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      if (!_continueSignIn(session)) return;
      await ThemeController.loadForCurrentUser();

      if (!_continueSignIn(session) || !mounted) return;

      setState(() => _loading = false);
      _showSnackbar('Account created successfully!');

      final role = session.role;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => _destination(role)),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _loading = false);
      _showSnackbar(
        e is ApiException
            ? e.message
            : 'Registration failed. Please try again.',
        isError: true,
      );
    }
  }

  bool _continueSignIn(AuthSession session) {
    if (!identical(ApiService.session, session)) return false;
    if (mounted) return true;
    ApiService.logout();
    return false;
  }

  Future<void> _forgotPassword() async {
    final notice = await openPasswordRecovery(
      context,
      _signInIdentifierCtrl.text,
    );
    if (!mounted || notice == null) return;
    _signInPassCtrl.clear();
    _regPassCtrl.clear();
    _regConfirmPassCtrl.clear();
    _showSnackbar(notice);
  }

  Widget _destination(AccountRole role) => switch (role) {
    AccountRole.admin => const AdminDashboardScreen(),
    AccountRole.household => const DashboardScreen(),
  };

  // ── build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Follows the app-wide light/dark theme provided by MaterialApp.
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 840;
              final radius = BorderRadius.circular(28);
              final brand = _buildBrandPanel(compact: compact);
              final form = _buildFormPanel(compact: compact);

              return Center(
                child: SingleChildScrollView(
                  keyboardDismissBehavior: compact
                      ? ScrollViewKeyboardDismissBehavior.onDrag
                      : ScrollViewKeyboardDismissBehavior.manual,
                  padding: compact
                      ? const EdgeInsets.symmetric(horizontal: 16, vertical: 24)
                      : const EdgeInsets.all(32),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: compact ? 480 : 1080),
                    child: Container(
                      height: compact ? null : 660,
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        border: Border.all(color: LandingColors.border),
                        boxShadow: AppEffects.raised,
                      ),
                      child: ClipRRect(
                        borderRadius: radius,
                        child: compact
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [brand, form],
                              )
                            : Row(
                                children: [
                                  Expanded(flex: 5, child: brand),
                                  Expanded(flex: 6, child: form),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // ── Left brand panel ──────────────────────────────────────────────────────

  Widget _buildBrandPanel({required bool compact}) {
    final signIn = _tab.index == 0;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            LandingColors.primary,
            Color.lerp(LandingColors.primary, LandingColors.purple, 0.4)!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(top: -90, right: -70, child: _ring(280, 0.10)),
          Positioned(bottom: -130, left: -90, child: _ring(320, 0.08)),
          Padding(
            padding: EdgeInsets.all(compact ? 20 : 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (compact)
                  Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildBrandLogo(),
                      _buildBackLink(compact: true),
                    ],
                  )
                else ...[
                  _buildBrandLogo(),
                  const Spacer(),
                ],
                if (compact) const SizedBox(height: 12),
                Text(
                  signIn
                      ? 'Welcome to your energy dashboard'
                      : 'Start tracking your household electricity',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  signIn
                      ? 'Sign in to monitor consumption, review your records, and view forecasts.'
                      : 'Create an account to record meter readings and explore forecasts and estimated bills.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 15,
                    height: 1.6,
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(height: 28),
                  _brandPoint(AppIcons.recordReading, 'Record meter readings'),
                  const SizedBox(height: 14),
                  _brandPoint(AppIcons.usage, 'Monitor usage history'),
                  const SizedBox(height: 14),
                  _brandPoint(
                    AppIcons.forecast,
                    'Forecast consumption and estimate bills',
                  ),
                  const Spacer(),
                  _buildBackLink(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ring(double size, double alpha) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: alpha),
        border: Border.all(
          color: Colors.white.withValues(alpha: alpha * 2),
          width: 2,
        ),
      ),
    ),
  );

  // The logo on the brand panel. Clicking it goes back to the landing page.
  Widget _buildBrandLogo() {
    return Tooltip(
      message: 'Back to home',
      child: InkWell(
        borderRadius: BorderRadius.circular(LandingRadius.control),
        onTap: () => Navigator.maybePop(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(LandingRadius.control),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'E-FORECAST',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _brandPoint(IconData icon, String text) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  // Link back to the landing page, at the bottom of the brand panel.
  Widget _buildBackLink({bool compact = false}) {
    final link = TextButton.icon(
      onPressed: () {
        final navigator = Navigator.of(context);
        if (widget.sessionExpired && !navigator.canPop()) {
          navigator.pushReplacement(
            MaterialPageRoute(builder: (_) => const HomeScreen()),
          );
        } else {
          navigator.maybePop();
        }
      },
      icon: const Icon(Icons.arrow_back_rounded, size: 16),
      label: const Text('Back to home'),
      style: TextButton.styleFrom(
        foregroundColor: Colors.white.withValues(alpha: 0.92),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
    return compact ? link : Align(alignment: Alignment.centerLeft, child: link);
  }

  // ── Right form panel ──────────────────────────────────────────────────────

  Widget _buildFormPanel({required bool compact}) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(),
        const SizedBox(height: 24),
        _buildTabBar(compact: compact),
        const SizedBox(height: 24),
        if (_tab.index == 0)
          _buildSignInForm(compact: compact)
        else
          _buildRegisterForm(compact: compact),
      ],
    );
    return Container(
      color: LandingColors.surface,
      child: compact
          ? Padding(padding: const EdgeInsets.all(20), child: content)
          : Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 48,
                  vertical: 32,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: content,
                ),
              ),
            ),
    );
  }

  Widget _buildHeader() {
    final signIn = _tab.index == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          signIn ? 'Welcome' : 'Create an account',
          style: TextStyle(
            color: LandingColors.textPrimary,
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          signIn
              ? 'Sign in to view your household electricity records.'
              : 'Register to start tracking your household electricity.',
          style: TextStyle(
            color: LandingColors.textSecondary,
            fontSize: 14,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildTabBar({required bool compact}) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: LandingColors.backgroundSoft,
        borderRadius: BorderRadius.circular(LandingRadius.control),
        border: Border.all(color: LandingColors.border),
      ),
      child: TabBar(
        controller: _tab,
        labelPadding: compact
            ? const EdgeInsets.symmetric(horizontal: 8)
            : null,
        onTap: (_) => setState(() {}),
        dividerColor: Colors.transparent,
        indicator: BoxDecoration(
          color: LandingColors.primary,
          borderRadius: BorderRadius.circular(6),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: Colors.white,
        unselectedLabelColor: LandingColors.textSecondary,
        labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
        tabs: const [
          Tab(text: 'Sign In'),
          Tab(text: 'Register'),
        ],
      ),
    );
  }

  // ── Sign In Form ──────────────────────────────────────────────────────────

  Widget _buildSignInForm({required bool compact}) {
    return Form(
      key: _signInForm,
      child: Column(
        key: const ValueKey('signin'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildField(
            controller: _signInIdentifierCtrl,
            label: 'Email or Username',
            hint: 'Enter your email or username',
            icon: AppIcons.email,
            keyboardType: TextInputType.emailAddress,
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Enter your username or email.'
                : null,
          ),
          const SizedBox(height: 14),
          _buildPasswordField(
            controller: _signInPassCtrl,
            label: 'Password',
            obscure: _signInObscure,
            validator: (value) =>
                (value ?? '').isEmpty ? 'Enter your password.' : null,
            onSubmitted: (_) => _submitSignIn(),
            onToggle: () => setState(() => _signInObscure = !_signInObscure),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: _loading ? null : _forgotPassword,
              style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
              child: const Text('Forgot password?'),
            ),
          ),
          _buildSubmitButton(label: 'Sign In', onPressed: _submitSignIn),
          const SizedBox(height: 20),
          _buildSwitchPrompt(
            compact: compact,
            message: "Don't have an account?  ",
            action: 'Register',
            onTap: () => setState(() => _tab.animateTo(1)),
          ),
        ],
      ),
    );
  }

  // ── Register Form ─────────────────────────────────────────────────────────

  Widget _buildRegisterForm({required bool compact}) {
    return Form(
      key: _registerForm,
      child: Column(
        key: const ValueKey('register'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildField(
            controller: _regUsernameCtrl,
            label: 'Username',
            hint: 'Enter a username',
            icon: AppIcons.profile,
            validator: (value) {
              final length = (value ?? '').trim().runes.length;
              return length < 3 || length > 50 ? 'Use 3–50 characters.' : null;
            },
          ),
          const SizedBox(height: 14),
          _buildField(
            controller: _regEmailCtrl,
            label: 'Email Address',
            hint: 'you@gmail.com',
            icon: AppIcons.email,
            keyboardType: TextInputType.emailAddress,
            validator: (value) {
              final email = (value ?? '').trim();
              return email.length <= 100 &&
                      RegExp(
                        r'^[^@\s]+@gmail\.com$',
                        caseSensitive: false,
                      ).hasMatch(email)
                  ? null
                  : 'Enter a valid Gmail address.';
            },
          ),
          const SizedBox(height: 14),
          _buildPasswordField(
            controller: _regPassCtrl,
            label: 'Password',
            obscure: _regObscure,
            onToggle: () => setState(() => _regObscure = !_regObscure),
            focusNode: _newPasswordFocus,
            validator: validateNewPassword,
          ),
          PasswordRequirements(
            controller: _regPassCtrl,
            focusNode: _newPasswordFocus,
          ),
          const SizedBox(height: 14),
          _buildPasswordField(
            controller: _regConfirmPassCtrl,
            label: 'Confirm Password',
            obscure: _regConfirmObscure,
            onToggle: () =>
                setState(() => _regConfirmObscure = !_regConfirmObscure),
            recheckWhen: _regPassCtrl,
            validator: (value) => confirmNewPassword(value, _regPassCtrl.text),
            onSubmitted: (_) => _submitRegister(),
          ),
          const SizedBox(height: 24),
          _buildSubmitButton(
            label: 'Create Account',
            onPressed: _submitRegister,
          ),
          const SizedBox(height: 20),
          _buildSwitchPrompt(
            compact: compact,
            message: 'Already have an account?  ',
            action: 'Sign In',
            onTap: () => setState(() => _tab.animateTo(0)),
          ),
        ],
      ),
    );
  }

  // ── Shared Widget Builders ────────────────────────────────────────────────

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    required FormFieldValidator<String> validator,
  }) {
    return SmartTextFormField(
      validator: validator,
      enabled: !_loading,
      controller: controller,
      keyboardType: keyboardType,
      style: TextStyle(color: LandingColors.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 18, color: LandingColors.textSecondary),
      ),
    );
  }

  Widget _buildPasswordField({
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback onToggle,
    required FormFieldValidator<String> validator,
    FocusNode? focusNode,
    Listenable? recheckWhen,
    ValueChanged<String>? onSubmitted,
  }) {
    return SmartTextFormField(
      controller: controller,
      validator: validator,
      focusNode: focusNode,
      recheckWhen: recheckWhen,
      enabled: !_loading,
      obscureText: obscure,
      validateOnBlur: false,
      onFieldSubmitted: onSubmitted,
      textInputAction: onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.done,
      style: TextStyle(color: LandingColors.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(
          AppIcons.lock,
          size: 18,
          color: LandingColors.textSecondary,
        ),
        suffixIcon: IconButton(
          icon: Icon(
            obscure ? AppIcons.showPassword : AppIcons.hidePassword,
            size: 18,
            color: LandingColors.textSecondary,
          ),
          splashRadius: 18,
          onPressed: onToggle,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(LandingRadius.control),
          borderSide: BorderSide(color: LandingColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(LandingRadius.control),
          borderSide: BorderSide(color: LandingColors.primary, width: 1.5),
        ),
        errorStyle: const TextStyle(color: AppColors.rose, fontSize: 12),
      ),
    );
  }

  Widget _buildSubmitButton({
    required String label,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      height: 48,
      child: ElevatedButton(
        onPressed: _loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: LandingColors.primary,
          disabledBackgroundColor: LandingColors.primary.withValues(alpha: 0.6),
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LandingRadius.control),
          ),
          elevation: 0,
        ),
        child: _loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }

  Widget _buildSwitchPrompt({
    required bool compact,
    required String message,
    required String action,
    required VoidCallback onTap,
  }) {
    final prompt = Text(
      message,
      style: TextStyle(color: LandingColors.textSecondary, fontSize: 13),
    );
    final label = Text(
      action,
      style: TextStyle(
        color: LandingColors.primary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
    if (compact) {
      return Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          prompt,
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            child: label,
          ),
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        prompt,
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(onTap: onTap, child: label),
        ),
      ],
    );
  }
}
