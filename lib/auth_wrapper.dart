import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'passenger_dashboard.dart';
import 'driver_dashboard.dart';
import 'get_started.dart';
import 'verify_email.dart';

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
            return VerifyEmailScreen(
              isDriver: false,
              email: user.email ?? '',
            );
          }

          // User is verified — fetch their Firestore profile
          return StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .snapshots(),
            builder: (context, firestoreSnapshot) {
              if (firestoreSnapshot.connectionState == ConnectionState.waiting) {
                return const _LoadingScreen();
              }

              if (!firestoreSnapshot.hasData || !firestoreSnapshot.data!.exists) {
                // Data not yet in Firestore — show loading briefly
                return const _LoadingScreen();
              }

              final userData = firestoreSnapshot.data!.data() as Map<String, dynamic>;
              final role = userData['role'] ?? 'passenger';

              if (role == 'driver') {
                return DriverDashboard(userData: userData);
              } else {
                return PassengerDashboard(userData: userData);
              }
            },
          );
        }

        // User is not logged in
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
      backgroundColor:
          isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
      body: const Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
