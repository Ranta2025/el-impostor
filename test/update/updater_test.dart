import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/update/updater.dart';

const _apk =
    'https://github.com/Ranta2025/el-impostor/releases/download/v0.2.0/el-impostor.apk';

String _manifest(Map<String, Object?> overrides) => jsonEncode({
  'versionName': '0.2.0',
  'versionCode': 2,
  'apkUrl': _apk,
  'sha256': 'a' * 64,
  'notes': 'Nuevas categorías',
  ...overrides,
});

void main() {
  group('UpdateInfo.parse (S14)', () {
    test('reads a valid manifest', () {
      final info = UpdateInfo.parse(_manifest({}));
      expect(info.versionName, '0.2.0');
      expect(info.versionCode, 2);
      expect(info.apkUrl, Uri.parse(_apk));
      expect(info.sha256, 'a' * 64);
      expect(info.notes, 'Nuevas categorías');
    });

    test('is newer only when its version code is higher', () {
      final info = UpdateInfo.parse(_manifest({}));
      expect(
        info.isNewerThan(const AppVersion(name: '0.1.0', code: 1)),
        isTrue,
      );
      expect(
        info.isNewerThan(const AppVersion(name: '0.2.0', code: 2)),
        isFalse,
      );
      expect(
        info.isNewerThan(const AppVersion(name: '0.3.0', code: 3)),
        isFalse,
      );
    });

    test(
      'rejects malformed manifests and APKs outside the project releases',
      () {
        for (final bad in [
          'no es json',
          '[]',
          _manifest({'versionCode': '2'}),
          _manifest({'versionName': null}),
          _manifest({'sha256': 'abc'}),
          _manifest({
            'apkUrl': 'http://github.com/Ranta2025/el-impostor/releases/download/v0.2.0/x.apk',
          }),
          _manifest({
            'apkUrl': 'https://evil.example/Ranta2025/el-impostor/releases/download/x.apk',
          }),
          _manifest({
            'apkUrl': 'https://github.com/otro/repo/releases/download/v1/x.apk',
          }),
        ]) {
          expect(
            () => UpdateInfo.parse(bad),
            throwsFormatException,
            reason: bad,
          );
        }
      },
    );
  });

  group('downloadVerified (S14)', () {
    late HttpServer server;
    late Directory dir;
    final body = utf8.encode('apk bytes ' * 1000);

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        request.response
          ..contentLength = body.length
          ..add(body);
        request.response.close();
      });
      dir = await Directory.systemTemp.createTemp('impostor_update_test');
    });

    tearDown(() async {
      await server.close(force: true);
      await dir.delete(recursive: true);
    });

    Uri url() => Uri.parse('http://127.0.0.1:${server.port}/app.apk');

    test(
      'keeps the file and reports progress when the SHA-256 matches',
      () async {
        final target = File('${dir.path}/app.apk');
        final progress = <double>[];
        await downloadVerified(
          HttpClient(),
          url(),
          target,
          sha256.convert(body).toString(),
          onProgress: progress.add,
        );
        expect(await target.readAsBytes(), body);
        expect(progress.last, 1.0);
      },
    );

    test(
      'deletes the file and fails when the SHA-256 does not match',
      () async {
        final target = File('${dir.path}/app.apk');
        await expectLater(
          downloadVerified(HttpClient(), url(), target, 'b' * 64),
          throwsA(isA<UpdateException>()),
        );
        expect(target.existsSync(), isFalse);
      },
    );

    test(
      'deletes the partial file when the connection drops mid-download',
      () async {
        await server.close(force: true);
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((request) async {
          final socket = await request.response.detachSocket(writeHeaders: false);
          socket.write(
            'HTTP/1.1 200 OK\r\nContent-Length: ${body.length * 4}\r\nConnection: close\r\n\r\n',
          );
          socket.add(body);
          await socket.flush();
          socket.destroy();
        });
        final target = File('${dir.path}/app.apk');
        await expectLater(
          downloadVerified(
            HttpClient(),
            url(),
            target,
            sha256.convert(body).toString(),
          ),
          throwsA(isA<UpdateException>()),
        );
        expect(target.existsSync(), isFalse);
      },
    );

    test(
      'reports unknown length as -1 when the server sends no Content-Length',
      () async {
        await server.close(force: true);
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((request) {
          request.response.write('part');
          request.response.flush().then((_) => request.response.close());
        });
        final target = File('${dir.path}/app.apk');
        final progress = <double>[];
        await downloadVerified(
          HttpClient(),
          url(),
          target,
          sha256.convert(utf8.encode('part')).toString(),
          onProgress: progress.add,
        );
        expect(progress, contains(-1));
        expect(progress.last, 1.0);
      },
    );
  });
}
