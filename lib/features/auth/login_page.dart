import 'package:flutter/material.dart';
import 'screen/qr_onboarding_page.dart';

/// Login page now redirects to QR onboarding.
/// Kept for backward compatibility with imports.
class LoginPage extends StatelessWidget {
  const LoginPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return const QrOnboardingPage();
  }
}
