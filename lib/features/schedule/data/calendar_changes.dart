import 'package:flutter/foundation.dart';

/// Invalidates the cached Today and Schedule views after a calendar write.
class CalendarChanges extends ChangeNotifier {
  CalendarChanges._();

  static final instance = CalendarChanges._();

  void invalidate() => notifyListeners();
}
