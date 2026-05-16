import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import 'auth_provider.dart';
import 'validators.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopId = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  final _shopFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _isSignup = false;
  bool _showPassword = false;

  @override
  void dispose() {
    _shopId.dispose();
    _email.dispose();
    _password.dispose();
    _shopFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final controller = ref.read(authControllerProvider.notifier);

    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 24),
                    const Icon(Icons.storefront_rounded,
                        size: 60, color: AppColors.shopGreen),
                    const SizedBox(height: 12),
                    const Text(
                      'SSMCS',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isSignup
                          ? 'Register Your Shop'
                          : 'Signin to Shop or Login',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textGrey),
                    ),
                    const SizedBox(height: 20),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            children: [
                              TextFormField(
                                controller: _shopId,
                                focusNode: _shopFocus,
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  labelText: 'Shop ID',
                                  hintText:
                                      'Enter shop code (required for staff)',
                                  prefixIcon: Icon(Icons.store_outlined),
                                ),
                                validator: (value) {
                                  final isRequired = _isSignup ||
                                      (!_isSignup &&
                                          !_email.text.contains('@'));
                                  return AuthValidators.validateShopId(value,
                                      isRequired: isRequired);
                                },
                                onFieldSubmitted: (_) =>
                                    _emailFocus.requestFocus(),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _email,
                                focusNode: _emailFocus,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                decoration: InputDecoration(
                                  labelText: _isSignup
                                      ? 'Shop Email Address'
                                      : 'Email or Phone',
                                  hintText: 'email@example.com or phone',
                                  prefixIcon: const Icon(Icons.email_outlined),
                                ),
                                validator: (value) =>
                                    AuthValidators.validateEmailOrPhone(value),
                                onFieldSubmitted: (_) =>
                                    _passwordFocus.requestFocus(),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _password,
                                focusNode: _passwordFocus,
                                obscureText: !_showPassword,
                                textInputAction: TextInputAction.done,
                                decoration: InputDecoration(
                                  labelText: 'Password',
                                  hintText: 'Enter password',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    tooltip: _showPassword
                                        ? 'Hide password'
                                        : 'Show password',
                                    onPressed: () => setState(
                                        () => _showPassword = !_showPassword),
                                    icon: Icon(_showPassword
                                        ? Icons.visibility_off
                                        : Icons.visibility),
                                  ),
                                ),
                                validator: (value) =>
                                    AuthValidators.validatePassword(value,
                                        isSignup: _isSignup),
                                onChanged: (_) {
                                  if (_isSignup) setState(() {});
                                },
                                onFieldSubmitted: (_) =>
                                    _handleAction(controller),
                              ),
                              if (_isSignup && _password.text.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.shade50,
                                    border: Border.all(
                                        color: Colors.orange.shade200),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Password Requirements:',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 12),
                                      ),
                                      const SizedBox(height: 8),
                                      ...AuthValidators
                                              .getPasswordStrengthFeedback(
                                                  _password.text)
                                          .map(
                                        (requirement) => Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 2),
                                          child: Text(
                                            requirement,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.textGrey),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: FilledButton(
                                  onPressed: auth.isLoading
                                      ? null
                                      : () => _handleAction(controller),
                                  child: auth.isLoading
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white),
                                        )
                                      : Text(_isSignup
                                          ? 'Register Shop'
                                          : 'Sign in'),
                                ),
                              ),
                              if (auth.error != null) ...[
                                const SizedBox(height: 12),
                                Text(
                                  auth.error!,
                                  style: const TextStyle(
                                      color: AppColors.alertRed,
                                      fontWeight: FontWeight.w600),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: auth.isLoading
                                    ? null
                                    : () => setState(() {
                                          _isSignup = !_isSignup;
                                        }),
                                child: Text(_isSignup
                                    ? 'Already have an account? Sign in'
                                    : 'Register a new shop'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleAction(AuthController controller) async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final identifier = _email.text.trim();
    final shopId = _shopId.text.trim();
    final password = _password.text;

    if (_isSignup) {
      await controller.signUp(
        identifier: identifier,
        password: password,
        shopId: shopId,
        isShopAdmin: true,
        role: AppRole.owner,
      );
    } else {
      final isEmail = identifier.contains('@');
      await controller.signIn(
        phone: identifier,
        shopId: shopId.isEmpty ? null : shopId,
        password: password,
        loginType: isEmail
            ? 'shop'
            : 'user', // Changed 'admin' to 'shop' to match backend
      );
    }
  }
}
