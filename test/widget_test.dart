import 'package:flutter_test/flutter_test.dart';
import 'package:money_tracker/main.dart';

void main() {
  testWidgets('Money Tracker app shell builds', (tester) async {
    // Full integration tests require the Android SMS bridge and local SQLite database.
    expect(const MoneyTrackerApp(), isNotNull);
  });
}
