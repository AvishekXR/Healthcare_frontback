import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import 'login_screen.dart';
import 'patient_select_screen.dart';

/// Decides what to show based on auth state. Wraps the main app in a
/// `Listener` that resets the idle-timeout watchdog on any pointer event.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (_, __) {
        final authed = AuthService.instance.isAuthenticated;
        return Listener(
          // Any pointer activity resets the idle-logout countdown.
          // Cheap to call — just bumps a Timer.
          onPointerDown: (_) => AuthService.instance.touch(),
          onPointerMove: (_) => AuthService.instance.touch(),
          onPointerSignal: (_) => AuthService.instance.touch(),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: child,
            ),
            child: authed
                ? const PatientSelectScreen(key: ValueKey('app'))
                : const LoginScreen(key: ValueKey('login')),
          ),
        );
      },
    );
  }
}
