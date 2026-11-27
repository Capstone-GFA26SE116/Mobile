import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../logic/focus_session_controller.dart';
import '../screens/focus_screen.dart';
import 'focus_stop_bottom_sheet.dart';

class FocusTimerBar extends StatelessWidget {
  const FocusTimerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = FocusSessionController();

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        if (!controller.isRunning) {
          return const SizedBox.shrink();
        }

        final isOverrun = controller.isOverrun;
        final accentColor = isOverrun ? AppColors.danger : AppColors.primary;
        final title = controller.currentSession?.taskTitle ?? 'Focus Session';

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isOverrun
                  ? AppColors.dangerBorder
                  : AppColors.surfaceBorder,
              width: 1.2,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FocusScreen()),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: accentColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Title & Subtitle
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Text(
                                    controller.formattedElapsed,
                                    style: TextStyle(
                                      color: accentColor,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      fontFamily: 'Courier',
                                    ),
                                  ),
                                  Text(
                                    ' / ${controller.plannedMinutes}m',
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                  if (isOverrun) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: AppColors.dangerTint,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                            color: AppColors.dangerBorder),
                                      ),
                                      child: const Text(
                                        'Overrun',
                                        style: TextStyle(
                                          color: AppColors.danger,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),

                        // Expand Fullscreen icon button
                        IconButton(
                          icon: const Icon(Icons.fullscreen,
                              color: AppColors.textSecondary, size: 20),
                          tooltip: 'Expand timer',
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const FocusScreen()),
                            );
                          },
                        ),

                        // Stop button
                        ElevatedButton.icon(
                          onPressed: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => const FocusStopBottomSheet(),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.dangerTint,
                            foregroundColor: AppColors.danger,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            minimumSize: Size.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: const BorderSide(
                                  color: AppColors.dangerBorder, width: 1),
                            ),
                          ),
                          icon: const Icon(Icons.stop, size: 14),
                          label: const Text(
                            'Stop',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Progress indicator
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: controller.progressFraction,
                        minHeight: 3,
                        backgroundColor: AppColors.surfaceRaised,
                        valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

