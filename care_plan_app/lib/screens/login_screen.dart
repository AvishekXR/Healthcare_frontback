import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';

const _brand = Color(0xFF0F766E);
const _brandDark = Color(0xFF115E59);
const _accent = Color(0xFF7C3AED);
const _ink = Color(0xFF0F172A);
const _sub = Color(0xFF64748B);
const _line = Color(0xFFE2E8F0);
const _surface = Color(0xFFF8FAFC);
const _danger = Color(0xFFDC2626);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false;
  bool _agreed = true;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_agreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You must accept the privacy and HIPAA notice.'),
        ),
      );
      return;
    }
    final ok = await AuthService.instance.signIn(
      username: _username.text.trim(),
      password: _password.text,
    );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              AuthService.instance.lastError ?? 'Sign-in failed. Try again.'),
          backgroundColor: _danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: LayoutBuilder(builder: (ctx, c) {
        final wide = c.maxWidth >= 960;
        return SafeArea(
          child: wide
              ? Row(
                  children: [
                    const Expanded(flex: 6, child: _BrandPanel()),
                    Expanded(flex: 5, child: _formPanel(context)),
                  ],
                )
              : _formPanel(context),
        );
      }),
    );
  }

  Widget _formPanel(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (_, __) {
        final svc = AuthService.instance;
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _MobileLogo(),
                    const SizedBox(height: 18),
                    const Text('Welcome back',
                        style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                            letterSpacing: -0.5,
                            height: 1.1)),
                    const SizedBox(height: 6),
                    const Text(
                      'Sign in to access patient records. Every session is encrypted, audited, and auto-terminated after 15 minutes of inactivity.',
                      style: TextStyle(
                          fontSize: 13, color: _sub, height: 1.5),
                    ),
                    const SizedBox(height: 26),
                    _label('Username'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _username,
                      keyboardType: TextInputType.text,
                      autofillHints: const [AutofillHints.username],
                      textInputAction: TextInputAction.next,
                      enabled: !svc.signingIn,
                      decoration: _inputDecoration(
                        hint: 'your username',
                        icon: Icons.person_outline_rounded,
                      ),
                      validator: (v) {
                        final s = v?.trim() ?? '';
                        if (s.isEmpty) return 'Username is required';
                        if (s.length < 2) return 'Username is too short';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    _label('Password'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _password,
                      obscureText: !_showPassword,
                      autofillHints: const [AutofillHints.password],
                      enabled: !svc.signingIn,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: _inputDecoration(
                        hint: 'Enter your password',
                        icon: Icons.lock_outline_rounded,
                        suffix: IconButton(
                          tooltip:
                              _showPassword ? 'Hide password' : 'Show password',
                          icon: Icon(
                            _showPassword
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                            size: 18,
                            color: _sub,
                          ),
                          onPressed: () =>
                              setState(() => _showPassword = !_showPassword),
                        ),
                      ),
                      validator: (v) =>
                          (v == null || v.isEmpty) ? 'Password is required' : null,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Checkbox(
                          value: _agreed,
                          onChanged: svc.signingIn
                              ? null
                              : (v) => setState(() => _agreed = v ?? false),
                          activeColor: _brand,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: svc.signingIn
                                ? null
                                : () => setState(() => _agreed = !_agreed),
                            child: const Text(
                              'I acknowledge that this system contains protected health information (PHI) governed by HIPAA. Access is logged.',
                              style: TextStyle(
                                  fontSize: 11.5, color: _sub, height: 1.4),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Contact your administrator to reset your password.')),
                            );
                          },
                          child: const Text('Forgot?',
                              style: TextStyle(
                                  color: _brand,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _SignInButton(busy: svc.signingIn, onPressed: _submit),
                    const SizedBox(height: 16),
                    if (svc.demoCredentials.isNotEmpty)
                      _DemoCredentialsCard(
                        creds: svc.demoCredentials,
                        onTap: (username, password) {
                          _username.text = username;
                          _password.text = password;
                          setState(() {});
                        },
                      ),
                    const SizedBox(height: 22),
                    _ComplianceFooter(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _label(String text) => Text(
        text,
        style: const TextStyle(
            fontSize: 12, color: _ink, fontWeight: FontWeight.w700),
      );

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _sub, fontSize: 13.5),
      prefixIcon: Icon(icon, size: 18, color: _sub),
      suffixIcon: suffix,
      isDense: true,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      filled: true,
      fillColor: _surface,
      enabledBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: _line),
        borderRadius: BorderRadius.circular(12),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: _brand, width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      errorBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: _danger),
        borderRadius: BorderRadius.circular(12),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: _danger),
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }
}

/* =================================================================
   LEFT BRAND PANEL
   ================================================================= */

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_brand, _brandDark, Color(0xFF0B3B3A)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -120,
            top: -120,
            child: Container(
              width: 380,
              height: 380,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Positioned(
            left: -80,
            bottom: -80,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3)),
                      ),
                      child: const Icon(Icons.medical_services_rounded,
                          color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 14),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('CarePlan Automation',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3)),
                        Text('Samni Labs · HIPAA-compliant intake',
                            style: TextStyle(
                                color: Colors.white70, fontSize: 11.5)),
                      ],
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.shield_moon_rounded,
                          color: Colors.white, size: 12),
                      SizedBox(width: 6),
                      Text('PROTECTED HEALTH INFORMATION',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2)),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Care plans,\nbuilt in minutes.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                    height: 1.05,
                    letterSpacing: -1.0,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Voice intake, document upload, and Negotiated Care Plan generation — every byte encrypted under your KMS key, every action audited.',
                  style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      height: 1.55),
                ),
                const SizedBox(height: 28),
                const _BrandFeatureRow(
                    icon: Icons.lock_rounded,
                    title: 'AES-256 + KMS at rest',
                    subtitle: 'Server-Side Encryption with customer key.'),
                const SizedBox(height: 14),
                const _BrandFeatureRow(
                    icon: Icons.policy_rounded,
                    title: 'HIPAA · BAA signed',
                    subtitle:
                        'Auto session timeout · CloudTrail audit · least-privilege IAM.'),
                const SizedBox(height: 14),
                const _BrandFeatureRow(
                    icon: Icons.auto_awesome_rounded,
                    title: 'Amazon Transcribe Medical',
                    subtitle:
                        'Medical-specialty speech-to-text + LLM template fill.'),
                const Spacer(),
                Row(
                  children: const [
                    _DotIndicator(active: true),
                    SizedBox(width: 6),
                    _DotIndicator(active: false),
                    SizedBox(width: 6),
                    _DotIndicator(active: false),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  '© ${DateTime.now().year} Samni Labs · v1.0.0',
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandFeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _BrandFeatureRow(
      {required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 11.5, height: 1.45)),
            ],
          ),
        ),
      ],
    );
  }
}

