import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/feedback/feedback.dart';
import 'package:impostor_app/update/updater.dart';

void main() {
  const version = AppVersion(name: '0.1.4', code: 5);

  test('posts through the site so it works without the relay domain (F12)', () {
    expect(feedbackRelayUrl, 'https://importor.vercel.app/api/feedback');
  });

  group('PlatformFeedback (S23)', () {
    late HttpServer server;
    late List<Map<String, Object?>> received;
    late String? contentType;
    int status = HttpStatus.created;
    String reply =
        '{"number":42,"url":"https://github.com/Ranta2025/el-impostor/issues/42"}';

    setUp(() async {
      received = [];
      status = HttpStatus.created;
      reply = '{"number":42,"url":"https://github.com/Ranta2025/el-impostor/issues/42"}';
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        contentType = request.headers.contentType?.mimeType;
        final body = await utf8.decoder.bind(request).join();
        received.add(jsonDecode(body) as Map<String, Object?>);
        request.response
          ..statusCode = status
          ..headers.contentType = ContentType.json
          ..write(reply);
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    PlatformFeedback client() => PlatformFeedback(
      endpoint: Uri.parse('http://127.0.0.1:${server.port}/issue'),
      deviceInfo: () async => 'Moto G · Android 14',
    );

    test(
      'posts the form fields with version and device, returns the issue',
      () async {
        final receipt = await client().submit(
          const FeedbackReport(
            kind: FeedbackKind.bug,
            message: 'Se cierra al votar',
            extra: 'Debería volver a la ronda',
            version: version,
          ),
        );
        expect(receipt.number, 42);
        expect(
          receipt.url.toString(),
          'https://github.com/Ranta2025/el-impostor/issues/42',
        );
        expect(received.single, {
          'kind': 'bug',
          'message': 'Se cierra al votar',
          'extra': 'Debería volver a la ronda',
          'appVersion': '0.1.4',
          'appCode': 5,
          'platform': 'Moto G · Android 14',
        });
        expect(contentType, 'application/json');
      },
    );

    test('sends improvement kind', () async {
      await client().submit(
        const FeedbackReport(
          kind: FeedbackKind.improvement,
          message: 'Más categorías',
          version: version,
        ),
      );
      expect(received.single['kind'], 'improvement');
      expect(received.single['extra'], '');
    });

    test(
      'maps rate limit, bad request and server failures to messages',
      () async {
        for (final entry in {
          HttpStatus.tooManyRequests:
              'Enviaste muchos reportes seguidos. Probá más tarde.',
          HttpStatus.badRequest: 'Revisá el texto e intentá de nuevo.',
          HttpStatus.internalServerError:
              'No se pudo enviar el reporte. Probá de nuevo.',
        }.entries) {
          status = entry.key;
          await expectLater(
            client().submit(
              const FeedbackReport(
                kind: FeedbackKind.bug,
                message: 'Se cierra al votar',
                version: version,
              ),
            ),
            throwsA(
              isA<FeedbackException>().having(
                (e) => e.message,
                'message',
                entry.value,
              ),
            ),
          );
        }
      },
    );

    test('rejects an invalid success response', () async {
      status = HttpStatus.created;
      reply = '{"number":"x"}';
      await expectLater(
        client().submit(
          const FeedbackReport(
            kind: FeedbackKind.bug,
            message: 'Se cierra al votar',
            version: version,
          ),
        ),
        throwsA(isA<FeedbackException>()),
      );
    });

    test('reports a connection failure', () async {
      final offline = client();
      await server.close(force: true);
      await expectLater(
        offline.submit(
          const FeedbackReport(
            kind: FeedbackKind.bug,
            message: 'Se cierra al votar',
            version: version,
          ),
        ),
        throwsA(
          isA<FeedbackException>().having(
            (e) => e.message,
            'message',
            'No se pudo enviar. Revisá tu conexión.',
          ),
        ),
      );
    });
  });
}
