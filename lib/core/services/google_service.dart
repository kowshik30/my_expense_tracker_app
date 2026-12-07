import 'finance_tools.dart';
import 'sheets_web_app.dart';

import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../../shared/repositories/ledger_store.dart';
import '../../shared/models/models.dart';
import '../notifications/email_parser.dart';

const sheetScope = 'https://www.googleapis.com/auth/spreadsheets';
const gmailScope = 'https://www.googleapis.com/auth/gmail.readonly';

class GoogleService {
  GoogleService(this.store, {http.Client? client})
    : client = client ?? http.Client();
  final LedgerStore store;
  final http.Client client;
  static const secure = FlutterSecureStorage();
  static bool initialized = false;
  bool busy = false;
  bool syncAgain = false;
  String? cachedToken;
  DateTime? tokenExpiry;
  bool get webAppConnected => store.settings['sheetsWebAppEnabled'] == true;
  bool get sheetsConnected =>
      webAppConnected || store.settings['googleConnected'] == true;

  Future<void> connectWebApp(String url, String key) async {
    if (store.demo) {
      throw StateError('Exit demo mode before connecting a real spreadsheet');
    }
    final endpoint = SheetsWebApp.endpoint(url).toString();
    final info = await SheetsWebApp.call(client, endpoint, key, {
      'operation': 'info',
    });
    final id = info['spreadsheetId'];
    if (info['protocol'] != 1 ||
        id is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{10,}$').hasMatch(id)) {
      throw StateError('The connector did not return a valid spreadsheet');
    }
    await secure.write(key: 'sheets_web_app_key', value: key.trim());
    await store.updateSettings({
      'sheetsWebAppEnabled': true,
      'sheetsWebAppUrl': endpoint,
      'spreadsheetId': id,
      'syncError': '',
    });
    featureTabsReady = null;
  }

  Future<void> disconnectWebApp() async {
    await secure.delete(key: 'sheets_web_app_key');
    await store.updateSettings({
      'sheetsWebAppEnabled': false,
      'sheetsWebAppUrl': null,
    });
    featureTabsReady = null;
  }

  static final tabs = [
    'Transactions',
    'Categories',
    'Budgets',
    'Monthly Summary',
    'Savings Goals',
    'Recurring Expenses',
    ...featureSheets.values,
  ];
  static const transactionHeaders = [
    'Transaction ID',
    'Date',
    'Time',
    'Amount',
    'Currency',
    'Transaction Type',
    'Category',
    'Subcategory',
    'Merchant',
    'Description',
    'Payment Method',
    'Account',
    'Transaction Reference',
    'Source',
    'Essential / Non-essential',
    'Tags',
    'Status',
    'Created At',
    'Updated At',
    'Metadata JSON',
  ];
  Future<void> initialize() async {
    if (initialized) return;
    const server = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
    const ios = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
    await GoogleSignIn.instance.initialize(
      serverClientId: server.isEmpty ? null : server,
      clientId: ios.isEmpty ? null : ios,
    );
    initialized = true;
  }

  Future<void> connect({bool gmail = false}) async {
    if (store.demo) {
      throw StateError(
        'Exit demo mode before connecting a real Google account',
      );
    }
    await initialize();
    final account = await GoogleSignIn.instance.authenticate();
    final scopes = [sheetScope, if (gmail) gmailScope];
    final grant = await account.authorizationClient.authorizeScopes(scopes);
    await secure.write(key: 'google_access', value: grant.accessToken);
    await store.updateSettings({
      'googleConnected': true,
      'gmailEnabled': gmail,
      'googleEmail': account.email,
    });
  }

