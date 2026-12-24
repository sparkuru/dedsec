import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder rootDestination(String label) {
  if (find.byType(NavigationRail).evaluate().isNotEmpty) {
    return find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text(label),
    );
  }
  return find.descendant(
    of: find.byType(NavigationBar),
    matching: find.byTooltip(label),
  );
}
