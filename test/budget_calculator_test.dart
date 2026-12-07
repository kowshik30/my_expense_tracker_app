import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/utils/budget_calculator.dart';

void main() {
  group('BudgetCalculator', () {
    test('remaining budget never becomes negative', () {
      expect(BudgetCalculator.remaining(15000, 10000), 0);
      expect(BudgetCalculator.remaining(4000, 10000), 6000);
    });

    test('recommended daily spending includes today', () {
      final now = DateTime(2026, 12, 6);
      expect(BudgetCalculator.recommendedDaily(2000000, 1400000, now), 23077);
    });

    test('threshold crossing is detected once', () {
      expect(
        BudgetCalculator.crossedThreshold(7400, 7600, 10000, [50, 75, 90]),
        75,
      );
      expect(
        BudgetCalculator.crossedThreshold(7600, 8000, 10000, [50, 75, 90]),
        null,
      );
    });

    test('month projection estimates from elapsed pattern', () {
      expect(
        BudgetCalculator.projectedMonthEnd(100000, DateTime(2026, 12, 10)),
        310000,
      );
    });
  });
}
