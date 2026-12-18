import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

class BackendException implements Exception {
  BackendException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Calls to our Flask backend (AI features). Sends the user's Supabase access token.
class BackendApi {
  BackendApi({http.Client? client}) : _http = client ?? http.Client();

  final http.Client _http;

  Future<Map<String, dynamic>> post(String path, [Map<String, dynamic>? body]) async {
    final token = Supabase.instance.client.auth.currentSession?.accessToken;
    if (token == null) throw BackendException('Please sign in again.');
    final http.Response res;
    try {
      res = await _http
          .post(
            Uri.parse('${AppConfig.backendUrl}$path'),
            headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
            body: jsonEncode(body ?? const {}),
          )
          // The free Render server can take ~50 s to wake up, and AI replies take a while.
          .timeout(const Duration(seconds: 120));
    } catch (e) {
      throw BackendException('Could not reach the ResQLife server. Check your internet and try again.');
    }
    final data = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      throw BackendException((data['error'] as String?) ?? 'Server error (${res.statusCode})');
    }
    return data;
  }
}
