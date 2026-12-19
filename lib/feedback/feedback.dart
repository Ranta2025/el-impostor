import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../update/updater.dart' show AppVersion;

/// Public relay that creates GitHub issues for the in-app feedback form (S23).
const feedbackRelayUrl =
    'https://impostor-feedback.ranta2025.workers.dev/issue';

enum FeedbackKind { bug, improvement }

/// A failure the feedback form can explain to the player.
class FeedbackException implements Exception {
  const FeedbackException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The issue the relay created.
class FeedbackReceipt {
  const FeedbackReceipt({required this.number, required this.url});

  final int number;
  final Uri url;
}

/// What the player wrote plus the data every report carries.
class FeedbackReport {
  const FeedbackReport({
    required this.kind,
    required this.message,
    this.extra = '',
    required this.version,
  });

  final FeedbackKind kind;
  final String message;
  final String extra;
  final AppVersion version;
}

/// Sends a report and returns the created GitHub issue (S23).
abstract class FeedbackLauncher {
  Future<FeedbackReceipt> submit(FeedbackReport report);
}

class PlatformFeedback implements FeedbackLauncher {
  PlatformFeedback({
    HttpClient? client,
    Uri? endpoint,
    Future<String> Function()? deviceInfo,
  }) : _client =
           client ??
           (HttpClient()..connectionTimeout = const Duration(seconds: 15)),
       _endpoint = endpoint ?? Uri.parse(feedbackRelayUrl),
       _deviceInfo = deviceInfo ?? _channelDeviceInfo;

  static const _channel = MethodChannel('impostor/updater');
  static const _timeout = Duration(seconds: 30);

  static Future<String> _channelDeviceInfo() async =>
      await _channel.invokeMethod<String>('deviceInfo') ?? '';

  final HttpClient _client;
  final Uri _endpoint;
  final Future<String> Function() _deviceInfo;

  @override
  Future<FeedbackReceipt> submit(FeedbackReport report) async {
    try {
      final platform = await _deviceInfo();
      final request = await _client.postUrl(_endpoint).timeout(_timeout);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/json; charset=utf-8',
      );
      request.write(
        jsonEncode({
          'kind': report.kind.name,
          'message': report.message,
          'extra': report.extra,
          'appVersion': report.version.name,
          'appCode': report.version.code,
          'platform': platform,
        }),
      );
      final response = await request.close().timeout(_timeout);
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_timeout);
      if (response.statusCode == HttpStatus.created) {
        return _parseReceipt(body);
      }
      if (response.statusCode == HttpStatus.tooManyRequests) {
        throw const FeedbackException(
          'Enviaste muchos reportes seguidos. Probá más tarde.',
        );
      }
      if (response.statusCode == HttpStatus.badRequest) {
        throw const FeedbackException('Revisá el texto e intentá de nuevo.');
      }
      if (response.statusCode == HttpStatus.requestEntityTooLarge) {
        throw const FeedbackException('El texto es demasiado largo.');
      }
      throw const FeedbackException(
        'No se pudo enviar el reporte. Probá de nuevo.',
      );
    } on FeedbackException {
      rethrow;
    } on SocketException {
      throw const FeedbackException('No se pudo enviar. Revisá tu conexión.');
    } on TimeoutException {
      throw const FeedbackException(
        'El envío tardó demasiado. Probá de nuevo.',
      );
    } on HttpException {
      throw const FeedbackException(
        'No se pudo enviar el reporte. Probá de nuevo.',
      );
    } on HandshakeException {
      throw const FeedbackException('No se pudo conectar de forma segura.');
    } on PlatformException {
      throw const FeedbackException(
        'No se pudo enviar el reporte. Probá de nuevo.',
      );
    } on MissingPluginException {
      throw const FeedbackException(
        'No se pudo enviar el reporte. Probá de nuevo.',
      );
    }
  }

  FeedbackReceipt _parseReceipt(String body) {
    Object? json;
    try {
      json = jsonDecode(body);
    } on FormatException {
      throw const FeedbackException(
        'La respuesta del servidor no es válida. Probá de nuevo.',
      );
    }
    if (json is Map) {
      final number = json['number'];
      final url = json['url'];
      if (number is int && number > 0 && url is String) {
        final parsed = Uri.tryParse(url);
        if (parsed != null && parsed.scheme == 'https') {
          return FeedbackReceipt(number: number, url: parsed);
        }
      }
    }
    throw const FeedbackException(
      'La respuesta del servidor no es válida. Probá de nuevo.',
    );
  }
}