  Future<String> token({bool background = false}) async {
    if (store.settings['googleConnected'] != true) {
      throw StateError(
        'Connect Google for Sheets in Settings before using Google services. Local tracking does not require Google.',
      );
    }
    if (cachedToken != null &&
        tokenExpiry != null &&
        tokenExpiry!.isAfter(DateTime.now())) {
      return cachedToken!;
    }
    if (!background) {
      await initialize();
      await GoogleSignIn.instance.attemptLightweightAuthentication();
      final auth = await GoogleSignIn.instance.authorizationClient
          .authorizationForScopes([
            sheetScope,
            if (store.settings['gmailEnabled'] == true) gmailScope,
          ]);
      if (auth != null) {
        await secure.write(key: 'google_access', value: auth.accessToken);
        cachedToken = auth.accessToken;
        tokenExpiry = DateTime.now().add(const Duration(minutes: 45));
        return auth.accessToken;
      }
    }
    final saved = await secure.read(key: 'google_access');
    if (saved == null) throw StateError('Connect Google from Settings');
    return saved;
  }

  Future<Map<String, dynamic>> request(
    String method,
    String url, {
    Object? body,
    bool background = false,
  }) async {
    final target = Uri.parse(url);
    if (webAppConnected && target.host == 'sheets.googleapis.com') {
      final id = store.settings['spreadsheetId'] as String?;
      final prefix = '/v4/spreadsheets/$id';
      if (id == null ||
          !(target.path == prefix ||
              target.path.startsWith('$prefix/') ||
              target.path == '$prefix:batchUpdate')) {
        throw StateError(
          'Use the spreadsheet attached to this web app. Disconnect it to use Google OAuth instead.',
        );
      }
      final key = await secure.read(key: 'sheets_web_app_key');
      if (key == null) {
        throw StateError(
          'Reconnect the Sheets web app and enter its private sync key on this device.',
        );
      }
      return SheetsWebApp.call(
        client,
        store.settings['sheetsWebAppUrl'] as String,
        key,
        {
          'operation': 'sheets',
          'spreadsheetId': id,
          'method': method,
          'resource': target.path.substring(prefix.length),
          'body': body,
        },
      );
    }
    final req = http.Request(method, Uri.parse(url));
    req.headers.addAll({
      'Authorization': 'Bearer ${await token(background: background)}',
      'Content-Type': 'application/json',
    });
    if (body != null) req.body = jsonEncode(body);
    final response = await http.Response.fromStream(
      await client.send(req).timeout(const Duration(seconds: 30)),
    );
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw StateError(
        'Google access expired or permission denied. Reconnect from Settings.',
      );
    }
    if (response.statusCode >= 300) {
      throw StateError(
        'Google request failed (${response.statusCode}). Check access and retry.',
      );
    }
    return response.body.isEmpty
        ? {}
        : jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<void> disconnect() async {
    await initialize();
    try {
      await GoogleSignIn.instance.disconnect();
    } finally {
      cachedToken = null;
      tokenExpiry = null;
      await secure.delete(key: 'google_access');
      await store.updateSettings({
        'googleConnected': false,
        'gmailEnabled': false,
        'googleEmail': '',
      });
    }
  }

  Future<String> createSpreadsheet() async {
    final response = await request(
      'POST',
      'https://sheets.googleapis.com/v4/spreadsheets',
      body: {
        'properties': {'title': 'My Expense Tracker'},
        'sheets': [
          for (final t in tabs)
            {
              'properties': {'title': t},
            },
        ],
      },
    );
    final id = response['spreadsheetId'] as String;
    await store.updateSettings({'spreadsheetId': id});
    await writeHeaders(id);
    return id;
  }

  Future<void> selectSpreadsheet(String input) async {
    final match = RegExp(r'/spreadsheets/d/([a-zA-Z0-9_-]+)').firstMatch(input);
    final id = match?.group(1) ?? input.trim();
    if (!RegExp(r'^[a-zA-Z0-9_-]{10,}$').hasMatch(id)) {
      throw const FormatException('Enter a spreadsheet ID or URL');
    }
    final result = await request(
      'GET',
      'https://sheets.googleapis.com/v4/spreadsheets/$id?fields=sheets.properties',
    );
    final existing = (result['sheets'] as List? ?? [])
        .map((s) => (s as Map)['properties']['title'])
        .toSet();
    final missing = tabs.where((t) => !existing.contains(t)).toList();
    if (missing.isNotEmpty) {
      await request(
        'POST',
        'https://sheets.googleapis.com/v4/spreadsheets/$id:batchUpdate',
        body: {
          'requests': [
            for (final t in missing)
              {
                'addSheet': {
                  'properties': {'title': t},
                },
              },
          ],
        },
      );
    }
    await writeHeaders(id);
    await store.updateSettings({'spreadsheetId': id});
  }

