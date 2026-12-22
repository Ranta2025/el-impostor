import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/characters/suspects.dart';
import 'package:impostor_app/share/result_image.dart';
import 'package:impostor_app/share/share_channel.dart';
import 'package:impostor_app/theme/palettes.dart';

const _data = ResultImageData(
  headline: '¡Ganó Sofía!',
  winners: [(name: 'Sofía', suspect: Suspect.bolo)],
  word: 'Pizza',
  liars: 'Mintió: Nacho',
);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];

  void answer(Future<Object?> Function(MethodCall call) reply) {
    calls.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(shareChannel, (
      call,
    ) {
      calls.add(call);
      return reply(call);
    });
  }

  tearDown(
    () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
      shareChannel,
      null,
    ),
  );

  test('comparte texto por el canal', () async {
    answer((_) async => true);
    expect(await shareText('Sala ABC234'), isTrue);
    expect(calls.single.method, 'shareText');
    expect(calls.single.arguments, {'text': 'Sala ABC234'});
  });

  test('dibuja un PNG de 1080x1350 y lo comparte', () async {
    answer((_) async => true);
    expect(await shareResult(_data, ImpostorPalette.aurora_), isTrue);
    expect(calls.single.method, 'shareImage');
    final arguments = calls.single.arguments as Map;
    final png = arguments['png'] as Uint8List;
    expect(png.sublist(1, 4), 'PNG'.codeUnits);
    final header = ByteData.sublistView(png, 16, 24);
    expect((header.getUint32(0), header.getUint32(4)), (1080, 1350));
    expect(arguments['text'], '¡Ganó Sofía! · importor.vercel.app');
  });

  test(
    'sin app que reciba, con error o sin plataforma devuelve false',
    () async {
      answer((_) async => false);
      expect(await shareText('x'), isFalse);
      answer((_) async => throw PlatformException(code: 'boom'));
      expect(await shareResult(_data, ImpostorPalette.confeti), isFalse);
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        shareChannel,
        null,
      );
      expect(await shareText('x'), isFalse);
    },
  );
}
