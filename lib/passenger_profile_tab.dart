import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'sawari_localization.dart';
import 'package:image_picker/image_picker.dart';

import 'main.dart';
import 'get_started.dart';
import 'personal_info_screen.dart';
import 'password_security_screen.dart';
import 'language_selection_screen.dart';
import 'notification_sounds_screen.dart';
import 'privacy_policy_screen.dart';
import 'about_sawari_screen.dart';

class PassengerProfileTab extends StatefulWidget {
  final Map<String, dynamic> userData;

  const PassengerProfileTab({super.key, required this.userData});

  @override
  State<PassengerProfileTab> createState() => _PassengerProfileTabState();
}

class _PassengerProfileTabState extends State<PassengerProfileTab> {
  bool _isUploading = false;
  bool _isPickerActive = false;

  Future<void> _pickAndUploadImage(String uid) async {
    if (_isPickerActive) return;
    _isPickerActive = true;

    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 50);

      _isPickerActive = false;
      if (pickedFile == null) return;

      setState(() => _isUploading = true);

      final file = File(pickedFile.path);
      
      // Convert to Base64 string as requested
      final bytes = await file.readAsBytes();
      final newBase64 = base64Encode(bytes);

      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'image': newBase64,
        'photoUrl': newBase64,
      }, SetOptions(merge: true));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile image updated successfully!'),
            backgroundColor: Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      _isPickerActive = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update image: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ValueListenableBuilder<String>(
      valueListenable: languageNotifier,
      builder: (context, currentLang, _) {
        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance.collection('users').doc(widget.userData['uid']).snapshots(),
          builder: (context, snapshot) {
            final userDataMap = snapshot.data?.data() as Map<String, dynamic>? ?? widget.userData;

            final selectedLanguage = userDataMap['language'] ?? 'English';
            final selectedSound = userDataMap['notificationSound'] ?? 'Standard Sawari Alert';

            return Scaffold(
              backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
              body: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
              children: [
                _buildHeader(context, userDataMap),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20.0,
                    vertical: 24.0,
                  ),
                  child: Column(
                    children: [
                      _buildStatsRow(context, userDataMap),
                      const SizedBox(height: 32),
                      _buildSectionTitle(context, tr('account_settings')),
                      _buildProfileMenuItem(
                        context,
                        Icons.person_outline,
                        tr('personal_info'),
                        'Name, Email, Phone',
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PersonalInfoScreen(userData: userDataMap),
                          ),
                        ),
                      ),
                      _buildProfileMenuItem(
                        context,
                        Icons.lock_outline,
                        tr('password_security'),
                        'Manage your password',
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const PasswordSecurityScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      _buildSectionTitle(context, tr('preferences')),
                      _buildProfileMenuItem(
                        context,
                        Icons.language_outlined,
                        tr('language'),
                        selectedLanguage,
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => LanguageSelectionScreen(userData: userDataMap),
                          ),
                        ),
                      ),
                      _buildProfileMenuItem(
                        context,
                        Icons.notifications_none_outlined,
                        tr('notifications'),
                        selectedSound,
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => NotificationSoundsScreen(userData: userDataMap),
                          ),
                        ),
                      ),
                      // Theme Toggle
                      ValueListenableBuilder<ThemeMode>(
                        valueListenable: themeNotifier,
                        builder: (context, currentMode, _) {
                          final isDarkNow = currentMode == ThemeMode.dark;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Material(
                              color: isDarkNow
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => themeNotifier.value = isDarkNow
                                    ? ThemeMode.light
                                    : ThemeMode.dark,
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 4,
                                  ),
                                  leading: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: isDarkNow
                                          ? Colors.white.withValues(alpha: 0.05)
                                          : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      isDarkNow
                                          ? Icons.dark_mode_outlined
                                          : Icons.light_mode_outlined,
                                      color: theme.colorScheme.primary,
                                      size: 22,
                                    ),
                                  ),
                                  title: Text(
                                    'Appearance',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                  subtitle: Text(
                                    isDarkNow ? 'Dark Mode' : 'Light Mode',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: isDarkNow
                                          ? Colors.grey[500]
                                          : const Color(0xFF94A3B8),
                                    ),
                                  ),
                                  trailing: Switch(
                                    value: isDarkNow,
                                    activeThumbColor: theme.colorScheme.primary,
                                    onChanged: (val) => themeNotifier.value = val
                                        ? ThemeMode.dark
                                        : ThemeMode.light,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 32),
                      _buildSectionTitle(context, tr('support_legal')),
                      _buildProfileMenuItem(
                        context,
                        Icons.description_outlined,
                        tr('privacy_policy'),
                        'Data usage and rights',
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const PrivacyPolicyScreen(),
                          ),
                        ),
                      ),
                      _buildProfileMenuItem(
                        context,
                        Icons.info_outline,
                        tr('about_sawari'),
                        'Version 1.0.0',
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AboutSawariScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 40),
                      // Log Out
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await FirebaseAuth.instance.signOut();
                            if (context.mounted) {
                              Navigator.pushAndRemoveUntil(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const GetStartedScreen(),
                                ),
                                (route) => false,
                              );
                            }
                          },
                          icon: const Icon(
                            Icons.logout,
                            color: Colors.redAccent,
                            size: 22,
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            side: BorderSide(
                              color: Colors.redAccent.withValues(alpha: 0.5),
                              width: 1.5,
                            ),
                            backgroundColor: Colors.redAccent.withValues(
                              alpha: 0.05,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          label: Text(
                            tr('log_out'),
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }
    );
      },
    );
  }

  Widget _buildHeader(BuildContext context, Map<String, dynamic> data) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final topPadding = MediaQuery.of(context).padding.top;

    final name = data['name'] ?? 'Passenger';
    final email = data['email'] ?? '';
    final photoUrl = data['photoUrl'] as String?;
    final uid = data['uid'] ?? '';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            theme.colorScheme.primary,
            isDark
                ? theme.colorScheme.primary.withValues(alpha: 0.6)
                : theme.colorScheme.primaryContainer,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(40),
          bottomRight: Radius.circular(40),
        ),
      ),
      padding: EdgeInsets.only(
        top: topPadding + 32,
        bottom: 40,
        left: 24,
        right: 24,
      ),
      child: Column(
        children: [
          Stack(
            children: [
              GestureDetector(
                onTap: _isUploading ? null : () => _pickAndUploadImage(uid),
                child: Container(
                  width: 116,
                  height: 116,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.8),
                      width: 4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.4 : 0.15,
                        ),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                    image: DecorationImage(
                      image: getProfileImageProvider(photoUrl),
                      fit: BoxFit.cover,
                    ),
                  ),
                  child: _isUploading
                      ? Container(
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.5),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: CircularProgressIndicator(color: Colors.white),
                          ),
                        )
                      : null,
                ),
              ),
              if (!_isUploading)
                Positioned(
                  bottom: 0,
                  right: 4,
                  child: GestureDetector(
                    onTap: () => _pickAndUploadImage(uid),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD4AF37),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(Icons.edit, color: Colors.white, size: 16),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Color(0xFFD4AF37),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, color: Colors.white, size: 14),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            email,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow(BuildContext context, Map<String, dynamic> data) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final totalRides = data['totalRides']?.toString() ?? '0';
    final rating = data['rating'] is num 
        ? (data['rating'] as num).toStringAsFixed(1) 
        : '—';
    final memberStatus = data['memberStatus'] ?? 'New';

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildStatItem(context, 'Total Rides', totalRides),
          _buildDivider(context),
          _buildStatItem(context, 'Rating', rating),
          _buildDivider(context),
          _buildStatItem(context, 'Member', memberStatus),
        ],
      ),
    );
  }

  Widget _buildStatItem(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.grey[400] : const Color(0xFF64748B),
          ),
        ),
      ],
    );
  }

  Widget _buildDivider(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 1,
      height: 36,
      color: isDark
          ? Colors.white.withValues(alpha: 0.1)
          : const Color(0xFFE2E8F0),
    );
  }

  Widget _buildSectionTitle(BuildContext context, String title) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.grey[500] : const Color(0xFF94A3B8),
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }

  Widget _buildProfileMenuItem(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 4,
            ),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: theme.colorScheme.primary, size: 22),
            ),
            title: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: theme.colorScheme.onSurface,
              ),
            ),
            subtitle: Text(
              subtitle,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.grey[500] : const Color(0xFF94A3B8),
              ),
            ),
            trailing: Icon(
              Icons.chevron_right,
              color: isDark ? Colors.grey[600] : const Color(0xFFCBD5E1),
            ),
          ),
        ),
      ),
    );
  }
}
