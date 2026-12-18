import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// Where every release publishes its manifest (S14).
final updateManifestUrl = Uri.parse(
  'https://github.com/Ranta2025/el-impostor/releases/latest/download/update.json',
);

/// APKs are only accepted from this project's own GitHub releases.
const _allowedApkPrefix =
    'https://github.com/Ranta2025/el-impostor/releases/download/';

class AppVersion {
  const AppVersion({required this.name, required this.code});

  final String name;
  final int code;
}

/// Contents of `update.json` attached to the latest release.
class UpdateInfo {
  const UpdateInfo({
    required this.versionName,
    required this.versionCode,
    required this.apkUrl,
    required this.sha256,
    required this.notes,
  });

  final String versionName;
  final int versionCode;
  final Uri apkUrl;
  final String sha256;
  final String notes;

  /// Parses and validates a manifest; throws [FormatException] otherwise.
  static UpdateInfo parse(String source) {
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException {
      throw const FormatException('update.json is not valid JSON');
    }
    if (json is! Map) {
      throw const FormatException('update.json must be an object');
    }
    final name = json['versionName'];
    final code = json['versionCode'];
    final url = json['apkUrl'];
    final hash = json['sha256'];
    final notes = json['notes'] ?? '';
    if (name is! String || name.isEmpty) {
      throw const FormatException('versionName');
    }
    if (code is! int || code < 1) throw const FormatException('versionCode');
    if (url is! String || !url.startsWith(_allowedApkPrefix)) {
      throw const FormatException('apkUrl');
    }
    if (hash is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
      throw const FormatException('sha256');
    }
    if (notes is! String) throw const FormatException('notes');
    return UpdateInfo(
      versionName: name,
      versionCode: code,
      apkUrl: Uri.parse(url),
      sha256: hash,
      notes: notes,
    );
  }

  bool isNewerThan(AppVersion installed) => versionCode > installed.code;
}

/// A failure the settings screen can explain to the player.
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Streams [url] into [target] while hashing it; a file whose SHA-256 does
/// not match [expectedSha256] is deleted and never handed to the installer.
/// [onProgress] gets 0..1, or -1 when the server sends no length. Any
/// failure deletes the partial file and surfaces as [UpdateException].
Future<void> downloadVerified(
  HttpClient client,
  Uri url,
  File target,
  String expectedSha256, {
  void Function(double progress)? onProgress,
}) async {
  Future<void> discard() async {
    try {
      if (target.existsSync()) await target.delete();
    } on FileSystemException {
      // Best effort: a leftover cache file is harmless.
    }
  }

  try {
    final request = await client.getUrl(url).timeout(_networkTimeout);
    final response = await request.close().timeout(_networkTimeout);
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw UpdateException(
        'La descarga falló (${response.statusCode}). Probá de nuevo.',
      );
    }
    await target.parent.create(recursive: true);
    final sink = target.openWrite();
    final digest = _DigestSink();
    final hasher = sha256.startChunkedConversion(digest);
    final total = response.contentLength;
    var received = 0;
    try {
      await for (final chunk in response.timeout(_idleTimeout)) {
        sink.add(chunk);
        hasher.add(chunk);
        received += chunk.length;
        onProgress?.call(total > 0 ? received / total : -1);
      }
    } finally {
      hasher.close();
      await sink.close();
    }
    if (digest.value.toString() != expectedSha256) {
      await discard();
      throw const UpdateException('La descarga llegó dañada. Probá de nuevo.');
    }
  } on UpdateException {
    rethrow;
  } on SocketException {
    await discard();
    throw const UpdateException('Se cortó la descarga. Revisá tu conexión.');
  } on TimeoutException {
    await discard();
    throw const UpdateException('La descarga tardó demasiado. Probá de nuevo.');
  } on HttpException {
    await discard();
    throw const UpdateException('Se cortó la descarga. Probá de nuevo.');
  } on HandshakeException {
    await discard();
    throw const UpdateException('No se pudo conectar de forma segura.');
  } on FileSystemException {
    await discard();
    throw const UpdateException(
      'No se pudo guardar la descarga en el teléfono.',
    );
  }
  onProgress?.call(1);
}

const _networkTimeout = Duration(seconds: 15);
const _idleTimeout = Duration(seconds: 30);

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// Checks GitHub for a newer release and installs it (S14).
abstract class Updater {
  Future<AppVersion> currentVersion();
  Future<UpdateInfo> fetchLatest();

  /// Returns false when Android first needs the "install unknown apps"
  /// permission; the player grants it and taps install again.
  Future<bool> downloadAndInstall(
    UpdateInfo info, {
    void Function(double)? onProgress,
  });
}

class PlatformUpdater implements Updater {
  PlatformUpdater({HttpClient? client})
    : _client = client ?? (HttpClient()..connectionTimeout = _networkTimeout);

  static const _channel = MethodChannel('impostor/updater');
  final HttpClient _client;

  @override
  Future<AppVersion> currentVersion() async {
    final info = await _channel.invokeMapMethod<String, Object?>('appVersion');
    return AppVersion(
      name: info!['name']! as String,
      code: info['code']! as int,
    );
  }

  @override
  Future<UpdateInfo> fetchLatest() async {
    try {
      final request = await _client
          .getUrl(updateManifestUrl)
          .timeout(_networkTimeout);
      final response = await request.close().timeout(_networkTimeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw const UpdateException('Todavía no hay versiones publicadas.');
      }
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_networkTimeout);
      return UpdateInfo.parse(body);
    } on SocketException {
      throw const UpdateException('No se pudo buscar. Revisá tu conexión.');
    } on TimeoutException {
      throw const UpdateException(
        'La búsqueda tardó demasiado. Probá de nuevo.',
      );
    } on HttpException {
      throw const UpdateException('No se pudo buscar. Probá de nuevo.');
    } on HandshakeException {
      throw const UpdateException('No se pudo conectar de forma segura.');
    } on FormatException {
      throw const UpdateException(
        'La información de la versión nueva no es válida.',
      );
    }
  }

  @override
  Future<bool> downloadAndInstall(
    UpdateInfo info, {
    void Function(double)? onProgress,
  }) async {
    final cache = await _channel.invokeMethod<String>('cacheDir');
    if (cache == null) {
      throw const UpdateException(
        'No se pudo guardar la descarga en el teléfono.',
      );
    }
    final apk = File('$cache/updates/el-impostor-${info.versionCode}.apk');
    await downloadVerified(
      _client,
      info.apkUrl,
      apk,
      info.sha256,
      onProgress: onProgress,
    );
    final started = await _channel.invokeMethod<String>('installApk', {
      'path': apk.path,
    });
    if (started == 'error') {
      throw const UpdateException('No se pudo abrir el instalador.');
    }
    return started == 'started';
  }
}
