import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationSoundsScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  const NotificationSoundsScreen({super.key, required this.userData});

  @override
  State<NotificationSoundsScreen> createState() => _NotificationSoundsScreenState();
}

class _NotificationSoundsScreenState extends State<NotificationSoundsScreen> {
  String _selectedSound = 'Standard Sawari Alert';
  bool _isLoading = false;
  String? _previewingSound; // Tracks which sound is currently "playing" for preview animation

  final List<Map<String, String>> _sounds = [
    {'name': 'Standard Sawari Alert', 'description': 'The classic premium Sawari notification tone.'},
    {'name': 'Soft Chime', 'description': 'A gentle, unobtrusive ring for quiet environments.'},
    {'name': 'High Beep Alert', 'description': 'A crisp, loud sound for busy streets.'},
    {'name': 'Elegant Harp', 'description': 'A relaxing melody ideal for smooth rides.'},
    {'name': 'Dynamic Ring', 'description': 'Modern synthesizer beep alert.'},
    {'name': 'Silent / Vibrate', 'description': 'Device default vibration alert with no sound.'},
  ];

  @override
  void initState() {
    super.initState();
    _selectedSound = widget.userData['notificationSound'] ?? 'Standard Sawari Alert';
  }

  Future<void> _updateSound(String soundName) async {
    setState(() {
      _selectedSound = soundName;
      _isLoading = true;
    });

    try {
      final uid = widget.userData['uid'];
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'notificationSound': soundName,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Notification sound set to $soundName successfully!'),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update sound: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _previewSound(String soundName) {
    if (_previewingSound == soundName) {
      setState(() => _previewingSound = null);
      return;
    }

    setState(() => _previewingSound = soundName);

    // Stop preview after 2 seconds to simulate sound playing
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _previewingSound == soundName) {
        setState(() => _previewingSound = null);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Notification Sounds',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: theme.colorScheme.onSurface, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.all(24),
              itemCount: _sounds.length,
              itemBuilder: (context, index) {
                final sound = _sounds[index];
                final isSelected = _selectedSound == sound['name'];
                final isPreviewing = _previewingSound == sound['name'];

                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Material(
                    color: isSelected
                        ? theme.colorScheme.primary.withOpacity(isSelected && !isDark ? 0.08 : 0.15)
                        : (isDark ? Colors.white.withOpacity(0.04) : Colors.white),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: isSelected
                              ? theme.colorScheme.primary
                              : (isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFE2E8F0)),
                          width: isSelected ? 2 : 1.5,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        onTap: () => _updateSound(sound['name']!),
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? theme.colorScheme.primary.withOpacity(0.1)
                                : (isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            isSelected ? Icons.volume_up_rounded : Icons.volume_down_rounded,
                            color: isSelected ? theme.colorScheme.primary : const Color(0xFF94A3B8),
                            size: 22,
                          ),
                        ),
                        title: Text(
                          sound['name']!,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Text(
                            sound['description']!,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? Colors.grey[400] : const Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Play/Preview Button
                            IconButton(
                              icon: Icon(
                                isPreviewing ? Icons.stop_circle_rounded : Icons.play_circle_outline_rounded,
                                color: isPreviewing ? Colors.redAccent : theme.colorScheme.primary,
                                size: 28,
                              ),
                              onPressed: () => _previewSound(sound['name']!),
                              splashRadius: 24,
                            ),
                            const SizedBox(width: 4),
                            // Radio selector
                            GestureDetector(
                              onTap: () => _updateSound(sound['name']!),
                              child: isSelected
                                  ? Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.primary,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.check,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                    )
                                  : Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: isDark ? Colors.grey[700]! : Colors.grey.shade300,
                                          width: 2,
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
              },
            ),
    );
  }
}
