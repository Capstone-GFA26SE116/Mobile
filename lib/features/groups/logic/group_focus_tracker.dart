import 'package:flutter/foundation.dart';

import '../data/group_repository.dart';
import '../models/group_models.dart';

class GroupFocusTracker extends ValueNotifier<GroupFocus?> {
  GroupFocusTracker._() : super(null);
  static final instance = GroupFocusTracker._();
  bool active = false;
  int generation = 0;
  void attach() {
    active = true;
    refresh();
  }

  void detach() {
    active = false;
    generation++;
    value = null;
  }

  Future<void> refresh() async {
    if (!active) return;
    final request = ++generation;
    try {
      final session = await GroupRepository.create().currentFocus();
      if (active && generation == request) value = session;
    } catch (_) {
      /* Keep last known session on network errors. */
    }
  }
}
