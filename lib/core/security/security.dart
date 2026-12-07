import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../../shared/repositories/ledger_store.dart';

class AppSecurity {
  static const secure = FlutterSecureStorage();
  static String digest(String pin, String salt) {
    List<int> data = utf8.encode('$salt:$pin');
    for (var i = 0; i < 20000; i++) {
      data = sha256.convert(data).bytes;
    }
    return base64Encode(data);
  }

  static Future<void> setPin(String pin) async {
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      throw const FormatException('Use a six-digit PIN');
    }
    final random = Random.secure();
    final salt = base64Encode(List.generate(32, (_) => random.nextInt(256)));
    await secure.write(key: 'pin_salt', value: salt);
    await secure.write(key: 'pin_hash', value: digest(pin, salt));
  }

  static Future<bool> verify(String pin) async {
    final locked =
        int.tryParse(await secure.read(key: 'pin_locked_until') ?? '0') ?? 0;
    if (DateTime.now().millisecondsSinceEpoch < locked) {
      throw StateError('Too many attempts. Wait five minutes.');
    }
    final salt = await secure.read(key: 'pin_salt');
    final expected = await secure.read(key: 'pin_hash');
    if (salt == null || expected == null) return false;
    final actual = digest(pin, salt);
    var diff = actual.length ^ expected.length;
    for (var i = 0; i < actual.length && i < expected.length; i++) {
      diff |= actual.codeUnitAt(i) ^ expected.codeUnitAt(i);
    }
    if (diff == 0) {
      await secure.delete(key: 'pin_failures');
      return true;
    }
    final failures =
        (int.tryParse(await secure.read(key: 'pin_failures') ?? '0') ?? 0) + 1;
    await secure.write(key: 'pin_failures', value: '$failures');
    if (failures >= 5) {
      await secure.write(
        key: 'pin_locked_until',
        value:
            '${DateTime.now().add(const Duration(minutes: 5)).millisecondsSinceEpoch}',
      );
      await secure.delete(key: 'pin_failures');
    }
    return false;
  }
}

class SecurityGate extends StatefulWidget {
  const SecurityGate({super.key, required this.store, required this.child});
  final LedgerStore store;
  final Widget child;
  @override
  State<SecurityGate> createState() => _SecurityGateState();
}

class _SecurityGateState extends State<SecurityGate>
    with WidgetsBindingObserver {
  bool unlocked = false, busy = false;
  String error = '';
  final pin = TextEditingController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    pin.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !busy && mounted) {
      setState(() => unlocked = false);
    }
  }

  Future<void> unlock(bool biometric) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final ok = biometric
          ? await LocalAuthentication().authenticate(
              localizedReason: 'Unlock your private My Expense Tracker ledger',
              biometricOnly: true,
              persistAcrossBackgrounding: true,
            )
          : await AppSecurity.verify(pin.text);
      if (mounted) {
        setState(() {
          unlocked = ok;
          error = ok ? '' : 'Unable to unlock. Try again.';
          pin.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError
              ? e.message
              : 'Authentication unavailable. Use your PIN or device settings.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.store.demo ||
        unlocked ||
        widget.store.settings['pinEnabled'] != true &&
            widget.store.settings['biometric'] != true) {
      return widget.child;
    }
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 56),
                const SizedBox(height: 16),
                const Text('Unlock My Expense Tracker'),
                if (widget.store.settings['pinEnabled'] == true) ...[
                  TextField(
                    controller: pin,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Six-digit PIN',
                    ),
                    onSubmitted: (_) => unlock(false),
                  ),
                  FilledButton(
                    onPressed: busy ? null : () => unlock(false),
                    child: const Text('Unlock with PIN'),
                  ),
                ],
                if (widget.store.settings['biometric'] == true)
                  OutlinedButton(
                    onPressed: busy ? null : () => unlock(true),
                    child: const Text('Use biometrics'),
                  ),
                if (error.isNotEmpty)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
