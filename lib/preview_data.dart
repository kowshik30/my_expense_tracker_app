import 'package:flutter/foundation.dart';

import 'core/services/finance_tools.dart';
import 'shared/models/models.dart';
import 'shared/repositories/ledger_store.dart';

/// Synthetic records used only by lib/preview.dart and emulator integration tests.
Future<void> seedFeaturePreview(LedgerStore store) async {
  if (kReleaseMode || !store.demo) {
    throw StateError('Preview data requires an isolated demo ledger');
  }
  for (final e in store.entries.toList()) {
    await store.deleteEntry(e);
  }
  final now = indiaNow();
  for (var day = 1; day < now.day; day++) {
    await store.save(
      Entry(
        id: 'calendar-demo-$day',
        amount: [12000, 48000, 85000, 125000, 26000][day % 5],
        merchant: 'Demo market',
        category: day.isEven ? 'groceries' : 'food',
        date: DateTime(now.year, now.month, day, 12),
        source: 'demo',
      ),
    );
  }
  for (final row in [
    ('Lunch & Co.', 'food', 35000),
    ('City ride', 'transport', 18000),
    ('Coffee break', 'tea', 8000),
  ]) {
    await store.save(
      Entry(
        id: 'today-${row.$2}',
        merchant: row.$1,
        category: row.$2,
        amount: row.$3,
        date: DateTime(now.year, now.month, now.day, 9),
        source: 'demo',
      ),
    );
  }
  final billDay = (now.day + 5).clamp(1, daysInMonth(now));
  for (final r in [
    {
      'id': 'demo-rent',
      'name': 'Home rent',
      'category': 'rent',
      'amount': 250000,
      'frequency': 'monthly',
      'kind': 'rent',
      'next': dayKey(DateTime(now.year, now.month, billDay)),
      'essential': true,
      'status': 'active',
      'reminder': '3',
      'method': 'UPI',
    },
    {
      'id': 'demo-emi',
      'name': 'Vehicle EMI',
      'category': 'emi',
      'amount': 450000,
      'frequency': 'monthly',
      'kind': 'vehicle-emi',
      'next': dayKey(
        DateTime(now.year, now.month, (now.day + 2).clamp(1, daysInMonth(now))),
      ),
      'essential': true,
      'status': 'active',
      'reminder': '7,3,1,0',
      'installments': 24,
      'paidInstallments': 8,
      'method': 'Net banking',
    },
    {
      'id': 'demo-ott',
      'name': 'Movie subscription',
      'category': 'subscriptions',
      'amount': 29900,
      'frequency': 'monthly',
      'kind': 'subscription',
      'next': dayKey(now.add(const Duration(days: 7))),
      'essential': false,
      'status': 'active',
      'reminder': '1',
      'method': 'UPI',
    },
  ]) {
    await store.put('recurring', r['id'] as String, {
      ...r,
      'start': dayKey(DateTime(now.year, now.month, 1)),
      'anchorDay': DateTime.parse(r['next'] as String).day,
    });
  }
  await store.put('contacts', 'demo-arun', {'name': 'Arun'});
  await store.put('contacts', 'demo-meena', {'name': 'Meena'});
  final actions = FinanceActions(store);
  final split = await actions.createSplit(
    name: 'Dinner with friends',
    total: 120000,
    participants: ['me', 'demo-arun', 'demo-meena'],
    shares: [40000, 40000, 40000],
    payer: 'me',
    category: 'food',
  );
  await actions.settle(store.documents['splits']![split]!, 'demo-arun', 20000);
  await store.put('wishlist', 'demo-headphones', {
    'name': 'Noise-cancelling headphones',
    'amount': 249900,
    'category': 'shopping',
    'priority': 'medium',
    'reason': 'For the daily commute',
    'link': 'https://example.com/headphones',
    'status': 'active',
    'added': now.toIso8601String(),
    'due': now.add(const Duration(hours: 48)).toIso8601String(),
    'hours': '48',
  });
  await store.put('wishlist', 'demo-skip', {
    'name': 'Extra pair of shoes',
    'amount': 180000,
    'category': 'shopping',
    'priority': 'low',
    'status': 'active',
    'due': now.toIso8601String(),
  });
  await actions.skip(store.documents['wishlist']!['demo-skip']!);
  await store.ingest(
    Entry(
      id: 'demo-pending',
      amount: 12500,
      merchant: 'Fresh shop',
      source: 'sms',
      sourceId: 'demo-pending',
    ),
  );
  await store.updateSettings({
    'onboarded': true,
    'theme': 'Light',
    'language': 'English',
    'notifications': false,
    'adaptiveBudget': false,
  });
}
