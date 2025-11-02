// lib/utils/time_utils.dart
import 'package:flutter/material.dart';

/// Petite plage horaire basée sur le vrai TimeOfDay de Flutter
class TimeOfDayRange {
  final TimeOfDay start;
  final TimeOfDay end;
  const TimeOfDayRange(this.start, this.end);
}

/// Ex: 14:05 -> "14:05:00" (format attendu par ton backend)
String timeOfDayToHHMMSS(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';

/// Backend attend Monday=0..Sunday=6  (Flutter: Monday=1..Sunday=7)
int weekdayToBackend(DateTime d) => (d.weekday + 6) % 7;
