class BudgetCalculator {
  static int remaining(int spentPaise, int limitPaise) {
    final balance = limitPaise - spentPaise;
    return balance < 0 ? 0 : balance;
  }

  static double utilization(int spentPaise, int limitPaise) {
    if (limitPaise <= 0) return 0;
    return spentPaise / limitPaise;
  }

  static int recommendedDaily(
    int monthlyLimitPaise,
    int monthlySpentPaise,
    DateTime now,
  ) {
    final lastDay = DateTime(now.year, now.month + 1, 0).day;
    final remainingDays = lastDay - now.day + 1;
    final remainingBudget = remaining(monthlySpentPaise, monthlyLimitPaise);
    if (remainingDays <= 0) return 0;
    return (remainingBudget / remainingDays).round();
  }

  static int projectedMonthEnd(int spentPaise, DateTime now) {
    final elapsed = now.day;
    if (elapsed <= 0) return 0;
    final days = DateTime(now.year, now.month + 1, 0).day;
    return (spentPaise * days / elapsed).round();
  }

  static int? crossedThreshold(
    int spentBeforePaise,
    int spentAfterPaise,
    int limitPaise,
    List<int> thresholds,
  ) {
    if (limitPaise <= 0) return null;
    final before = spentBeforePaise / limitPaise;
    final after = spentAfterPaise / limitPaise;
    for (final threshold in thresholds) {
      final value = threshold / 100;
      if (before < value && after >= value) return threshold;
    }
    return null;
  }
}
