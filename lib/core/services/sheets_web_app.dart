import 'dart:convert';

import 'package:http/http.dart' as http;

/// Apps Script adapter for the existing Sheets synchronization protocol.
class SheetsWebApp {
  static Uri endpoint(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'script.google.com' ||
        !RegExp(r'^/macros/s/[A-Za-z0-9_-]+/exec$').hasMatch(uri.path) ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException(
        'Paste the deployed Apps Script web app URL ending in /exec.',
      );
    }
    return uri;
  }

  static Future<Map<String, dynamic>> call(
    http.Client client,
    String url,
    String key,
    Map<String, dynamic> payload,
  ) async {
    if (key.trim().length < 32) {
      throw const FormatException(
        'Enter the complete private sync key from the spreadsheet setup.',
      );
    }
    final request = http.Request('POST', endpoint(url))
      ..followRedirects = false
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({...payload, 'protocol': 1, 'key': key.trim()});
    var response = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 60)),
    );
    // ContentService returns a one-time GET URL. Never forward the key there.
    if (response.statusCode == 302 || response.statusCode == 303) {
      final location = Uri.tryParse(response.headers['location'] ?? '');
      if (location == null ||
          location.scheme != 'https' ||
          location.host != 'script.googleusercontent.com' ||
          location.userInfo.isNotEmpty) {
        throw StateError(
          'The web app requires Google sign-in. Deploy with access set to Anyone and execute as yourself.',
        );
      }
      response = await client
          .get(location)
          .timeout(const Duration(seconds: 60));
    }
    if (response.statusCode != 200) {
      throw StateError(
        'The Sheets web app could not respond (${response.statusCode}). Check deployment access and retry.',
      );
    }
    Map<String, dynamic> result;
    try {
      result = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw StateError(
        'This URL did not return the sync connector. Deploy the supplied script as a web app with access set to Anyone.',
      );
    }
    if (result['ok'] != true) {
      throw StateError(switch (result['code']) {
        'unauthorized' => 'The private sync key is incorrect. Copy it from Expense Tracker → Connection details in your spreadsheet.',
        'busy' => 'The spreadsheet is busy. Retry synchronization shortly.',
        'wrong_sheet' => 'This web app belongs to a different spreadsheet. Reconnect the correct web app.',
        _ => 'The Sheets connector could not finish. Run setupTemplate in Apps Script, check authorization, and deploy its latest version.',
      });
    }
    return Map<String, dynamic>.from(result['data'] as Map? ?? {});
  }
}
