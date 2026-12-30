import 'package:dio/dio.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

class _OkAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"ok":true}',
    200,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

class _TokenAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"access_token":"super-secret","expires_in":3600}',
    200,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

Dio _dio(HttpClientAdapter a) => Dio()
  ..httpClientAdapter = a
  ..interceptors.add(DevtoolsDioInterceptor());

void main() {
  setUp(() {
    Devtools.reset();
    Devtools.init();
  });
  tearDown(Devtools.reset);

  group('credentials never reach the inspector', () {
    test('a token posted in a JSON body is masked where it is stored', () async {
      final dio = _dio(_OkAdapter());
      await dio.post<dynamic>(
        'https://idp.test/token',
        data: <String, String>{'refresh_token': 'super-secret', 'client_id': 'app'},
      );
      final e = Devtools.network.entries.single;
      expect(e.requestBody, isNot(contains('super-secret')));
      expect(e.requestBody, contains('app'), reason: 'only the credential is hidden');
      dio.close();
    });

    test('and in a form-encoded body', () async {
      final dio = _dio(_OkAdapter());
      await dio.post<dynamic>(
        'https://idp.test/token',
        data: 'grant_type=refresh_token&refresh_token=super-secret',
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      expect(Devtools.network.entries.single.requestBody, isNot(contains('super-secret')));
      dio.close();
    });

    test('a token in the response is masked too', () async {
      final dio = _dio(_TokenAdapter());
      await dio.post<dynamic>('https://idp.test/token');
      expect(Devtools.network.entries.single.responseBody, isNot(contains('super-secret')));
      dio.close();
    });

    test('the cURL export carries the masked body, not the real one', () async {
      final dio = _dio(_OkAdapter());
      await dio.post<dynamic>(
        'https://idp.test/token',
        data: <String, String>{'refresh_token': 'super-secret'},
      );
      final curl = CurlBuilder.build(Devtools.network.entries.single);
      expect(curl, isNot(contains('super-secret')), reason: 'an export travels furthest of all');
      dio.close();
    });

    test('the crash report carries the masked body', () async {
      final dio = _dio(_OkAdapter());
      await dio.post<dynamic>(
        'https://idp.test/token',
        data: <String, String>{'refresh_token': 'super-secret'},
      );
      expect(Devtools.buildReport(), isNot(contains('super-secret')));
      dio.close();
    });

    test('an app can switch it off', () async {
      Devtools.reset();
      Devtools.init(const DevtoolsConfig(network: NetworkConfig(maskSensitiveBody: false)));
      final dio = _dio(_OkAdapter());
      await dio.post<dynamic>(
        'https://idp.test/token',
        data: <String, String>{'refresh_token': 'super-secret'},
      );
      expect(Devtools.network.entries.single.requestBody, contains('super-secret'));
      dio.close();
    });
  });
}
