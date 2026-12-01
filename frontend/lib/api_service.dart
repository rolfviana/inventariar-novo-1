import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiService {
  ApiService({http.Client? client})
      : _client = client ?? http.Client(),
        baseUrl = const String.fromEnvironment(
          'API_BASE_URL',
          defaultValue: 'http://127.0.0.1:5000',
        ).replaceFirst(RegExp(r'/+$'), '');

  final http.Client _client;
  final String baseUrl;
  String? token;

  Future<Map<String, dynamic>> _request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    late final Uri uri;
    try {
      uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
      if ((uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
        throw const FormatException('URL deve usar HTTP(S) e conter um host.');
      }
    } on FormatException {
      throw const ApiException(
        'API_BASE_URL inválida. Informe uma URL HTTP(S), por exemplo http://127.0.0.1:5000.',
      );
    }
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    late final http.Response response;
    try {
      final request = http.Request(method, uri)
        ..headers.addAll(headers)
        ..body = body == null ? '' : jsonEncode(body);
      response = await http.Response.fromStream(await _client.send(request));
    } on http.ClientException catch (error) {
      throw ApiException(
        'Não foi possível conectar à API Flask. Confira o endereço e se o backend está em execução. (${error.message})',
      );
    }

    Map<String, dynamic> data = {};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) data = decoded;
      } on FormatException {
        throw ApiException(
          'A API retornou uma resposta inválida (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = data['error'];
      var message = error is Map<String, dynamic>
          ? error['message']?.toString() ?? 'A API recusou a operação.'
          : 'A API recusou a operação.';
      final fields = error is Map<String, dynamic> ? error['fields'] : null;
      if (fields is Map<String, dynamic> && fields.isNotEmpty) {
        final details = fields.entries
            .map((entry) => '${entry.key}: ${entry.value}')
            .join(' · ');
        message = '$message $details';
      }
      throw ApiException(message, statusCode: response.statusCode);
    }
    return data;
  }

  Future<(String, InventariarUser)> authenticate({
    required String email,
    required String password,
    String? nome,
  }) async {
    final data = await _request(
      nome == null ? '/api/auth/login' : '/api/auth/register',
      method: 'POST',
      body: {
        'email': email,
        'password': password,
        if (nome != null) 'nome': nome,
      },
    );
    return (
      data['access_token'] as String,
      InventariarUser.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  Future<List<Equipment>> listEquipment({String query = ''}) async {
    final data = await _request(
      '/api/equipamentos',
      query: query.trim().isEmpty ? null : {'busca': query.trim()},
    );
    return (data['equipamentos'] as List<dynamic>)
        .map((item) => Equipment.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> createEquipment(Map<String, dynamic> fields) async {
    await _request('/api/equipamentos', method: 'POST', body: fields);
  }

  Future<void> updateEquipment(String id, Map<String, dynamic> fields) async {
    await _request('/api/equipamentos/$id', method: 'PUT', body: fields);
  }

  Future<void> deleteEquipment(String id) async {
    await _request('/api/equipamentos/$id', method: 'DELETE');
  }

  Future<void> moveEquipment(
    String id,
    Map<String, dynamic> fields,
  ) async {
    await _request(
      '/api/equipamentos/$id/movimentacoes',
      method: 'POST',
      body: fields,
    );
  }

  void close() => _client.close();
}
