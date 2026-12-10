import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Minimal Agnes AI chat client (OpenAI-compatible Chat Completions).
/// Every failure returns null so callers fall back to built-in lines.
class AgnesClient {
  AgnesClient({
    this.baseUrl = 'https://apihub.agnes-ai.com/v1',
    this.model = 'agnes-3.0-flash',
    this.timeout = const Duration(seconds: 15),
  });

  final String baseUrl;
  final String model;
  final Duration timeout;

  Future<String?> complete({
    required String apiKey,
    required String system,
    required String user,
    int maxTokens = 90,
    double temperature = 0.8,
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client
          .postUrl(Uri.parse('$baseUrl/chat/completions'))
          .timeout(timeout);
      req.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $apiKey')
        ..contentType = ContentType.json;
      req.write(
        jsonEncode({
          'model': model,
          'max_tokens': maxTokens,
          'temperature': temperature,
          'messages': [
            {'role': 'system', 'content': system},
            {'role': 'user', 'content': user},
          ],
        }),
      );
      final res = await req.close().timeout(timeout);
      final body = await res.transform(utf8.decoder).join().timeout(timeout);
      if (res.statusCode != 200) {
        debugPrint('Agnes ${res.statusCode}');
        return null;
      }
      final json = jsonDecode(body) as Map<String, dynamic>;
      final choices = json['choices'] as List?;
      if (choices == null || choices.isEmpty) return null;
      final msg = (choices.first as Map)['message'] as Map?;
      final text = msg?['content'];
      return text is String ? text : null;
    } catch (e) {
      debugPrint('Agnes request failed: ${e.runtimeType}');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// True if [apiKey] is accepted, false if rejected, null if unreachable.
  Future<bool?> verify(String apiKey) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client
          .getUrl(Uri.parse('$baseUrl/models'))
          .timeout(timeout);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
      final res = await req.close().timeout(timeout);
      await res.drain<void>();
      if (res.statusCode == 200) return true;
      if (res.statusCode == 401 || res.statusCode == 403) return false;
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