class _DotIndicator extends StatelessWidget {
  final bool active;
  const _DotIndicator({required this.active});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: active ? 24 : 6,
      height: 6,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: active ? 1 : 0.4),
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}

/* =================================================================
   MOBILE LOGO (used when split layout collapses)
   ================================================================= */

class _MobileLogo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 960;
    if (wide) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [_brand, _brandDark]),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.medical_services_rounded,
                color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('CarePlan',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _ink)),
              Text('HIPAA-compliant intake',
                  style: TextStyle(fontSize: 11.5, color: _sub)),
            ],
          ),
        ],
      ),
    );
  }
}

/* =================================================================
   SIGN IN BUTTON
   ================================================================= */

class _SignInButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onPressed;
  const _SignInButton({required this.busy, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ElevatedButton(
        onPressed: busy ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: _brand,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
          disabledBackgroundColor: _brand.withValues(alpha: 0.4),
          disabledForegroundColor: Colors.white,
        ),
        child: busy
            ? const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  ),
                  SizedBox(width: 12),
                  Text('Signing in…',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700)),
                ],
              )
            : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Sign in',
                      style: TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w800)),
                  SizedBox(width: 8),
                  Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
      ),
    );
  }
}

/* =================================================================
   DEMO CREDENTIALS CARD (only visible in stub mode)
   ================================================================= */

class _DemoCredentialsCard extends StatelessWidget {
  final List<({String username, String password, String fullName, String role})>
      creds;
  final void Function(String username, String password) onTap;
  const _DemoCredentialsCard({required this.creds, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _accent.withValues(alpha: 0.06),
        border: Border.all(color: _accent.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.science_outlined, size: 14, color: _accent),
              SizedBox(width: 6),
              Text('DEV / DEMO CREDENTIALS',
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: _accent)),
              Spacer(),
              Text('stub mode',
                  style: TextStyle(fontSize: 10, color: _sub)),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Backend auth Lambda not yet wired. Tap a row to autofill, then Sign in. Remove this card before production.',
            style: TextStyle(fontSize: 11, color: _sub, height: 1.4),
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < creds.length; i++) ...[
            _DemoRow(
              cred: creds[i],
              onTap: () => onTap(creds[i].username, creds[i].password),
            ),
            if (i != creds.length - 1) const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}

class _DemoRow extends StatelessWidget {
  final ({String username, String password, String fullName, String role}) cred;
  final VoidCallback onTap;
  const _DemoRow({required this.cred, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _line),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(cred.username,
                          style: const TextStyle(
                              fontSize: 12,
                              color: _ink,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _brand.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(cred.role,
                            style: const TextStyle(
                                fontSize: 9.5,
                                color: _brand,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(cred.password,
                      style: const TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: _sub)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Copy password',
              icon: const Icon(Icons.copy_all_rounded,
                  size: 14, color: _sub),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: cred.password));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    duration: Duration(seconds: 1),
                    content: Text('Password copied'),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/* =================================================================
   COMPLIANCE FOOTER
   ================================================================= */

class _ComplianceFooter extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: const [
            _Pill(icon: Icons.shield_moon_rounded, label: 'HIPAA'),
            _Pill(icon: Icons.lock_rounded, label: 'TLS 1.2+'),
            _Pill(icon: Icons.timer_outlined, label: '15-min idle logout'),
            _Pill(icon: Icons.policy_rounded, label: 'Audit logged'),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Unauthorized access to PHI is prohibited and may carry civil and criminal penalties under HIPAA §1320d-6.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 10.5, color: _sub.withValues(alpha: 0.85), height: 1.5),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Pill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: _surface,
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: _brand),
          const SizedBox(width: 5),
          Text(label,
              style: const TextStyle(
                  fontSize: 11,
                  color: _ink,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
