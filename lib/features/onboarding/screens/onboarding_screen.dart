import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../home/screens/main_shell_screen.dart';
import '../data/onboarding_repository.dart';
import '../models/onboarding_model.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final OnboardingRepository _repository = OnboardingRepository();

  TimeOfDay _startTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 18, minute: 0);
  String _zone = 'Asia/Ho_Chi_Minh';
  int? _buffer = 15;
  int? _reminder = 15;
  bool _worksOnWeekend = false;

  List<DomainModel> _availableDomains = [];
  final Set<String> _selectedDomainIds = {};

  final Set<int> _selectedProductiveHours = {9, 10, 14, 15};
  String _overrunLevel = 'Sometimes';

  bool _isLoadingDomains = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadDomains();
  }

  Future<void> _loadDomains() async {
    try {
      final domains = await _repository.getDomains();
      if (mounted) {
        setState(() {
          _availableDomains = domains;

          _isLoadingDomains = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingDomains = false;
        });
      }
    }
  }

  Future<void> _handleSubmit() async {
    if (_zone.trim().isEmpty ||
        [_buffer, _reminder].any((v) => v == null || v < 0 || v > 120) ||
        _endTime.compareTo(_startTime) <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a time zone, an end time after the start, and 0–120 minutes for each interval.',
          ),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final req = OnboardingRequest(
        timeZone: _zone.trim(),
        defaultBufferMinutes: _buffer!,
        reminderLeadMinutes: _reminder!,
        workDayStart:
            '${_startTime.hour.toString().padLeft(2, '0')}:${_startTime.minute.toString().padLeft(2, '0')}:00',
        workDayEnd:
            '${_endTime.hour.toString().padLeft(2, '0')}:${_endTime.minute.toString().padLeft(2, '0')}:00',
        worksOnWeekend: _worksOnWeekend,
        domainIds: _selectedDomainIds.toList(),
        productiveHours: _selectedProductiveHours.toList()..sort(),
        overrunLevel: _overrunLevel,
      );

      await _repository.submitOnboarding(req);

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MainShellScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Personalization Setup',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                initialValue: _zone,
                decoration: const InputDecoration(
                  labelText: 'Time zone (IANA)',
                  hintText: 'Asia/Ho_Chi_Minh',
                ),
                onChanged: (value) => _zone = value,
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: '15',
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Break between tasks (minutes)',
                ),
                onChanged: (value) => _buffer = int.tryParse(value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: '15',
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Remind me before a task (minutes)',
                ),
                onChanged: (value) => _reminder = int.tryParse(value),
              ),
              const SizedBox(height: 16),
              _buildSectionCard(
                title: '1. Typical Working Hours',
                subtitle:
                    'AI will only schedule your tasks within this time window.',
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildTimePickerBox(
                            label: 'Start Time',
                            time: _startTime,
                            onTap: () async {
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: _startTime,
                              );
                              if (picked != null) {
                                setState(() => _startTime = picked);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildTimePickerBox(
                            label: 'End Time',
                            time: _endTime,
                            onTap: () async {
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: _endTime,
                              );
                              if (picked != null) {
                                setState(() => _endTime = picked);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Work on weekends (Sat, Sun)',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 14,
                        ),
                      ),
                      activeThumbColor: Theme.of(context).colorScheme.primary,
                      value: _worksOnWeekend,
                      onChanged: (v) => setState(() => _worksOnWeekend = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _buildSectionCard(
                title: '2. Work domains (optional)',
                subtitle: 'Choose the kinds of work you want more accurate estimates for.',
                child: _isLoadingDomains
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16.0),
                          child: CircularProgressIndicator(),
                        ),
                      )
                    : Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _availableDomains.map((d) {
                          final selected = _selectedDomainIds.contains(d.id);
                          return FilterChip(
                            label: Text(d.name),
                            selected: selected,
                            selectedColor: Theme.of(context).colorScheme.primary
                                .withValues(alpha: 0.2),
                            checkmarkColor: Theme.of(context)
                                .colorScheme
                                .primary,
                            labelStyle: TextStyle(
                              color: selected
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(
                                color: selected
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context)
                                          .colorScheme
                                          .outlineVariant,
                              ),
                            ),
                            onSelected: (val) {
                              setState(() {
                                if (val) {
                                  _selectedDomainIds.add(d.id);
                                } else {
                                  _selectedDomainIds.remove(d.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
              ),
              const SizedBox(height: 16),
              _buildSectionCard(
                title: '3. Peak Productivity Hours',
                subtitle: 'AI prioritizes challenging tasks and urgent deadlines during these hours.',
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: List.generate(15, (index) {
                    final hour = index + 7; // 7:00 to 21:00
                    final selected = _selectedProductiveHours.contains(hour);
                    return ChoiceChip(
                      label: Text('${hour.toString().padLeft(2, '0')}:00'),
                      selected: selected,
                      selectedColor: Theme.of(context).colorScheme.primary
                          .withValues(alpha: 0.2),
                      labelStyle: TextStyle(
                        color: selected
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                          color: selected
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      onSelected: (val) {
                        setState(() {
                          if (val) {
                            _selectedProductiveHours.add(hour);
                          } else {
                            _selectedProductiveHours.remove(hour);
                          }
                        });
                      },
                    );
                  }),
                ),
              ),
              const SizedBox(height: 16),
              if (_selectedDomainIds.isNotEmpty)
                _buildSectionCard(
                  title: '4. Do you frequently overrun your estimated time?',
                  subtitle:
                      'Self-assessment to calibrate initial Kbias factor.',
                  child: Column(
                    children: [
                      _buildRadioOption('Rarely', 'Rarely'),
                      _buildRadioOption('Sometimes', 'Sometimes'),
                      _buildRadioOption('Often', 'Often'),
                      _buildRadioOption('Always', 'Always'),
                    ],
                  ),
                ),
              const SizedBox(height: 28),
              ElevatedButton(
                onPressed: _isSubmitting ? null : _handleSubmit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isSubmitting
                    ? SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      )
                    : const Text(
                        'Complete & Enter Workspace',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _buildTimePickerBox({
    required String label,
    required TimeOfDay time,
    required VoidCallback onTap,
  }) {
    return Ink(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.access_time,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRadioOption(String label, String value) {
    final selected = _overrunLevel == value;
    return InkWell(
      onTap: () => setState(() => _overrunLevel = value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6.0),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.onSurfaceVariant,
              size: 20,
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: selected
                    ? Theme.of(context).colorScheme.onSurface
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
