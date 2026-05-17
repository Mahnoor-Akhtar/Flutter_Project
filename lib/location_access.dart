import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'role_selection.dart';

class LocationAccessScreen extends StatelessWidget {
  const LocationAccessScreen({super.key});

  static bool _isRequesting = false;

  Future<void> _handleAllowLocation(BuildContext context) async {
    if (_isRequesting) return;
    _isRequesting = true;

    try {
      // 1. Check if location service is enabled
      bool serviceEnabled = await Permission.location.serviceStatus.isEnabled;
      if (!serviceEnabled) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please turn on your device Location (GPS) first.'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
        return;
      }

      // 2. Request permission
      PermissionStatus status = await Permission.location.request();

      if (status.isGranted) {
        if (context.mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const RoleSelectionScreen()),
          );
        }
      } else if (status.isDenied) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Location access is required to find nearby drivers.'),
            ),
          );
        }
      } else if (status.isPermanentlyDenied) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please enable location in App Settings.'),
            ),
          );
        }
        openAppSettings();
      }
    } catch (e) {
      debugPrint("Location permission request error: $e");
    } finally {
      _isRequesting = false;
    }
  }

  void _handleSkipLocation(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const RoleSelectionScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE2E8F0), Color(0xFFF8FAFC)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Glassmorphism Card
                ClipRRect(
                  borderRadius: BorderRadius.circular(40),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16.0, sigmaY: 16.0),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(32, 48, 32, 48),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(40),
                        border: Border.all(color: Colors.white.withOpacity(0.5)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 30,
                            offset: const Offset(0, 15),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          // Icon Container
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2B63B6).withOpacity(0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.location_on_rounded,
                              size: 64,
                              color: Color(0xFF2B63B6),
                            ),
                          ),
                          const SizedBox(height: 32),
                          const Text(
                            'Allow Location',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'To provide a seamless experience, we need access to your location for finding nearby drivers.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 15,
                              color: Color(0xFF64748B),
                              height: 1.6,
                            ),
                          ),
                          const SizedBox(height: 48),

                          // Primary Button
                          _buildButton(
                            context: context,
                            text: 'Grant Access',
                            onTap: () => _handleAllowLocation(context),
                            isPrimary: true,
                          ),
                          const SizedBox(height: 16),

                          // Secondary Button
                          _buildButton(
                            context: context,
                            text: 'Skip for Now',
                            onTap: () => _handleSkipLocation(context),
                            isPrimary: false,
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
    );
  }

  Widget _buildButton({
    required BuildContext context,
    required String text,
    required VoidCallback onTap,
    required bool isPrimary,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: isPrimary ? theme.colorScheme.primary : Colors.transparent,
          elevation: isPrimary ? 2 : 0,
          shadowColor: isPrimary ? theme.colorScheme.primary.withOpacity(0.4) : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: isPrimary ? BorderSide.none : BorderSide(color: isDark ? Colors.grey[700]! : const Color(0xFFCBD5E1), width: 1.5),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isPrimary ? Colors.white : (isDark ? Colors.grey[300] : const Color(0xFF64748B)),
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}