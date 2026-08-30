import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/localization/app_localizations.dart';

class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  Future<void> _launchWhatsApp(BuildContext context) async {
    const String phoneNumber = '+8801778189644';
    const String message = 'Hello Hishabio Team, I need some help!';
    
    final Uri whatsappUri = Uri.parse('https://wa.me/$phoneNumber?text=${Uri.encodeComponent(message)}');
    
    try {
      await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open WhatsApp. Contact: 01778189644')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        centerTitle: true,
        title: Text('HELP CENTER', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: theme.colorScheme.onSurface.withValues(alpha: 0.5))),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            _buildSearchHeader(theme),
            const SizedBox(height: 32),
            _buildSectionHeader('Key Features & Guides', theme),
            const SizedBox(height: 16),
            _buildHelpTile(
              context,
              Icons.storage_rounded,
              '100% Local Data Storage',
              'All your financial data is securely encrypted and stored entirely on your local device. We do not collect or store your private data on our servers.',
              Colors.green,
              theme,
            ),
            _buildHelpTile(
              context,
              Icons.account_balance_wallet_rounded,
              'Multiple Accounts',
              'Create and manage multiple wallets like Cash, Bank, and Mobile Banking. Track the balance for each account separately from the Wallet page.',
              const Color(0xFF6366F1),
              theme,
            ),
            _buildHelpTile(
              context,
              Icons.pie_chart_rounded,
              'Budgets & Insights',
              'Set monthly budgets for your spending categories. The app will provide dynamic insights based on your spending velocity to help you save more.',
              Colors.orange,
              theme,
            ),
            _buildHelpTile(
              context,
              Icons.savings_rounded,
              'Savings Goals',
              'Set a target amount for your future goals and easily track your progress in real-time under the Growth Goal section.',
              Colors.teal,
              theme,
            ),
            _buildHelpTile(
              context,
              Icons.picture_as_pdf_rounded,
              'Exporting & Reports',
              'Go to Settings > Export Data to generate professional PDF or CSV reports of your transactions.',
              Colors.redAccent,
              theme,
            ),
            _buildHelpTile(
              context,
              Icons.cloud_sync_rounded,
              'Google Drive Sync',
              'Securely backup all your profiles to your personal Google Drive. Turn on Auto-Sync to keep your data safe seamlessly in the background.',
              Colors.blueAccent,
              theme,
            ),
            const SizedBox(height: 32),
            _buildSectionHeader(context.tr('quick_support'), theme),
            const SizedBox(height: 16),
            _buildContactButton(
              context,
              Icons.message_rounded,
              'WhatsApp Support',
              '+8801778189644',
              const Color(0xFF25D366),
              onTap: () => _launchWhatsApp(context),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchHeader(ThemeData theme) {
    return Container(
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
            'How can we help?',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: theme.colorScheme.onSurface),
          ),
          const SizedBox(height: 8),
          Text(
            'Find answers to common questions below.',
            style: TextStyle(fontSize: 14, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5)),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, ThemeData theme) {
    return Text(
      title.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
        letterSpacing: 1.2,
      ),
    );
  }

  Widget _buildHelpTile(BuildContext context, IconData icon, String title, String desc, Color color, ThemeData theme) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 15, offset: const Offset(0, 8))],
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: theme.colorScheme.onSurface),
                ),
                const SizedBox(height: 6),
                Text(
                  desc,
                  style: TextStyle(fontSize: 13, height: 1.5, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactButton(BuildContext context, IconData icon, String title, String subtitle, Color color, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
                Text(subtitle, style: TextStyle(fontSize: 12, color: color.withValues(alpha: 0.7))),
              ],
            ),
            const Spacer(),
            Icon(Icons.arrow_forward_ios_rounded, color: color, size: 14),
          ],
        ),
      ),
    );
  }
}
