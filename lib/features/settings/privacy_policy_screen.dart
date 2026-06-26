import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          context.tr('privacy_policy'), 
          style: TextStyle(
            fontWeight: FontWeight.w900, 
            color: isDark ? Colors.white : const Color(0xFF0F172A)
          )
        ),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        iconTheme: IconThemeData(color: isDark ? Colors.white : const Color(0xFF0F172A)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('privacy_title'), 
              style: TextStyle(
                fontSize: 22, 
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black
              )
            ),
            const SizedBox(height: 8),
            Text('${context.tr('last_updated')}: May 2026', style: TextStyle(color: isDark ? Colors.white38 : Colors.grey, fontSize: 12)),
            const SizedBox(height: 32),
            _buildSection(context.tr('section_data'), context.tr('content_data'), isDark),
            _buildSection(context.tr('section_usage'), context.tr('content_usage'), isDark),
            _buildSection(context.tr('section_auth'), context.tr('content_auth'), isDark),
            _buildSection(context.tr('section_storage'), context.tr('content_storage'), isDark),
            _buildSection(context.tr('section_location'), context.tr('content_location'), isDark),
            _buildSection(context.tr('section_ads'), context.tr('content_ads'), isDark),
            _buildSection(context.tr('section_sharing'), context.tr('content_sharing'), isDark),
            const SizedBox(height: 40),
            Center(child: Text('© 2026 Hishabio Inc. All rights reserved.', style: TextStyle(color: isDark ? Colors.white24 : Colors.grey, fontSize: 10))),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, String content, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title, 
            style: TextStyle(
              fontWeight: FontWeight.bold, 
              fontSize: 16,
              color: isDark ? Colors.white : Colors.black
            )
          ),
          const SizedBox(height: 8),
          Text(
            content, 
            style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF475569), height: 1.5)
          ),
        ],
      ),
    );
  }
}
