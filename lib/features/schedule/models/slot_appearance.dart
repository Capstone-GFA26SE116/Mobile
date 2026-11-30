enum SlotAppearance { done, running, late, upcoming, deferred, closed }

SlotAppearance slotAppearance(String? status, DateTime end, DateTime now) {
  return switch (status?.toLowerCase()) {
    'done' || 'completed' => SlotAppearance.done,
    'cancelled' || 'skipped' => SlotAppearance.closed,
    'missed' || 'overrun' => SlotAppearance.late,
    'inprogress' => SlotAppearance.running,
    'postponed' || 'proposed' => SlotAppearance.deferred,
    _ => end.isBefore(now) ? SlotAppearance.late : SlotAppearance.upcoming,
  };
}
