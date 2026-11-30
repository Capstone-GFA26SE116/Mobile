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
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.psychology_outlined,
                color: Theme.of(context).colorScheme.primary,
                size: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '“Intelligent schedule coordination aligned with your cognitive rhythm.”',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(
            color: Theme.of(context).colorScheme.outlineVariant,
            height: 1,
          ),
          const SizedBox(height: 16),
          _buildBullet(
            icon: Icons.auto_awesome,
            richText: TextSpan(
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12.5,
                height: 1.4,
              ),
              children: [
                const TextSpan(text: 'Mitigate '),
                TextSpan(
                  text: 'Planning Fallacy',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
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
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12.5,
                height: 1.4,
              ),
              children: [
                const TextSpan(text: 'Protect critical '),
                TextSpan(
                  text: 'Deep Work',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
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
            richText: TextSpan(
              text: 'End-to-end encrypted cognitive pattern analytics',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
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
        Expanded(child: RichText(text: richText)),
      ],
    );
  }
}
