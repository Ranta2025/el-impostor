import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/feedback/feedback.dart';
import 'package:impostor_app/update/updater.dart';

void main() {
  const version = AppVersion(name: '0.1.2', code: 3);

  group('feedbackIssueUrl (S20)', () {
    test('builds a prefilled GitHub bug issue with app and device data', () {
      final url = buildFeedbackDraft(
        FeedbackKind.bug,
        version: version,
        platform: 'Xiaomi 2201117TY · Android 14',
      ).issueUrl;
      expect(url.scheme, 'https');
      expect(url.host, 'github.com');
      expect(url.path, '/Ranta2025/el-impostor/issues/new');
      expect(url.queryParameters['title'], '[Error] ');
      final body = url.queryParameters['body']!;
      expect(body, contains('### Qué pasó'));
      expect(body, contains('### Qué esperabas que pasara'));
      expect(body, contains('- App: 0.1.2 (3)'));
      expect(body, contains('- Equipo: Xiaomi 2201117TY · Android 14'));
    });

    test('builds a prefilled GitHub improvement issue', () {
      final body = buildFeedbackDraft(
        FeedbackKind.improvement,
        version: version,
      ).issueUrl.queryParameters;
      expect(body['title'], '[Mejora] ');
      expect(body['body'], contains('### Qué te gustaría mejorar'));
      expect(body['body'], contains('- App: 0.1.2 (3)'));
      expect(body['body'], isNot(contains('Equipo:')));
    });
  });
}
