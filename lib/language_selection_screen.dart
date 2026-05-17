import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'sawari_localization.dart';

class LanguageSelectionScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  const LanguageSelectionScreen({super.key, required this.userData});

  @override
  State<LanguageSelectionScreen> createState() => _LanguageSelectionScreenState();
}

class _LanguageSelectionScreenState extends State<LanguageSelectionScreen> {
  String _selectedLanguage = 'English';
  bool _isLoading = false;

  final List<Map<String, String>> _languages = [
    {'name': 'English', 'native': 'English', 'code': 'en'},
    {'name': 'Urdu', 'native': 'اردو', 'code': 'ur'},
    {'name': 'Punjabi', 'native': 'پنجابی', 'code': 'pa'},
    {'name': 'Pashto', 'native': 'پښتو', 'code': 'ps'},
    {'name': 'Balochi', 'native': 'بلوچی', 'code': 'bal'},
    {'name': 'Sindhi', 'native': 'سنڌي', 'code': 'sd'},
  ];

  @override
  void initState() {
    super.initState();
    _selectedLanguage = widget.userData['language'] ?? 'English';
  }

  Future<void> _updateLanguage(String langName) async {
    setState(() {
      _selectedLanguage = langName;
      _isLoading = true;
    });

    try {
      final uid = widget.userData['uid'];
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'language': langName,
      });

      // Update the global language notifier so the whole app translates instantly
      languageNotifier.value = langName;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Language preference set to $langName successfully!'),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update language: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Select Language',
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
              itemCount: _languages.length,
              itemBuilder: (context, index) {
                final lang = _languages[index];
                final isSelected = _selectedLanguage.toLowerCase() == lang['name']!.toLowerCase();

                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Material(
                    color: isSelected
                        ? theme.colorScheme.primary.withOpacity(isSelected && !isDark ? 0.08 : 0.15)
                        : (isDark ? Colors.white.withOpacity(0.04) : Colors.white),
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      onTap: () => _updateLanguage(lang['name']!),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: isSelected
                                ? theme.colorScheme.primary
                                : (isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFE2E8F0)),
                            width: isSelected ? 2 : 1.5,
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lang['name']!,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  lang['native']!,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: isSelected 
                                        ? theme.colorScheme.primary.withOpacity(0.8)
                                        : (isDark ? Colors.grey[400] : const Color(0xFF64748B)),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            if (isSelected)
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.check,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              )
                            else
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isDark ? Colors.grey[700]! : Colors.grey.shade300,
                                    width: 2,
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