  Future<void> writeHeaders(String id) => batchValues(id, {
    for (final tab in featureSheets.values)
      '$tab!A1:F1': [
        [
          'Record ID',
          'Name / Date',
          'Amount',
          'Status',
          'Updated At',
          'Metadata JSON',
        ],
      ],
    'Transactions!A1:T1': [transactionHeaders],
    'Categories!A1:F1': [
      [
        'Category ID',
        'Name',
        'Icon',
        'Color',
        'Category Budget',
        'Metadata JSON',
      ],
    ],
    'Budgets!A1:F1': [
      [
        'Daily Limit',
        'Monthly Limit',
        'Category Limits',
        'Notification Thresholds',
        'Month Overrides',
        'Metadata JSON',
      ],
    ],
    'Monthly Summary!A1:F1': [
      ['Month', 'Income', 'Expenses', 'Budget', 'Remaining', 'Savings'],
    ],
    'Savings Goals!A1:F1': [
      [
        'Goal ID',
        'Goal Name',
        'Target Amount',
        'Current Amount',
        'Target Date',
        'Metadata JSON',
      ],
    ],
    'Recurring Expenses!A1:F1': [
      [
        'Recurring ID',
        'Subscription Name',
        'Amount',
        'Frequency',
        'Upcoming Payment Date',
        'Metadata JSON',
      ],
    ],
  });
  Future<void> batchValues(
    String id,
    Map<String, List<List<Object?>>> ranges, {
    bool background = false,
  }) async {
    final items = ranges.entries.toList();
    for (var offset = 0; offset < items.length; offset += 200) {
      await request(
        'POST',
        'https://sheets.googleapis.com/v4/spreadsheets/$id/values:batchUpdate',
        body: {
          'valueInputOption': 'RAW',
          'data': [
            for (final r in items.skip(offset).take(200))
              {'range': r.key, 'values': r.value},
          ],
        },
        background: background,
      );
    }
  }

  List<Object?> row(Entry e) => [
    e.id,
    dayKey(e.date),
    e.date.toIso8601String().split('T')[1],
    moneyInput(e.amount),
    'INR',
    e.type,
    e.category,
    e.subcategory,
    e.merchant,
    e.description,
    e.method,
    maskAccount(e.account),
    e.reference,
    e.source,
    e.nature == 'unclassified'
        ? 'Unclassified'
        : e.essential
        ? 'Essential'
        : 'Non-essential',
    e.tags,
    e.deleted ? 'deleted' : e.status,
    e.created.toIso8601String(),
    e.updated.toIso8601String(),
    jsonEncode(e.toJson()..['receipt'] = ''),
  ];
  Entry fromRow(List<dynamic> row) {
    if (row.length < 19) {
      throw const FormatException('Transactions row has missing columns');
    }
    final base = row.length > 19 && '${row[19]}'.isNotEmpty
        ? Map<String, dynamic>.from(jsonDecode('${row[19]}') as Map)
        : <String, dynamic>{};
    final date = DateTime.parse('${row[1]}T${row[2]}');
    final amount = parseMoney('${row[3]}');
    return Entry.fromJson({
      ...base,
      'id': '${row[0]}',
      'date': date.toIso8601String(),
      'amount': amount,
      'type': '${row[5]}',
      'category': '${row[6]}',
      'subcategory': '${row[7]}',
      'merchant': '${row[8]}',
      'description': '${row[9]}',
      'method': '${row[10]}',
      'account': maskAccount('${row[11]}'),
      'reference': '${row[12]}',
      'source': '${row[13]}',
      'essential': '${row[14]}' == 'Essential',
      'tags': '${row[15]}',
      'status': '${row[16]}' == 'deleted' ? 'confirmed' : '${row[16]}',
      'deleted': '${row[16]}' == 'deleted',
      'created': '${row[17]}',
      'updated': '${row[18]}',
    });
  }

