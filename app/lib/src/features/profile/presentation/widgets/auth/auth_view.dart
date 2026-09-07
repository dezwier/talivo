import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/auth/oauth_web_stub.dart' if (dart.library.html) 'package:archipelago/src/features/profile/presentation/widgets/auth/oauth_web_impl.dart' as oauth_web;
import 'package:archipelago/src/features/profile/presentation/widgets/auth/login_form.dart';

typedef OnRegisterCallback = Future<void> Function(
  String username,
  String email,
  String password,
);

class AuthView extends StatefulWidget {
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool isLoading;
  final VoidCallback onLogin;
  final VoidCallback? onForgotPassword;
  /// [loginOnly] true when from Sign-in tab (do not register).
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithGoogle;
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithApple;
  /// Web only: GIS button to show instead of the regular Google button. When set, [onWebGoogleSignInWithToken] is used.
  final Widget? googleSignInButton;
  /// Web only: called when user completes Google sign-in via the GIS button. [loginOnly] true on Sign-in tab.
  final void Function(String idToken, {String? nativeLanguage, String? learningLanguage, bool loginOnly})? onWebGoogleSignInWithToken;
  final OnRegisterCallback? onRegister;
  final void Function(String message)? onShowError;

  const AuthView({
    super.key,
    required this.usernameController,
    required this.passwordController,
    required this.isLoading,
    required this.onLogin,
    this.onForgotPassword,
    this.onSignInWithGoogle,
    this.onSignInWithApple,
    this.googleSignInButton,
    this.onWebGoogleSignInWithToken,
    this.onRegister,
    this.onShowError,
  });

  @override
  State<AuthView> createState() => AuthViewState();
}

