import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart'; 
import 'firebase_options.dart'; 
import 'package:firebase_auth/firebase_auth.dart';
import 'splash.dart';
import 'auth_wrapper.dart';
import 'get_started.dart';

// Change main() to be an asynchronous function
void main() async {
  // Ensure Flutter bindings are initialized before calling async methods
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase right here!
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Set global transparent status bar
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
    ),
  );

  // Lock orientation to portrait
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]).then((_) {
    runApp(const MyApp());
  });
}

// ... rest of your main.dart remains exactly the same ...
// Global notifier for theme switching
final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.light);

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, ThemeMode currentMode, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Sawari',
          themeMode: currentMode,
          theme: _buildLightTheme(),
          darkTheme: _buildDarkTheme(),
          home: const SplashScreen(),
          routes: {
            '/home': (context) => const AuthWrapper(),
            '/get_started': (context) {
              // Sign out any existing session so user always starts fresh
              FirebaseAuth.instance.signOut();
              return const GetStartedScreen();
            },
          },
        );
      },
    );
  }

  ThemeData _buildLightTheme() {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF0F265C), // Brand Deep Blue
        primary: const Color(0xFF2B5DA6),
        secondary: const Color(0xFFD4AF37), // Brand Gold
        brightness: Brightness.light,
      ),
      // Soft slate background matching your newly polished tabs
      scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: Color(0xFF0F172A),
        elevation: 0,
        centerTitle: true,
      ),
      // Standardize button shapes across the app
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  ThemeData _buildDarkTheme() {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF2B5DA6),
        primary: const Color(0xFF3B82F6), // Lighter blue for dark mode visibility
        secondary: const Color(0xFFD4AF37),
        brightness: Brightness.dark,
        surface: const Color(0xFF1E293B),
      ),
      // Deep slate background matching your newly polished tabs
      scaffoldBackgroundColor: const Color(0xFF0F172A),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      // Standardize button shapes across the app
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}

// Global Base64 / Network Profile Image Resolver
ImageProvider getProfileImageProvider(String? photoUrl, {bool isDriver = false}) {
  if (photoUrl == null || photoUrl.isEmpty) {
    return AssetImage(isDriver ? 'lib/assets/images/driver.png' : 'lib/assets/images/passenger.png');
  }
  if (photoUrl.startsWith('http') || photoUrl.startsWith('https')) {
    return NetworkImage(photoUrl);
  }
  try {
    return MemoryImage(base64Decode(photoUrl));
  } catch (e) {
    debugPrint("Failed to decode profile image base64: $e");
    return AssetImage(isDriver ? 'lib/assets/images/driver.png' : 'lib/assets/images/passenger.png');
  }
}