  String hash(Entry e) =>
      sha256.convert(utf8.encode(jsonEncode(row(e)))).toString();
  Future<void> sync({
    bool background = false,
    bool restore = false,
    bool automatic = false,
  }) async {
    if (store.demo) return;
    if (busy) {
      syncAgain = true;
      return;
    }
    final retry = DateTime.tryParse('${store.settings['syncRetryAt']}');
    if ((automatic || background) &&
        retry != null &&
        retry.isAfter(DateTime.now().toUtc())) {
      return;
    }
    final id = store.settings['spreadsheetId'] as String?;
    if (id == null || id.isEmpty) {
      throw StateError('Create or select a spreadsheet first');
    }
    busy = true;
    try {
      final result = await request(
        'GET',
        'https://sheets.googleapis.com/v4/spreadsheets/$id/values/Transactions!A2:T',
        background: background,
      );
      final remote = <String, (int, Entry)>{};
      final rows = result['values'] as List? ?? [];
      for (var i = 0; i < rows.length; i++) {
        final r = fromRow(List<dynamic>.from(rows[i] as List));
        if (remote.containsKey(r.id)) {
          throw StateError(
            'Duplicate transaction IDs found in Sheets. Reconcile duplicate rows before syncing.',
          );
        }
        remote[r.id] = (i + 2, r);
      }
      var next = rows.length + 2;
      final pending = store
          .list('queue')
          .where((q) => q['kind'] == 'entries')
          .map((q) => q['recordId'])
          .toSet();
      final ranges = <String, List<List<Object?>>>{};
      final uploaded = <Entry>[];
      for (final e
          in store.entries
              .where((e) => e.confirmed || e.deleted)
              .map((e) => e.copy())
              .toList()) {
        final r = remote[e.id];
        final base = store.documents['syncBase']?[e.id]?['hash'];
        if (r != null &&
            base != null &&
            hash(r.$2) != base &&
            hash(r.$2) != hash(e) &&
            pending.contains(e.id)) {
          await store.put('conflicts', e.id, {
            'local': e.toJson(),
            'remote': r.$2.toJson(),
          }, queue: false);
          continue;
        }
        if (r != null && !pending.contains(e.id)) {
          final remoteHash = hash(r.$2);
          if (remoteHash != hash(e)) {
            await store.save(r.$2..receipt = e.receipt, fromCloud: true);
          }
          if (base != remoteHash) {
            await store.put('syncBase', e.id, {
              'hash': remoteHash,
            }, queue: false);
          }
          continue;
        }
        if (r != null && base == null && hash(r.$2) != hash(e)) {
          await store.put('conflicts', e.id, {
            'local': e.toJson(),
            'remote': r.$2.toJson(),
          }, queue: false);
          continue;
        }
        final number = r?.$1 ?? next++;
        ranges['Transactions!A$number:T$number'] = [row(e)];
        uploaded.add(e.copy());
      }
      final localIds = store.entries.map((e) => e.id).toSet();
      for (final r in remote.values) {
        if (!localIds.contains(r.$2.id)) {
          await store.save(r.$2, fromCloud: true);
          await store.put('syncBase', r.$2.id, {
            'hash': hash(r.$2),
          }, queue: false);
        }
      }
      await restoreSupportingTabs(id, background: background);
      await syncFeatureTabs(id, background: background);
      await store.migrateLegacyCashMovements();
      if (restore) {
        final preferences = store.documents['preferences']?['main'];
        if (preferences != null &&
            preferences['deleted'] != true &&
            preferences['values'] is Map) {
          final values = preferences['values'] as Map;
          await store.updateSettings({
            for (final k in backedUpPreferenceKeys)
              if (values.containsKey(k)) k: values[k],
          });
        }
      }
      final stats = store.stats();
      ranges['Categories!A2:F${store.list('categories').length + 1}'] = [
        for (final c in store.list('categories'))
          [
            c['id'],
            c['name'],
            c['icon'],
            c['color'],
            store.budgets.categories[c['id']] ?? 0,
            jsonEncode(c),
          ],
      ];
      ranges['Budgets!A2:F2'] = [
        [
          moneyInput(store.budgets.daily),
          moneyInput(store.budgets.monthly),
          jsonEncode(store.budgets.categories),
          jsonEncode(store.budgets.thresholds),
          jsonEncode(store.budgets.months),
          jsonEncode(
            store.documents['budgets']?['main'] ?? store.budgets.toJson(),
          ),
        ],
      ];
      // One summary row per calendar month; stable positions make retries idempotent.
      final summaryRow = (stats.now.year - 2020) * 12 + stats.now.month + 1;
      ranges['Monthly Summary!A$summaryRow:F$summaryRow'] = [
        [
          monthKey(stats.now),
          moneyInput(stats.income),
          moneyInput(stats.monthlySpent),
          moneyInput(store.budgets.monthLimit(stats.now)),
          moneyInput(stats.remaining),
          moneyInput(stats.income - stats.monthlySpent),
        ],
      ];
      for (final pair in [
        ('goals', 'Savings Goals'),
        ('recurring', 'Recurring Expenses'),
      ]) {
        final docs = store.list(pair.$1);
        if (docs.isNotEmpty) {
          ranges['${pair.$2}!A2:F${docs.length + 1}'] = [
            for (final d in docs)
              pair.$1 == 'goals'
                  ? [
                      d['id'],
                      d['name'],
                      moneyInput(d['target'] as int),
                      moneyInput(d['saved'] as int),
                      d['date'],
                      jsonEncode(d),
                    ]
                  : [
                      d['id'],
                      d['name'],
                      moneyInput(d['amount'] as int),
                      d['frequency'],
                      d['next'],
                      jsonEncode(d),
                    ],
          ];
        }
      }
      final supportingSnapshot = {
        for (final kind in ['categories', 'budgets', 'goals', 'recurring'])
          for (final doc in store.list(kind))
            '$kind:${doc['id']}': docHash(doc),
      };
      if (ranges.isNotEmpty) {
        await batchValues(id, ranges, background: background);
      }
      final currentById = {for (final e in store.entries) e.id: e};
      for (final e in uploaded) {
        await store.put('syncBase', e.id, {'hash': hash(e)}, queue: false);
        final current = currentById[e.id];
        if (current != null && hash(current) == hash(e)) {
          await store.remove('queue', 'entries:${e.id}');
        }
      }
      for (final q
          in store
              .list('queue')
              .where((q) => q['kind'] != 'entries')
              .toList()) {
        final data = store.documents[q['kind']]?[q['recordId']];
        final uploadedHash = supportingSnapshot[q['id']];
        if (uploadedHash != null) {
          await store.put('docBase', q['id'] as String, {
            'hash': uploadedHash,
          }, queue: false);
        }
        if (data != null && uploadedHash == docHash(data)) {
          await store.remove('queue', q['id'] as String);
        }
      }
      await store.updateSettings({
        'lastSync': DateTime.now().toUtc().toIso8601String(),
        'syncError': '',
        'syncRetryAt': null,
        'syncFailures': 0,
      });
    } catch (error) {
      final failures = (store.settings['syncFailures'] as int? ?? 0) + 1;
      await store.updateSettings({
        'syncFailures': failures,
        'syncRetryAt': DateTime.now()
            .toUtc()
            .add(
              Duration(
                seconds: math.min(900, 15 * (1 << math.min(failures, 6))),
              ),
            )
            .toIso8601String(),
        'syncError': error is StateError
            ? error.message
            : 'Synchronization failed. Check network and retry.',
      });
      for (final q in store.list('queue').toList()) {
        await store.put('queue', q['id'] as String, {
          ...q,
          'attempts': (q['attempts'] as int? ?? 0) + 1,
          'error': 'Retry required',
        }, queue: false);
      }
      rethrow;
    } finally {
      busy = false;
      if (syncAgain) {
        syncAgain = false;
        unawaited(
          sync(
            background: background,
            automatic: true,
          ).catchError((Object _) {}),
        );
      }
    }
  }