class AuthViewState extends State<AuthView> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Sign-up form state (Option B: self-contained)
  final _registerUsernameController = TextEditingController();
  final _registerEmailController = TextEditingController();
  final _registerPasswordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (widget.googleSignInButton != null && widget.onWebGoogleSignInWithToken != null) {
      oauth_web.setPendingWebGoogleSignIn((result) {
        if (!mounted) return;
        if (_tabController.index == 0) {
          widget.onWebGoogleSignInWithToken!(result.idToken, loginOnly: true);
        } else {
          widget.onWebGoogleSignInWithToken!(result.idToken, loginOnly: false);
        }
      });
    }
  }

  /// Switch to the Sign up tab (e.g. when user is told to register from Sign-in tab).
  void switchToSignUpTab() {
    _tabController.animateTo(1);
  }

  @override
  void dispose() {
    if (widget.googleSignInButton != null) {
      oauth_web.setPendingWebGoogleSignIn(null);
    }
    _tabController.dispose();
    _registerUsernameController.dispose();
    _registerEmailController.dispose();
    _registerPasswordController.dispose();
    super.dispose();
  }

  void _quickLogin(String email, String password) {
    widget.usernameController.text = email;
    widget.passwordController.text = password;
    widget.onLogin();
  }

  Widget _buildQuickLoginButton(BuildContext context, String email, String password) {
    return OutlinedButton(
      onPressed: widget.isLoading ? null : () => _quickLogin(email, password),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        side: BorderSide(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        email,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  Future<void> _handleRegister() async {
    final username = _registerUsernameController.text.trim();
    final email = _registerEmailController.text.trim();
    final password = _registerPasswordController.text;

    if (username.isEmpty || email.isEmpty || password.isEmpty) {
      return; // Caller shows error via onRegister result
    }
    if (password.length < 6) {
      return;
    }

    await widget.onRegister?.call(
      username,
      email,
      password,
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        final focusScope = FocusScope.of(context);
        if (!focusScope.hasPrimaryFocus) {
          focusScope.unfocus();
        }
      },
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                TabBar(
                  controller: _tabController,
                  tabs: [
                    Tab(text: AppLocalizations.of(context)!.authSignIn),
                    Tab(text: AppLocalizations.of(context)!.authSignUp),
                  ],
                  labelStyle: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _SignInTab(
                        usernameController: widget.usernameController,
                        passwordController: widget.passwordController,
                        isLoading: widget.isLoading,
                        onLogin: widget.onLogin,
                        onForgotPassword: widget.onForgotPassword,
                        onSignInWithGoogle: widget.onSignInWithGoogle,
                        onSignInWithApple: widget.onSignInWithApple,
                        googleSignInButton: widget.googleSignInButton,
                        buildQuickLoginButton: _buildQuickLoginButton,
                        onSwitchToSignUp: switchToSignUpTab,
                      ),
                      _SignUpTab(
                        registerUsernameController: _registerUsernameController,
                        registerEmailController: _registerEmailController,
                        registerPasswordController: _registerPasswordController,
                        isLoading: widget.isLoading,
                        onRegister: _handleRegister,
                        onSignInWithGoogle: widget.onSignInWithGoogle,
                        onSignInWithApple: widget.onSignInWithApple,
                        googleSignInButton: widget.googleSignInButton,
                        onSwitchToSignIn: () => _tabController.animateTo(0),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SocialButtonData {
  final String label;
  final String logoUrl;
  final IconData fallbackIcon;
  final Color fallbackColor;
  final Future<void> Function() onPressed;

  const _SocialButtonData({
    required this.label,
    required this.logoUrl,
    required this.fallbackIcon,
    required this.fallbackColor,
    required this.onPressed,
  });
}

class _SocialSignInButton extends StatelessWidget {
  final _SocialButtonData data;
  final bool isLoading;

  const _SocialSignInButton({
    required this.data,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 44,
      child: OutlinedButton.icon(
        onPressed: isLoading ? null : data.onPressed,
        icon: _NetworkLogo(
          logoUrl: data.logoUrl,
          fallbackIcon: data.fallbackIcon,
          fallbackColor: data.fallbackColor,
          size: 18,
        ),
        label: Text(data.label),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.5)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          foregroundColor: colorScheme.onSurface,
          textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ),
    );
  }
}

class _NetworkLogo extends StatelessWidget {
  final String logoUrl;
  final IconData fallbackIcon;
  final Color fallbackColor;
  final double size;

  const _NetworkLogo({
    required this.logoUrl,
    required this.fallbackIcon,
    required this.fallbackColor,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Image.network(
      logoUrl,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Icon(
        fallbackIcon,
        size: size,
        color: fallbackColor,
      ),
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return SizedBox(
          width: size,
          height: size,
          child: Center(
            child: SizedBox(
              width: size * 0.7,
              height: size * 0.7,
              child: const CircularProgressIndicator(strokeWidth: 1.8),
            ),
          ),
        );
      },
    );
  }
}

class _SignInTab extends StatelessWidget {
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool isLoading;
  final VoidCallback onLogin;
  final VoidCallback? onForgotPassword;
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithGoogle;
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithApple;
  final Widget? googleSignInButton;
  final Widget Function(BuildContext context, String username, String password)
      buildQuickLoginButton;
  final VoidCallback onSwitchToSignUp;

  const _SignInTab({
    required this.usernameController,
    required this.passwordController,
    required this.isLoading,
    required this.onLogin,
    this.onForgotPassword,
    this.onSignInWithGoogle,
    this.onSignInWithApple,
    this.googleSignInButton,
    required this.buildQuickLoginButton,
    required this.onSwitchToSignUp,
  });

  @override
  Widget build(BuildContext context) {
    final signInButtons = <Widget>[
      if (googleSignInButton != null)
        SizedBox(height: 44, child: googleSignInButton!)
      else if (onSignInWithGoogle != null)
        _SocialSignInButton(
          data: _SocialButtonData(
            label: 'Google',
            logoUrl:
                'https://img.icons8.com/color/96/google-logo.png',
            fallbackIcon: Icons.g_mobiledata,
            fallbackColor: const Color(0xFF4285F4),
            onPressed: () async => await onSignInWithGoogle!(loginOnly: true),
          ),
          isLoading: isLoading,
        ),
      if (onSignInWithApple != null)
        _SocialSignInButton(
          data: _SocialButtonData(
            label: 'Apple',
            logoUrl:
                'https://img.icons8.com/fluency/96/mac-os.png',
            fallbackIcon: Icons.apple,
            fallbackColor: const Color(0xFF8E8E93),
            onPressed: () async => await onSignInWithApple!(loginOnly: true),
          ),
          isLoading: isLoading,
        ),
    ];

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          Text(
            AppLocalizations.of(context)!.authWelcomeBack,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: LoginForm(
                usernameController: usernameController,
                passwordController: passwordController,
                isLoading: isLoading,
                onLogin: onLogin,
                onForgotPassword: onForgotPassword,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child:
                      Divider(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  AppLocalizations.of(context)!.authOrContinueWith,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                ),
              ),
              Expanded(
                  child:
                      Divider(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5))),
            ],
          ),
          const SizedBox(height: 12),
          if (signInButtons.isNotEmpty)
            Row(
              children: [
                for (var index = 0; index < signInButtons.length; index++) ...[
                  Expanded(child: signInButtons[index]),
                  if (index != signInButtons.length - 1) const SizedBox(width: 10),
                ],
              ],
            ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: onSwitchToSignUp,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                AppLocalizations.of(context)!.authDontHaveAccountHeadToSignUp,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
              ),
            ),
          ),
          if (kDebugMode) ...[
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.authDebugQuickLogin,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                buildQuickLoginButton(context, 'seetheworldfromabike@gmail.com', 'qwerty'),
                buildQuickLoginButton(context, 'dewaele.desire@gmail.com', 'Jptolboom23'),
              ],
            ),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _SignUpTab extends StatelessWidget {
  final TextEditingController registerUsernameController;
  final TextEditingController registerEmailController;
  final TextEditingController registerPasswordController;
  final bool isLoading;
  final Future<void> Function() onRegister;
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithGoogle;
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithApple;
  final Widget? googleSignInButton;
  final VoidCallback onSwitchToSignIn;

  const _SignUpTab({
    required this.registerUsernameController,
    required this.registerEmailController,
    required this.registerPasswordController,
    required this.isLoading,
    required this.onRegister,
    this.onSignInWithGoogle,
    this.onSignInWithApple,
    this.googleSignInButton,
    required this.onSwitchToSignIn,
  });

  @override
  Widget build(BuildContext context) {
    final signUpButtons = <Widget>[
      if (googleSignInButton != null)
        SizedBox(height: 44, child: googleSignInButton!)
      else if (onSignInWithGoogle != null)
        _SocialSignInButton(
          data: _SocialButtonData(
            label: 'Google',
            logoUrl:
                'https://img.icons8.com/color/96/google-logo.png',
            fallbackIcon: Icons.g_mobiledata,
            fallbackColor: const Color(0xFF4285F4),
            onPressed: () async => await onSignInWithGoogle!(),
          ),
          isLoading: isLoading,
        ),
      if (onSignInWithApple != null)
        _SocialSignInButton(
          data: _SocialButtonData(
            label: 'Apple',
            logoUrl:
                'https://img.icons8.com/fluency/96/mac-os.png',
            fallbackIcon: Icons.apple,
            fallbackColor: const Color(0xFF8E8E93),
            onPressed: () async => await onSignInWithApple!(),
          ),
          isLoading: isLoading,
        ),
    ];

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          Text(
            AppLocalizations.of(context)!.authCreateAnAccount,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: _buildRegisterForm(context),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child:
                      Divider(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  AppLocalizations.of(context)!.authOrContinueWith,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                ),
              ),
              Expanded(
                  child:
                      Divider(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5))),
            ],
          ),
          const SizedBox(height: 12),
          if (signUpButtons.isNotEmpty)
            Row(
              children: [
                for (var index = 0; index < signUpButtons.length; index++) ...[
                  Expanded(child: signUpButtons[index]),
                  if (index != signUpButtons.length - 1) const SizedBox(width: 10),
                ],
              ],
            ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: onSwitchToSignIn,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                AppLocalizations.of(context)!.authAlreadyHaveAccountHeadToSignIn,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildRegisterForm(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final softBorderSide = BorderSide(
      color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
    );
    final outlineBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: softBorderSide,
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: scheme.primary, width: 2),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: registerUsernameController,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.profileUsernameLabel,
            hintText: AppLocalizations.of(context)!.authChooseUsername,
            border: outlineBorder,
            enabledBorder: outlineBorder,
            focusedBorder: focusedBorder,
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            prefixIcon: Icon(
              Icons.person_outline,
              color: Theme.of(context).colorScheme.primary,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          enabled: !isLoading,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 10),
        TextField(
          controller: registerEmailController,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.authEmailLabel,
            hintText: AppLocalizations.of(context)!.authEnterEmail,
            border: outlineBorder,
            enabledBorder: outlineBorder,
            focusedBorder: focusedBorder,
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            prefixIcon: Icon(
              Icons.email_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          keyboardType: TextInputType.emailAddress,
          enabled: !isLoading,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 10),
        TextField(
          controller: registerPasswordController,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.authPasswordLabel,
            hintText: AppLocalizations.of(context)!.authPasswordCreateHint,
            border: outlineBorder,
            enabledBorder: outlineBorder,
            focusedBorder: focusedBorder,
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            prefixIcon: Icon(
              Icons.lock_outline,
              color: Theme.of(context).colorScheme.primary,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          obscureText: true,
          enabled: !isLoading,
          style: Theme.of(context).textTheme.bodyLarge,
          onSubmitted: (_) => onRegister(),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 42,
          child: ElevatedButton(
            onPressed: isLoading ? null : onRegister,
            style: ElevatedButton.styleFrom(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
            child: isLoading
                ? SizedBox(
                    height: 24,
                    width: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  )
                : Text(
                    AppLocalizations.of(context)!.authCreateAccountButton,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                  ),
          ),
        ),
      ],
    );
  }
}
