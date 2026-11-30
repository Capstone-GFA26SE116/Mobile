import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../../home/screens/main_shell_screen.dart';
import '../../onboarding/screens/onboarding_screen.dart';
import 'login_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final StorageService _storageService = StorageService();
  final ApiClient _apiClient = ApiClient();

  Widget? _targetScreen;

  @override
  void initState() {
    super.initState();
    _checkAuthState();
  }

  Future<void> _checkAuthState() async {
    // 1. Check if token is stored in secure local storage
    final token = await _storageService.getAccessToken();

    if (token == null || token.isEmpty) {
      if (mounted) {
        setState(() {
          _targetScreen = const LoginScreen();
        });
      }
      return;
    }

    if (token.startsWith('demo_')) {
      if (mounted) setState(() => _targetScreen = const MainShellScreen());
      return;
    }

    // 2. Verify token validity and onboarding status via /api/me
    try {
      final response = await _apiClient.dio.get(ApiEndpoints.me);
      if (response.statusCode == 200 && response.data != null) {
        final isOnboardingCompleted =
            response.data['onboardingCompleted'] as bool? ?? false;

        if (mounted) {
          setState(() {
            _targetScreen =
                isOnboardingCompleted || response.data['role'] == 'Admin'
                ? const MainShellScreen()
                : const OnboardingScreen();
          });
        }
        return;
      }
    } on DioException catch (e) {
      // ApiClient already renewed the session on the first 401. A 401 here means the refresh
      // token was refused (or the retry was refused too) -> clear tokens and route to Login.
      // A timeout while renewing is not a 401: the session is kept for the next start.
      if (e.response?.statusCode == 401) {
        await _storageService.clearTokens();
        if (mounted) {
          setState(() {
            _targetScreen = const LoginScreen();
          });
        }
        return;
      }
    } catch (_) {
      // Allow a retry when the server is temporarily unavailable.
    }
    if (mounted)
      setState(
        () => _targetScreen = Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () {
                setState(() => _targetScreen = null);
                _checkAuthState();
              },
              child: const Text('Could not load your profile. Retry'),
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    if (_targetScreen != null) {
      return _targetScreen!;
    }

    // Splash screen while validating session
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: const Text(
                'M',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 28,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'METANOIA',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Cognitive Scheduling Engine',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 36),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
