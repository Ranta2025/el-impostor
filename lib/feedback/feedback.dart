import 'package:flutter/services.dart';

import '../update/updater.dart' show AppVersion;

/// GitHub new-issue page for this project (S20).
const feedbackIssuesUrl = 'https://github.com/Ranta2025/el-impostor/issues/new';

enum FeedbackKind { bug, improvement }

/// A failure the settings screen can explain to the player.
class FeedbackException implements Exception {
  const FeedbackException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Title and body prefilled in GitHub's new-issue form.
class FeedbackDraft {
  const FeedbackDraft({
    required this.kind,
    required this.title,
    required this.body,
  });

  final FeedbackKind kind;
  final String title;
  final String body;

  Uri get issueUrl =>
      Uri.parse(feedbackIssuesUrl)
          .replace(queryParameters: {'title': title, 'body': body});
}

FeedbackDraft buildFeedbackDraft(
  FeedbackKind kind, {
  required AppVersion version,
  String platform = '',
}) {
  final trimmedPlatform = platform.trim();
  final deviceLine = trimmedPlatform.isEmpty
      ? ''
      : '\n- Equipo: $trimmedPlatform';
  final data = '- App: ${version.name} (${version.code})$deviceLine';
  if (kind == FeedbackKind.bug) {
    return FeedbackDraft(
      kind: kind,
      title: '[Error] ',
      body:
          '### Qué pasó\n'
          '(Describí el error y qué estabas haciendo)\n\n'
          '### Qué esperabas que pasara\n'
          '(...)\n\n'
          '### Datos\n'
          '$data\n',
    );
  }
  return FeedbackDraft(
    kind: kind,
    title: '[Mejora] ',
    body:
        '### Qué te gustaría mejorar\n'
        '(Contá tu idea)\n\n'
        '### Por qué\n'
        '(...)\n\n'
        '### Datos\n'
        '$data\n',
  );
}

/// Opens a prefilled GitHub issue in the browser (S20).
abstract class FeedbackLauncher {
  Future<void> open(FeedbackKind kind, AppVersion version);
}

class PlatformFeedback implements FeedbackLauncher {
  const PlatformFeedback();

  static const _channel = MethodChannel('impostor/updater');

  @override
  Future<void> open(FeedbackKind kind, AppVersion version) async {
    try {
      final platform = await _channel.invokeMethod<String>('deviceInfo') ?? '';
      final draft = buildFeedbackDraft(
        kind,
        version: version,
        platform: platform,
      );
      final result = await _channel.invokeMethod<String>('openUrl', {
        'url': draft.issueUrl.toString(),
      });
      if (result != 'started') {
        throw const FeedbackException(
          'No se pudo abrir GitHub. Probá de nuevo.',
        );
      }
    } on FeedbackException {
      rethrow;
    } on PlatformException {
      throw const FeedbackException('No se pudo abrir GitHub. Probá de nuevo.');
    } on MissingPluginException {
      throw const FeedbackException('No se pudo abrir GitHub. Probá de nuevo.');
    }
  }
}
