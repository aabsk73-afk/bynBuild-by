import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

class FileItem {
  FileItem({
    required this.id,
    required this.name,
    required this.size,
    required this.uploadedAt,
  });

  final String id;
  final String name;
  final int size;
  final DateTime uploadedAt;

  factory FileItem.fromJson(Map<String, dynamic> j) => FileItem(
        id: j['id'] as String,
        name: j['name'] as String,
        size: (j['size'] as num).toInt(),
        uploadedAt: DateTime.parse(j['uploadedAt'] as String).toLocal(),
      );
}

class ApiClient {
  ApiClient(this.baseUrl);

  final String baseUrl;

  Uri downloadUri(String id) => Uri.parse('$baseUrl/api/files/$id/download');

  Future<List<FileItem>> listFiles() => _run(() async {
        final res = await http
            .get(Uri.parse('$baseUrl/api/files'))
            .timeout(const Duration(seconds: 20));
        _check(res);
        final list = jsonDecode(res.body) as List<dynamic>;
        return list
            .map((e) => FileItem.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  Future<FileItem> upload(String filePath, String fileName) => _run(() async {
        final req =
            http.MultipartRequest('POST', Uri.parse('$baseUrl/api/upload'));
        req.fields['name'] = fileName;
        req.files.add(await http.MultipartFile.fromPath(
          'file',
          filePath,
          filename: fileName,
        ));
        final streamed = await req.send().timeout(const Duration(minutes: 30));
        final res = await http.Response.fromStream(streamed);
        _check(res);
        return FileItem.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
      });

  void _check(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    var msg = 'خطأ من السيرفر (${res.statusCode})';
    try {
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      msg = (body['error'] as String?) ?? msg;
    } catch (_) {
      // الرد ليس JSON، نستخدم الرسالة الافتراضية
    }
    throw ApiException(msg);
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('تعذّر الاتصال بالسيرفر، تحقق من الإنترنت والرابط');
    }
  }
}
