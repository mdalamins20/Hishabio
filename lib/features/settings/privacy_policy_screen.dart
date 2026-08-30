import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          context.tr('privacy_policy').toUpperCase(), 
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900, 
            letterSpacing: 2,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5)
          )
        ),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        iconTheme: IconThemeData(color: theme.colorScheme.onSurface),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.cardTheme.color,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('privacy_title'), 
                    style: TextStyle(
                      fontSize: 22, 
                      fontWeight: FontWeight.w900,
                      color: theme.colorScheme.onSurface
                    )
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${context.tr('last_updated')}: August 2026', 
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5), fontSize: 13)
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            _buildModernSection(context.tr('section_data'), context.tr('content_data'), Icons.cloud_off_rounded, Colors.blue, theme),
            _buildModernSection(context.tr('section_usage'), context.tr('content_usage'), Icons.storage_rounded, Colors.green, theme),
            _buildModernSection(context.tr('section_auth'), context.tr('content_auth'), Icons.fingerprint_rounded, Colors.purple, theme),
            _buildModernSection(context.tr('section_storage'), context.tr('content_storage'), Icons.enhanced_encryption_rounded, Colors.orange, theme),
            _buildModernSection(context.tr('section_location'), context.tr('content_location'), Icons.vpn_lock_rounded, Colors.teal, theme),
            _buildModernSection(context.tr('section_ads'), context.tr('content_ads'), Icons.campaign_rounded, Colors.redAccent, theme),
            _buildModernSection(context.tr('section_sharing'), context.tr('content_sharing'), Icons.shield_rounded, Colors.indigo, theme),
            const SizedBox(height: 40),
            Center(child: Text('© 2026 Hishabio Inc. All rights reserved.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5), fontSize: 11, fontWeight: FontWeight.bold))),
          ],
        ),
      ),
    );
  }

  Widget _buildModernSection(String title, String content, IconData icon, Color color, ThemeData theme) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 15, offset: const Offset(0, 8))
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  content,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
