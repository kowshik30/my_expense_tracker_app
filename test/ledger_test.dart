import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/core/notifications/sms_parser.dart';
import 'package:my_expense_tracker/core/notifications/email_parser.dart';
import 'package:my_expense_tracker/core/services/google_service.dart';
import 'package:my_expense_tracker/core/services/notifications.dart';
import 'package:my_expense_tracker/features/dashboard/presentation/dashboard_screen.dart';

void main() {
  late LedgerStore store;
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
  });
  tearDown(() => store.dispose());
  test('new real ledger is empty and has all default categories', () {
    expect(store.entries, isEmpty);
    expect(store.categories.length, defaultCategories.length);
  });
  test(
    'new expense callbacks distinguish additions and approval from edits',
    () async {
      final events = <bool>[];
      store.onConfirmed = (_, isNew) async {
        events.add(isNew);
      };
      await store.save(Entry(id: 'manual', amount: 12000));
      await store.save(store.entries.single.copy()..amount = 13000);
      await store.ingest(Entry(id: 'detected', amount: 14000, source: 'sms'));
      await store.approve(store.entries.last);
      await store.approve(store.entries.last);
      await store.deleteEntry(store.entries.first);
      expect(events, [true, false, true]);
    },
  );
  test(
    'stale background settings preserve newer foreground permissions',
    () async {
      await store.updateSettings({'onboarded': true});
      final stale = Map<String, dynamic>.from(store.settings);
      await store.updateSettings({
        'notifications': true,
        'permissionsSetupVersion': 2,
      });
      store.documents['settings']!['main'] = stale;
      await store.updateSettings({'lastAutomaticSmsScanMs': 123});
      await store.reload();
      expect(store.settings['notifications'], true);
      expect(store.settings['permissionsSetupVersion'], 2);
      expect(store.settings['lastAutomaticSmsScanMs'], 123);
    },
  );
  test(
    'refresh keeps the current ledger visible and coalesces concurrent reloads',
    () async {
      await store.updateSettings({'onboarded': true, 'smsEnabled': true});
      await store.save(Entry(amount: 12300));
      final first = store.reload();
      final second = store.reload();
      expect(store.settings['onboarded'], true);
      expect(store.entries.single.amount, 12300);
      await Future.wait([first, second]);
      expect(store.settings['smsEnabled'], true);
      expect(store.entries.length, 1);
    },
  );
  test(
    'paise parsing is exact for Indian formats and rejects fractional paise',
    () {
      expect(parseMoney('1,23,456.78'), 12345678);
      expect(parseMoney('0.01'), 1);
      expect(() => parseMoney('2.001'), throwsFormatException);
      expect(() => parseMoney('-1'), throwsFormatException);
    },
  );
  test('pending, rejected, transfer, investment and income are excluded from spending', () async {
    final date = indiaNow().subtract(const Duration(minutes: 1));
    for (final type in [
      'expense',
      'refund',
      'income',
      'transfer',
      'investment',
    ]) {
      await store.save(
        Entry(
          id: type == 'expense' ? 'original-test-purchase' : null,
          amount: 10000,
          type: type,
          date: date,
          linkedId: type == 'refund' ? 'original-test-purchase' : '',
        ),
      );
    }
    await store.save(Entry(amount: 90000, status: 'pending', date: date));
    await store.save(Entry(amount: 90000, status: 'rejected', date: date));
    expect(store.stats().monthlySpent, 0);
    expect(store.stats().income, 10000);
  });
  test(
    'approval changes totals exactly once; repeated approval is harmless',
    () async {
      final e = Entry(
        amount: 35000,
        status: 'pending',
        date: indiaNow().subtract(const Duration(minutes: 1)),
      );
      await store.save(e);
      expect(store.stats().monthlySpent, 0);
      await store.approve(e);
      await store.approve(store.entries.single);
      expect(store.stats().monthlySpent, 35000);
      expect(store.entries.length, 1);
    },
  );
  test('rejected detections stay rejected during source reimport', () async {
    await store.ingest(
      Entry(amount: 35000, source: 'sms', sourceId: '1', reference: '123456'),
    );
    await store.reject(store.entries.single);
    await store.ingest(
      Entry(amount: 35000, source: 'email', sourceId: '2', reference: '123456'),
    );
    expect(store.entries.length, 1);
    expect(store.entries.single.status, 'rejected');
  });
  test(
    'cross-source reference match merges, uncertain matches require review',
    () async {
      final date = indiaNow();
      await store.ingest(
        Entry(
          amount: 35000,
          source: 'sms',
          sourceId: '1',
          reference: '123456',
          date: date,
          merchant: 'Swiggy',
        ),
      );
      await store.ingest(
        Entry(
          amount: 35000,
          source: 'email',
          sourceId: '2',
          reference: '123456',
          date: date,
          merchant: 'Swiggy',
        ),
      );
      expect(store.entries.length, 1);
      expect(store.entries.single.sources, containsAll(['sms', 'email']));
      await store.ingest(
        Entry(
          amount: 35000,
          source: 'sms',
          sourceId: '3',
          date: date,
          merchant: 'Swiggy',
        ),
      );
      expect(store.entries.length, 2);
      expect(store.entries.last.possibleDuplicate, isNotEmpty);
      await expectLater(store.approve(store.entries.last), throwsStateError);
    },
  );
  test('same amount different merchants are distinct transactions', () async {
    await store.ingest(
      Entry(amount: 10000, merchant: 'Swiggy', source: 'sms', sourceId: '1'),
    );
    await store.ingest(
      Entry(amount: 10000, merchant: 'DMart', source: 'sms', sourceId: '2'),
    );
    expect(store.entries.last.possibleDuplicate, isEmpty);
  });
  test('merchant correction is learned and account data is masked', () async {
    await store.save(
      Entry(
        amount: 10000,
        merchant: 'Amazon',
        category: 'education',
        account: '123456789012',
      ),
    );
    expect(store.suggest('AMAZON'), 'education');
    expect(store.entries.single.account, '••••9012');
  });
  test(
    'edit and delete recalculate totals and keep a persistent sync tombstone',
    () async {
      final e = Entry(
        amount: 10000,
        date: indiaNow().subtract(const Duration(minutes: 1)),
      );
      await store.save(e);
      await store.save(e.copy()..amount = 20000);
      expect(store.stats().monthlySpent, 20000);
      await store.deleteEntry(store.entries.single);
      expect(store.stats().monthlySpent, 0);
      expect(store.list('queue').any((q) => q['recordId'] == e.id), isTrue);
    },
  );
  test('India day, month, year, and leap-year boundaries are independent', () {
    final rows = [
      Entry(amount: 10000, date: DateTime(2026, 12, 31, 23, 59)),
      Entry(amount: 20000, date: DateTime(2027, 1, 1, 0, 1)),
    ];
    final stats = LedgerStats(rows, BudgetSettings(), DateTime(2027, 1, 1, 12));
    expect(stats.todaySpent, 20000);
    expect(stats.monthlySpent, 20000);
    expect(daysInMonth(DateTime(2028, 2)), 29);
    final last = LedgerStats(
      [],
      BudgetSettings()..monthly = 60000,
      DateTime(2028, 2, 29),
    );
    expect(last.recommended, 60000);
  });
  test(
    'future expenses do not crash or inflate month-to-date predictions',
    () async {
      await store.save(
        Entry(amount: 10000, date: indiaNow().add(const Duration(days: 30))),
      );
      expect(store.stats().monthlySpent, 0);
    },
  );
  test(
    'recurring predictions include known renewal once without double counting',
    () async {
      final now = DateTime(2026, 12, 6, 12);
      await store.save(
        Entry(
          amount: 10000,
          merchant: 'Netflix',
          recurring: true,
          date: DateTime(2026, 12, 2),
        ),
      );
      await store.put('recurring', 'n', {
        'name': 'Netflix',
        'amount': 10000,
        'status': 'active',
        'next': '2026-12-02',
      });
      final stats = store.stats(now);
      expect(projectedWithRecurring(store, stats), 10000);
      await store.put('recurring', 'n', {
        'name': 'Netflix',
        'amount': 10000,
        'status': 'active',
        'next': '2026-12-20',
      });
      // A second, explicitly scheduled payment is an additional commitment.
      expect(projectedWithRecurring(store, stats), 20000);
    },
  );
  test('backup preserves paise and statuses without OAuth tokens', () async {
    await store.save(Entry(amount: 10001, status: 'pending'));
    final backup = jsonDecode(store.exportJson()) as Map;
    expect(backup['version'], 1);
    expect(
      (backup['documents']['entries'] as Map).values.single['amount'],
      10001,
    );
    expect(store.exportJson(), isNot(contains('google_access')));
  });
  test(
    'salary credit is income, repayment is transfer, pending is ignored',
    () {
      final p = SmsTransactionParser();
      expect(
        p
            .parse('SBI: INR 50,000 credited to A/c XX1234 by salary')
            ?.transactionType,
        'credit',
      );
      expect(
        p.parse('Rs. 5000 paid for credit card bill payment')?.transactionType,
        'transfer/withdrawal',
      );
      expect(p.parse('Rs. 500 paid to Zomato; transaction pending'), isNull);
    },
  );
  test('UPI reference and merchant parsing use financial identifiers', () {
    final parsed = SmsTransactionParser().parse(
      'HDFC Bank: INR 350.50 debited at SWIGGY UPI Ref: 123456',
    );
    expect(parsed?.reference, '123456');
    expect(parsed?.merchant, 'SWIGGY');
  });
  test('realistic bank fixtures reject OTP and distinguish refunds', () {
    final p = SmsTransactionParser();
    for (final bank in [
      'HDFC',
      'ICICI',
      'SBI',
      'Axis',
      'Kotak',
      'Canara',
      'PhonePe',
      'Paytm',
    ]) {
      final parsed = p.parse(
        '$bank: Rs. 1,250.25 debited at DMart on 06-12-2026 Ref 123456789',
      );
      expect(parsed?.amountPaise, 125025);
      expect(parsed?.suggestedCategoryId, 'groceries');
    }
    expect(
      p.parse('Rs. 250 refunded to A/c XX1234')?.transactionType,
      'refund',
    );
    expect(p.parse('OTP 777777 for Rs. 500 purchase'), isNull);
  });
  test('email MIME bodies decode locally', () {
    final encoded = base64Url.encode(utf8.encode('INR 299 paid to Netflix'));
    final text = GoogleService.emailText({
      'parts': [
        {
          'mimeType': 'text/plain',
          'body': {'data': encoded},
        },
      ],
    });
    expect(SmsTransactionParser().parse(text)?.amountPaise, 29900);
  });
  test('notification catalog has at least 100 unique messages and no appended suffix', () {
    expect(
      NotificationMessages.catalog.toSet().length,
      greaterThanOrEqualTo(100),
    );
    final message = NotificationMessages.render(90, 9000, 10000);
    expect(NotificationMessages.catalog, contains(message));
    expect(message, isNot(contains('Spent')));
    expect(message, isNot(contains('Adutha selavu konjam yosichu')));
  });
  test('Sheets row roundtrip preserves types and paise', () {
    final g = GoogleService(store);
    addTearDown(g.dispose);
    final e = Entry(
      amount: 10001,
      type: 'refund',
      linkedId: 'original',
      essential: true,
    );
    final restored = g.fromRow(g.row(e));
    expect(restored.amount, 10001);
    expect(restored.linkedId, 'original');
    expect(restored.type, 'refund');
    expect(restored.essential, isTrue);
  });
  test('repeated merged email source is not offered again', () async {
    await store.ingest(
      Entry(amount: 10000, source: 'sms', sourceId: 'a', reference: 'ref12345'),
    );
    await store.ingest(
      Entry(
        amount: 10000,
        source: 'email',
        sourceId: 'b',
        reference: 'ref12345',
      ),
    );
    await store.ingest(Entry(amount: 10000, source: 'email', sourceId: 'b'));
    expect(store.entries.length, 1);
  });
  test('conflicting accounts are never silently merged by reference', () async {
    await store.ingest(
      Entry(
        amount: 10000,
        source: 'sms',
        sourceId: 'a',
        reference: 'ref12345',
        account: '1111',
        bank: 'HDFC',
      ),
    );
    await store.ingest(
      Entry(
        amount: 10000,
        source: 'email',
        sourceId: 'b',
        reference: 'ref12345',
        account: '2222',
        bank: 'ICICI',
      ),
    );
    expect(store.entries.length, 2);
  });
  test('India midnight conversion works independently of host timezone', () {
    final wall = indiaWallTime(DateTime.utc(2026, 12, 31, 18, 30));
    expect(dayKey(wall), '2027-01-01');
    expect(wall.hour, 0);
  });
  test(
    'offline queue and rejected detections survive a database restart',
    () async {
      final directory = await Directory.systemTemp.createTemp('selavu-test-');
      final file = File('${directory.path}/ledger.sqlite');
      final first = LedgerStore(
        AppDatabase.testing(NativeDatabase(file)),
        DemoCipher(),
      );
      await first.open();
      await first.save(Entry(id: 'persisted', amount: 12345));
      await first.ingest(
        Entry(
          id: 'rejected',
          amount: 10000,
          source: 'sms',
          sourceId: 'source-1',
        ),
      );
      await first.reject(first.entries.last);
      await first.db.close();
      first.dispose();
      final second = LedgerStore(
        AppDatabase.testing(NativeDatabase(file)),
        DemoCipher(),
      );
      try {
        await second.open();
        expect(second.entries.length, 2);
        expect(second.entries.last.status, 'rejected');
        expect(
          second.list('queue').any((q) => q['recordId'] == 'persisted'),
          isTrue,
        );
      } finally {
        await second.db.close();
        second.dispose();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'shopping email receipts use the paid total rather than first item price',
    () {
      final parsed = EmailTransactionParser().parse(
        subject: 'Amazon receipt',
        body: 'Item Rs. 100.00. Grand Total INR 350.50. Order ID TEST-12345',
        sender: 'Amazon',
      );
      expect(parsed?.amountPaise, 35050);
      expect(parsed?.merchant, 'Amazon');
      expect(
        EmailTransactionParser().parse(
          subject: 'Invoice payment due',
          body: 'Pay now. Total INR 350',
          sender: 'Amazon',
        ),
        isNull,
      );
    },
  );

  test('invalid backup is rejected before changing any records', () async {
    await store.save(Entry(id: 'keep', amount: 10000));
    final backup = jsonEncode({
      'version': 1,
      'documents': {
        'entries': {
          'keep': Entry(id: 'keep', amount: 20000).toJson(),
          'bad': {'id': 'bad', 'amount': -10, 'date': '2026-12-06'},
        },
      },
    });
    await expectLater(store.restoreBackup(backup), throwsFormatException);
    expect(store.entries.single.amount, 10000);
  });
  test(
    'JSON restoration roundtrips confirmed and rejected records atomically',
    () async {
      await store.save(Entry(id: 'confirmed', amount: 12345));
      await store.save(Entry(id: 'rejected', amount: 5000, status: 'rejected'));
      final source = store.exportJson();
      final restored = LedgerStore(AppDatabase.inMemory(), DemoCipher());
      try {
        await restored.open();
        await restored.restoreBackup(source);
        expect(restored.entries.length, 2);
        expect(restored.entries.first.amount, 12345);
        expect(restored.entries.last.status, 'rejected');
      } finally {
        restored.dispose();
      }
    },
  );
}
