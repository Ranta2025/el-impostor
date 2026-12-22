import 'package:flutter/services.dart';

import '../theme/palettes.dart';
import 'result_image.dart';

/// The system share sheet, opened natively (see MainActivity).
///
/// Every call returns false instead of throwing when nothing could be opened.
const shareChannel = MethodChannel('impostor/share');

Future<bool> shareText(String text) => _invoke('shareText', {'text': text});

Future<bool> shareImage(Uint8List png, {String text = ''}) =>
    _invoke('shareImage', {'png': png, 'text': text});

/// Draws [data] with [palette] and offers it to the share sheet (S5).
Future<bool> shareResult(ResultImageData data, ImpostorPalette palette) async {
  final Uint8List png;
  try {
    png = await renderResultImage(data, palette);
  } catch (_) {
    return false;
  }
  return shareImage(png, text: data.caption);
}

Future<bool> _invoke(String method, Map<String, Object> arguments) async {
  try {
    return await shareChannel.invokeMethod<bool>(method, arguments) ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
