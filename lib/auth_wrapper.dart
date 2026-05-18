import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'sawari_localization.dart';
import 'passenger_dashboard.dart';
import 'driver_dashboard.dart';
import 'get_started.dart';
import 'verify_email.dart';

import 'services/call_service.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        // Show loading spinner while resolving auth state
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }

        if (authSnapshot.hasData) {
          final user = authSnapshot.data!;

          // If user is logged in but hasn't verified email
          if (!user.emailVerified) {
            return VerifyEmailScreen(isDriver: false, email: user.email ?? '');
          }

          // User is verified — fetch their Firestore profile
          return StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .snapshots(),
            builder: (context, firestoreSnapshot) {
              if (firestoreSnapshot.hasError) {
                return Scaffold(
                  body: Center(
                    child: Text(
                      'Error loading profile: ${firestoreSnapshot.error}',
                    ),
                  ),
                );
              }

              if (firestoreSnapshot.connectionState ==
                  ConnectionState.waiting) {
                return const _LoadingScreen();
              }

              if (!firestoreSnapshot.hasData ||
                  !firestoreSnapshot.data!.exists) {
                // If data truly doesn't exist in Firestore, show an error instead of infinite loading
                return const Scaffold(
                  body: Center(
                    child: Text(
                      'User profile not found in database. Please sign up again.',
                    ),
                  ),
                );
              }

              final userData =
                  firestoreSnapshot.data!.data() as Map<String, dynamic>;
              
              // Load the user's saved language preference dynamically
              final String userLang = userData['language'] ?? 'English';
              if (languageNotifier.value != userLang) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  languageNotifier.value = userLang;
                });
              }

              // Initialize Zego Calling Service dynamically using Firebase Auth UID
              final String uid = userData['uid'] ?? user.uid;
              final String name = userData['name'] ?? 'User';
              WidgetsBinding.instance.addPostFrameCallback((_) {
                CallService().initializeCallService(uid: uid, name: name);
              });

              final role = userData['role'] ?? 'passenger';

              if (role == 'driver') {
                return DriverDashboard(userData: userData);
              } else {
                return PassengerDashboard(userData: userData);
              }
            },
          );
        }

        // User is not logged in - deinitialize Zego Calling
        WidgetsBinding.instance.addPostFrameCallback((_) {
          CallService().deinitializeCallService();
        });
        return const GetStartedScreen();
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF0F172A)
          : const Color(0xFFF1F5F9),
      body: const Center(child: CircularProgressIndicator()),
    );
  }
}