  String docHash(Map<String, dynamic> value) {
    value = {...value}..remove('imageId');
    Object? canonical(Object? v) {
      if (v is Map) {
        final keys = v.keys.map((k) => k.toString()).toList()..sort();
        return {for (final k in keys) k: canonical(v[k])};
      }
      if (v is List) return v.map(canonical).toList();
      return v;
    }

    return sha256.convert(utf8.encode(jsonEncode(canonical(value)))).toString();
  }

  String? featureTabsReady;
  Future<void> syncFeatureTabs(String id, {bool background = false}) async {
    if (featureTabsReady != id) {
      final metadata = await request(
        'GET',
        'https://sheets.googleapis.com/v4/spreadsheets/$id?fields=sheets.properties',
        background: background,
      );
      final names = (metadata['sheets'] as List? ?? [])
          .map((s) => (s as Map)['properties']['title'])
          .toSet();
      final missing = featureSheets.values
          .where((t) => !names.contains(t))
          .toList();
      if (missing.isNotEmpty) {
        await request(
          'POST',
          'https://sheets.googleapis.com/v4/spreadsheets/$id:batchUpdate',
          background: background,
          body: {
            'requests': [
              for (final tab in missing)
                {
                  'addSheet': {
                    'properties': {'title': tab},
                  },
                },
            ],
          },
        );
        await batchValues(id, {
          for (final tab in missing)
            '$tab!A1:F1': [
              [
                'Record ID',
                'Name / Date',
                'Amount',
                'Status',
                'Updated At',
                'Metadata JSON',
              ],
            ],
        }, background: background);
      }
      featureTabsReady = id;
    }
    final ranges = <String, List<List<Object?>>>{};
    final snapshot = <String, String>{};
    for (final pair in featureSheets.entries) {
      final response = await request(
        'GET',
        'https://sheets.googleapis.com/v4/spreadsheets/$id/values/${Uri.encodeComponent("'${pair.value}'!A2:F")}',
        background: background,
      );
      final rows = response['values'] as List? ?? [];
      final positions = <String, int>{};
      for (var i = 0; i < rows.length; i++) {
        final cells = List<dynamic>.from(rows[i] as List);
        if (cells.isEmpty || '${cells[0]}'.isEmpty) continue;
        final rid = '${cells[0]}';
        if (positions.containsKey(rid)) {
          throw StateError(
            'Duplicate IDs in ${pair.value}; review this sheet before syncing.',
          );
        }
        positions[rid] = i + 2;
        if (cells.length < 6 || '${cells[5]}'.isEmpty) continue;
        final data = Map<String, dynamic>.from(jsonDecode('${cells[5]}') as Map)
          ..['id'] = rid;
        final key = '${pair.key}:$rid';
        final local = store.documents[pair.key]?[rid];
        final pending = store.documents['queue']?.containsKey(key) == true;
        final remoteHash = docHash(data);
        if (local != null &&
            pending &&
            remoteHash != docHash(local) &&
            store.documents['docBase']?[key]?['hash'] != remoteHash) {
          await store.put('conflicts', key, {
            'kind': pair.key,
            'recordId': rid,
            'local': local,
            'remote': data,
          }, queue: false);
          throw StateError(
            'External ${pair.value} changes need conflict review.',
          );
        }
        if (!pending) {
          await store.put(pair.key, rid, {
            ...data,
            if (local?['imageId'] != null) 'imageId': local!['imageId'],
          }, queue: false);
        }
        await store.put('docBase', key, {'hash': remoteHash}, queue: false);
      }
      var next = rows.length + 2;
      for (final doc in store.list(pair.key)) {
        final rid = doc['id'] as String;
        final key = '${pair.key}:$rid';
        if (positions.containsKey(rid) &&
            store.documents['docBase']?[key]?['hash'] == docHash(doc) &&
            store.documents['queue']?.containsKey(key) != true) {
          continue;
        }
        final row = positions[rid] ?? next++;
        final public = {...doc}..remove('imageId');
        ranges["'${pair.value}'!A$row:F$row"] = [
          [
            rid,
            doc['name'] ?? doc['date'] ?? rid,
            moneyInput(
              doc['amount'] as int? ?? doc['openingBalance'] as int? ?? 0,
            ),
            doc['deleted'] == true ? 'deleted' : doc['status'] ?? '',
            doc['updated'] ?? '',
            jsonEncode(public),
          ],
        ];
        snapshot['${pair.key}:$rid'] = docHash(doc);
      }
    }
    if (ranges.isNotEmpty) {
      await batchValues(id, ranges, background: background);
    }
    for (final item in snapshot.entries) {
      final split = item.key.indexOf(':');
      final kind = item.key.substring(0, split),
          rid = item.key.substring(split + 1);
      await store.put('docBase', item.key, {'hash': item.value}, queue: false);
      final current = store.documents[kind]?[rid];
      if (current != null && docHash(current) == item.value) {
        await store.remove('queue', item.key);
      }
    }
  }

