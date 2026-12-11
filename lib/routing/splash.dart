/// Held while the cold-start session restore runs.
///
/// It exists so the app does not flash a login screen at somebody who is
/// already signed in — `/api/auth/me` takes a round trip, and redirecting
/// before it answers would make every launch look like a sign-out.
///
/// Drawn in the sign-in family's look (the same dark gradient and violet glow), so the
/// hand-off to the sign-in screen reads as one surface rather than a white
/// flash between two blue ones.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/theme/tokens.dart';
import '../features/jobseeker/authentication/auth_backdrop.dart';
import '../features/jobseeker/authentication/auth_controller.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authControllerProvider.notifier).restore();
    });
  }

  @override
  Widget build(BuildContext context) {
    // The site name is a server setting, so it is read rather than hardcoded.
    final name = ref.watch(brandingProvider).valueOrNull?.name ?? 'JobsFlood';

    return Scaffold(
      backgroundColor: AuthColors.navy,
      body: Stack(
        children: [
          const Positioned.fill(child: AuthBackdrop()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Sp.x5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AuthLogoBadge(name: name, height: 34),
                    const SizedBox(height: Sp.x5),
                    const Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: 'AI reads your CV.\n'),
                          TextSpan(
                            text: 'Jobs find you.',
                            style: TextStyle(color: AuthColors.mint),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: Fonts.display,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: Sp.x6),
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        valueColor: AlwaysStoppedAnimation(AuthColors.mint),
                        semanticsLabel: 'Loading',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
