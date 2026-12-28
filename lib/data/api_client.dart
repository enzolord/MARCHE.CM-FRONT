import 'dart:convert';

import 'package:http/http.dart' as http;

/// Erreur renvoyée par l'API (message en français prêt à afficher).
class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => message;
}

/// Client HTTP de l'API MARCHE.CM (NestJS).
///
/// Activé en compilant l'application avec
/// `--dart-define=API_URL=https://api.exemple.cm` ; sans cette option,
/// l'application fonctionne avec les données de démonstration.
class ApiClient {
  ApiClient(String baseUrl, {http.Client? client})
      : base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl,
        _http = client ?? http.Client();

  static const configuredUrl = String.fromEnvironment('API_URL');

  final String base;
  final http.Client _http;
  String? token;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> post(String path, [Map<String, Object?>? body]) => _send('POST', path, body);
  Future<dynamic> put(String path, Map<String, Object?> body) => _send('PUT', path, body);

  Future<dynamic> _send(String method, String path, [Map<String, Object?>? body]) async {
    final uri = Uri.parse('$base$path');
    final payload = body == null ? null : jsonEncode(body..removeWhere((_, v) => v == null));
    final http.Response res;
    try {
      final Future<http.Response> call = switch (method) {
        'GET' => _http.get(uri, headers: _headers),
        'PUT' => _http.put(uri, headers: _headers, body: payload),
        _ => _http.post(uri, headers: _headers, body: payload),
      };
      res = await call.timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ApiException(0, 'Serveur injoignable. Vérifiez votre connexion.');
    }
    final text = utf8.decode(res.bodyBytes);
    final data = text.isEmpty ? null : jsonDecode(text);
    if (res.statusCode >= 400) {
      var message = 'Erreur ${res.statusCode}';
      if (data is Map && data['message'] != null) {
        final m = data['message'];
        message = m is List ? m.join('\n') : '$m';
      }
      throw ApiException(res.statusCode, message);
    }
    return data;
  }
}