  Future<void> restoreSupportingTabs(
    String id, {
    bool background = false,
  }) async {
    for (final pair in [
      ('categories', 'Categories'),
      ('goals', 'Savings Goals'),
      ('recurring', 'Recurring Expenses'),
      ('budgets', 'Budgets'),
    ]) {
      final response = await request(
        'GET',
        'https://sheets.googleapis.com/v4/spreadsheets/$id/values/${Uri.encodeComponent('${pair.$2}!A2:F')}',
        background: background,
      );
      for (final raw in response['values'] as List? ?? []) {
        final cells = List<dynamic>.from(raw as List);
        if (cells.length < 6 || '${cells[5]}'.isEmpty) continue;
        final data = Map<String, dynamic>.from(
          jsonDecode('${cells[5]}') as Map,
        );
        final kind = pair.$1;
        if (kind == 'categories') {
          data.addAll({
            'name': '${cells[1]}',
            'icon': '${cells[2]}',
            'color': int.tryParse('${cells[3]}') ?? data['color'],
          });
        }
        if (kind == 'goals') {
          data.addAll({
            'name': '${cells[1]}',
            'target': parseMoney('${cells[2]}'),
            'saved': '${cells[3]}' == '0.00' || '${cells[3]}' == '0'
                ? 0
                : parseMoney('${cells[3]}'),
            'date': '${cells[4]}',
          });
        }
        if (kind == 'recurring') {
          data.addAll({
            'name': '${cells[1]}',
            'amount': parseMoney('${cells[2]}'),
            'frequency': '${cells[3]}',
            'next': '${cells[4]}',
          });
        }
        if (kind == 'budgets') {
          data.addAll({
            'daily': parseMoney('${cells[0]}'),
            'monthly': parseMoney('${cells[1]}'),
            'categories': jsonDecode('${cells[2]}'),
            'thresholds': jsonDecode('${cells[3]}'),
            'months': jsonDecode('${cells[4]}'),
          });
        }
        final recordId = kind == 'budgets' ? 'main' : data['id'] as String;
        data['id'] = recordId;
        final key = '$kind:$recordId';
        final local = store.documents[kind]?[recordId];
        final pending = store.documents['queue']?.containsKey(key) == true;
        final base = store.documents['docBase']?[key]?['hash'];
        final hash = docHash(data);
        if (local != null &&
            pending &&
            hash != docHash(local) &&
            (base == null || base != hash)) {
          await store.put('conflicts', key, {
            'kind': kind,
            'recordId': recordId,
            'local': local,
            'remote': data,
          }, queue: false);
          throw StateError(
            'External $kind changes need conflict review before synchronization.',
          );
        }
        if (!pending) {
          await store.put(kind, recordId, data, queue: false);
          if (kind == 'budgets') {
            store.budgets = BudgetSettings.fromJson(data);
            store.refresh();
          }
        }
        await store.put('docBase', key, {'hash': hash}, queue: false);
      }
    }
  }

