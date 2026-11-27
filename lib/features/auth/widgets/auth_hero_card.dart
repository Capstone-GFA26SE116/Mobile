import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';

/// A summary card for authentication screens.
class AuthHeroCard extends StatelessWidget {
  const AuthHeroCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.psychology_outlined,
                color: AppColors.primary,
                size: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '“Intelligent schedule coordination aligned with your cognitive rhythm.”',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(color: AppColors.surfaceBorder, height: 1),
          const SizedBox(height: 16),
          _buildBullet(
            icon: Icons.auto_awesome,
            richText: TextSpan(
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.4,
              ),
              children: [
                const TextSpan(text: 'Mitigate '),
                TextSpan(
                  text: 'Planning Fallacy',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const TextSpan(text: ' with dynamic K_bias calibration buffer'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _buildBullet(
            icon: Icons.timer_outlined,
            richText: TextSpan(
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.4,
              ),
              children: [
                const TextSpan(text: 'Protect critical '),
                const TextSpan(
                  text: 'Deep Work',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const TextSpan(text: ' blocks & cognitive recharge periods'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _buildBullet(
            icon: Icons.shield_outlined,
            richText: const TextSpan(
              text: 'End-to-end encrypted cognitive pattern analytics',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBullet({required IconData icon, required InlineSpan richText}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.primary, size: 16),
        const SizedBox(width: 10),
        Expanded(
          child: RichText(text: richText),
        ),
      ],
    );
  }
}
