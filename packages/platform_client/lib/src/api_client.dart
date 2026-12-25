import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'app_config.dart';

class ClientFailure implements Exception {
  ClientFailure(this.message, {this.status, this.code});

  final String message;
  final int? status;
  final String? code;

  static String messageFor(Object error) {
    if (error is ClientFailure) return error.message;
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'email-already-in-use' => 'Email này đã có tài khoản.',
        'invalid-email' => 'Email không hợp lệ.',
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' => 'Email hoặc mật khẩu chưa đúng.',
        'weak-password' => 'Hãy chọn mật khẩu ít nhất 6 ký tự.',
        'user-disabled' => 'Tài khoản Firebase đã bị vô hiệu hóa.',
        'too-many-requests' =>
          'Bạn đã thử quá nhiều lần. Vui lòng thử lại sau.',
        'network-request-failed' => 'Không kết nối được Firebase.',
        'operation-not-allowed' =>
          'Phương thức đăng nhập này chưa được bật trong Firebase.',
        'popup-blocked' =>
          'Hãy cho phép trình duyệt mở cửa sổ đăng nhập Google rồi thử lại.',
        'popup-closed-by-user' || 'cancelled-popup-request' =>
          'Cửa sổ đăng nhập Google đã đóng. Bạn có thể thử lại.',
        'unauthorized-domain' =>
          'Miền hiện tại chưa nằm trong Authorized domains của Firebase.',
        'account-exists-with-different-credential' =>
          'Hãy đăng nhập bằng phương thức đã dùng để đăng ký email này.',
        _ => 'Firebase chưa hoàn tất yêu cầu. Vui lòng thử lại.',
      };
    }
    return 'Không thể hoàn tất yêu cầu. Vui lòng thử lại.';
  }

  static ClientFailure fromDio(DioException error) {
    final body = error.response?.data;
    if (body is Map && body['message'] is String) {
      final fields = body['fieldErrors'];
      final message = fields is Map && fields.isNotEmpty
          ? fields.values.first.toString()
          : body['message'] as String;
      return ClientFailure(
        message,
        status: error.response?.statusCode,
        code: body['code'] as String?,
      );
    }
    final status = error.response?.statusCode;
    return ClientFailure(
      status == null
          ? 'Không kết nối được backend. Kiểm tra địa chỉ API và thử lại.'
          : 'Backend trả về lỗi HTTP $status.',
      status: status,
    );
  }
}

class PlatformClient {
  PlatformClient(this.auth) : _http = _newDio();

  final FirebaseAuth auth;
  final Dio _http;

  static Dio _newDio() => Dio(
    BaseOptions(
      baseUrl: AppConfig.apiUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 25),
    ),
  );

  static Future<bool> backendHealthy() async {
    final client = _newDio();
    try {
      final result = await client.get<Map<String, dynamic>>('/actuator/health');
      return result.data?['status'] == 'UP';
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) => _request(
    (options) => _http.get(path, queryParameters: query, options: options),
  );

  Future<List<Map<String, dynamic>>> getList(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final values = await _request<List<dynamic>>(
      (options) => _http.get(path, queryParameters: query, options: options),
    );
    return values.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> post(
    String path, [
    Map<String, dynamic>? data,
  ]) => _request((options) => _http.post(path, data: data, options: options));

  Future<Map<String, dynamic>> postWithLongTimeout(
    String path,
    Map<String, dynamic> data,
  ) => _request(
    (options) => _http.post(
      path,
      data: data,
      options: options.copyWith(receiveTimeout: const Duration(seconds: 55)),
    ),
  );

  Future<void> postAction(String path, [Map<String, dynamic>? data]) async {
    await _request<void>(
      (options) => _http.post(path, data: data, options: options),
    );
  }

  Future<List<Map<String, dynamic>>> patchList(
    String path,
    Map<String, dynamic> data,
  ) async {
    final values = await _request<List<dynamic>>(
      (options) => _http.patch(path, data: data, options: options),
    );
    return values.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> syncAccount() =>
      _request((options) => _http.post('/api/v1/auth/sync', options: options));

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> data) =>
      _request((options) => _http.patch(path, data: data, options: options));

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> data) =>
      _request((options) => _http.put(path, data: data, options: options));

  Future<void> delete(String path) async {
    await _request<void>((options) => _http.delete(path, options: options));
  }

  Future<Uint8List> image(String id) => imageAt('/api/v1/media/$id/content');

  Future<Uint8List> imageAt(String path) => getBytes(path);

  Future<Uint8List> getBytes(String path, {Map<String, dynamic>? query}) async {
    final bytes = await _request<List<int>>(
      (options) => _http.get(
        path,
        queryParameters: query,
        options: options.copyWith(responseType: ResponseType.bytes),
      ),
    );
    return Uint8List.fromList(bytes);
  }

  Future<Uint8List> postBytes(String path, Map<String, dynamic> data) async {
    final bytes = await _request<List<int>>(
      (options) => _http.post(
        path,
        data: data,
        options: options.copyWith(responseType: ResponseType.bytes),
      ),
    );
    return Uint8List.fromList(bytes);
  }

  Future<Map<String, dynamic>> uploadWav(
    String path,
    Uint8List data,
    String filename, {
    required int version,
  }) => _request(
    (options) => _http.post(
      path,
      queryParameters: {'version': version},
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(
          data,
          filename: filename,
          contentType: DioMediaType('audio', 'wav'),
        ),
      }),
      options: options,
    ),
  );

  Future<Map<String, dynamic>> uploadAvatar(Uint8List bytes, String filename) =>
      uploadImage(bytes, filename, purpose: 'AVATAR');

  Future<Map<String, dynamic>> postFile(
    String path,
    Uint8List bytes,
    String filename, {
    Map<String, dynamic>? query,
  }) => _request(
    (options) => _http.post(
      path,
      queryParameters: query,
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      }),
      options: options,
    ),
  );

  Future<Map<String, dynamic>> uploadImage(
    Uint8List bytes,
    String filename, {
    required String purpose,
  }) =>
      postImage('/api/v1/media', bytes, filename, query: {'purpose': purpose});

  Future<Map<String, dynamic>> postImage(
    String path,
    Uint8List bytes,
    String filename, {
    Map<String, dynamic>? query,
  }) => _request(
    (options) => _http.post(
      path,
      queryParameters: query,
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(
          bytes,
          filename: filename,
          contentType: DioMediaType(
            'image',
            filename.toLowerCase().endsWith('.png') ? 'png' : 'jpeg',
          ),
        ),
      }),
      options: options,
    ),
  );

  Future<T> _request<T>(
    Future<Response<T>> Function(Options) request, {
    bool retryAuth = true,
  }) async {
    final user = auth.currentUser;
    if (user == null) {
      throw ClientFailure('Bạn cần đăng nhập.', status: 401);
    }

    Future<T> send(bool refresh) async {
      final token = await user.getIdToken(refresh);
      if (token == null || auth.currentUser?.uid != user.uid) {
        throw ClientFailure('Phiên đăng nhập đã thay đổi.', status: 401);
      }
      final response = await request(
        Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return response.data as T;
    }

    try {
      return await send(false);
    } on DioException catch (error) {
      if (!retryAuth || error.response?.statusCode != 401) {
        throw ClientFailure.fromDio(error);
      }
      try {
        return await send(true);
      } on DioException catch (retryError) {
        throw ClientFailure.fromDio(retryError);
      }
    }
  }
}