  Future<void> resolve(String id, {required bool useRemote}) async {
    final conflict = store.documents['conflicts']?[id];
    if (conflict == null) return;
    if (conflict['kind'] is String) {
      final kind = conflict['kind'] as String;
      final recordId = conflict['recordId'] as String;
      final remote = Map<String, dynamic>.from(conflict['remote'] as Map);
      await store.put('docBase', id, {'hash': docHash(remote)}, queue: false);
      final chosen = Map<String, dynamic>.from(
        conflict[useRemote ? 'remote' : 'local'] as Map,
      );
      await store.put(kind, recordId, chosen, queue: !useRemote);
      if (kind == 'budgets') {
        store.budgets = BudgetSettings.fromJson(chosen);
        store.refresh();
      }
      if (useRemote) await store.remove('queue', id);
      await store.remove('conflicts', id);
      return;
    }

    final remote = Entry.fromJson(
      Map<String, dynamic>.from(conflict['remote'] as Map),
    );
    await store.put('syncBase', id, {'hash': hash(remote)}, queue: false);
    await store.save(
      Entry.fromJson(
        Map<String, dynamic>.from(
          conflict[useRemote ? 'remote' : 'local'] as Map,
        ),
      ),
      fromCloud: useRemote,
    );
    if (useRemote) await store.remove('queue', 'entries:$id');
    await store.remove('conflicts', id);
  }

