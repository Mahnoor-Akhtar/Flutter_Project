import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatefulWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  final List<Map<String, String>> _policies = [
    {
      'title': '1. Data Collection & Usage',
      'content': 'We collect information you provide directly to us when creating or modifying your account, requesting ride services, contacting customer support, or otherwise communicating with us. This info includes Name, Email, Phone, Profile Picture, and Payment Details.'
    },
    {
      'title': '2. Location Information & Tracking',
      'content': 'To facilitate rides and provide accurate real-time mapping services, Sawari collects your device location in the foreground and, under specific settings, in the background. Background tracking ensures safety and route updates even when the app is minimized.'
    },
    {
      'title': '3. Sharing of Information',
      'content': 'We share necessary details with drivers to allow them to locate you, navigate the routes, and complete your rides safely. We do not sell or lease your personal information to third-party marketing companies under any circumstances.'
    },
    {
      'title': '4. Security and Payments',
      'content': 'Sawari employs state-of-the-art encryption methods (SSL/TLS protocols) to safeguard your financial details, wallet deposits, and transactions. We partner with secure payment gateways to process premium card payments and payouts safely.'
    },
    {
      'title': '5. Your Control & Rights',
      'content': 'You have full rights to request correction of inaccurate data, access your user files, block background location tracking via settings, or delete your account completely by reaching out to our support channel.'
    },
    {
      'title': '6. Updates to the Policy',
      'content': 'We may update this Privacy Policy from time to time. If we make significant changes to the way we treat your personal information, we will notify you through the app interface or other standard notification methods.'
    },
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final filteredPolicies = _policies.where((p) {
      final query = _searchQuery.toLowerCase();
      return p['title']!.toLowerCase().contains(query) || p['content']!.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Privacy Policy',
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
      body: Column(
        children: [
          // Elegant search bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val),
              style: TextStyle(color: theme.colorScheme.onSurface, fontWeight: FontWeight.w600, fontSize: 14),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search, color: Color(0xFF94A3B8)),
                hintText: 'Search policy rules...',
                hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.normal),
                filled: true,
                fillColor: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFE2E8F0), width: 1.5),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: theme.colorScheme.primary, width: 2),
                ),
              ),
            ),
          ),
          
          Expanded(
            child: filteredPolicies.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.policy_outlined, color: Colors.grey[400], size: 56),
                        const SizedBox(height: 16),
                        Text(
                          'No matching policies found',
                          style: TextStyle(
                            color: isDark ? Colors.grey[400] : const Color(0xFF64748B),
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    itemCount: filteredPolicies.length,
                    itemBuilder: (context, index) {
                      final item = filteredPolicies[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFE2E8F0),
                              width: 1.5,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item['title']!,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                item['content']!,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark ? Colors.grey[300] : const Color(0xFF475569),
                                  height: 1.6,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