  Future<void> scanGmail({int days = 7, bool background = false}) async {
    if (store.settings['gmailEnabled'] != true) {
      throw StateError('Connect Google with optional Gmail permission first');
    }
    final filters =
        store.settings['gmailQuery'] as String? ??
        '(subject:(debited OR transaction OR receipt OR refund OR payment) OR from:(hdfcbank.net OR icicibank.com OR sbi.co.in))';
    final query = 'newer_than:${days}d $filters';
    String? page;
    do {
      final uri = Uri.https(
        'gmail.googleapis.com',
        '/gmail/v1/users/me/messages',
        {'q': query, 'maxResults': '100', 'pageToken': ?page},
      );
      final list = await request('GET', uri.toString(), background: background);
      for (final m in list['messages'] as List? ?? []) {
        final message = await request(
          'GET',
          'https://gmail.googleapis.com/gmail/v1/users/me/messages/${m['id']}?format=full',
          background: background,
        );
        final payload = Map<String, dynamic>.from(
          message['payload'] as Map? ?? {},
        );
        final headers = payload['headers'] as List? ?? [];
        String header(String name) =>
            headers
                .where(
                  (h) => '${h['name']}'.toLowerCase() == name.toLowerCase(),
                )
                .map((h) => '${h['value']}')
                .firstOrNull ??
            '';
        final bodyText = emailText(payload);
        final timestamp = int.tryParse('${message['internalDate']}');
        final received = timestamp == null
            ? indiaNow()
            : indiaWallTime(
                DateTime.fromMillisecondsSinceEpoch(timestamp, isUtc: true),
              );
        final parsed = EmailTransactionParser().parse(
          subject: header('Subject'),
          body: bodyText,
          sender: header('From'),
          receivedAt: received,
        );
        if (parsed != null) {
          final entry = parsed.toEntry(source: 'email', sourceId: '${m['id']}');
          entry.category = store.suggest(entry.merchant);
          await store.ingest(entry, notify: true);
        }
      }
      page = list['nextPageToken'] as String?;
    } while (page != null);
    await store.updateSettings({
      'lastEmailScan': DateTime.now().toUtc().toIso8601String(),
    });
  }

  static String emailText(Map<String, dynamic> payload) {
    final parts = payload['parts'] as List? ?? [];
    final body = payload['body'] as Map?;
    final data = body?['data'] as String?;
    var text = '';
    if (data != null) {
      try {
        text = utf8
            .decode(
              base64Url.decode(base64Url.normalize(data)),
              allowMalformed: true,
            )
            .replaceAll(RegExp(r'<[^>]*>'), ' ')
            .replaceAll('&nbsp;', ' ');
      } on FormatException {
        text = '';
      }
    }
    return '$text ${parts.map((p) => emailText(Map<String, dynamic>.from(p as Map))).join(' ')}';
  }

  void dispose() => client.close();
}
