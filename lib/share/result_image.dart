import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../theme/palettes.dart';
import '../ui/app_mark.dart';

/// Address printed on the shared image.
const shareAddress = 'importor.vercel.app';

/// What the shared result shows (S5). Plain data, so the offline and online
/// final screens can both fill it.
class ResultImageData {
  const ResultImageData({
    required this.headline,
    required this.winners,
    this.wordLabel = 'La palabra era',
    this.word = '',
    this.liars = '',
  });

  final String headline;
  final List<({String name, Suspect suspect})> winners;
  final String wordLabel;

  /// Empty when the last round is unknown; the word block is then left out.
  final String word;

  /// Who lied, as a sentence such as "Mintió: Nacho".
  final String liars;

  /// Text sent along with the image.
  String get caption => '$headline · $shareAddress';
}

const _size = Size(1080, 1350);

/// Draws the result on this device with the active theme and returns a PNG.
/// Nothing is uploaded.
Future<Uint8List> renderResultImage(
  ResultImageData data,
  ImpostorPalette palette,
) async {
  final recorder = ui.PictureRecorder();
  _paint(Canvas(recorder), data, palette);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    _size.width.toInt(),
    _size.height.toInt(),
  );
  picture.dispose();
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

void _paint(Canvas canvas, ResultImageData data, ImpostorPalette p) {
  canvas.drawRect(Offset.zero & _size, Paint()..color = p.accent);

  canvas.save();
  canvas.translate(_size.width / 2 - 60, 60);
  final mark = RRect.fromLTRBR(0, 0, 120, 120, const Radius.circular(29));
  // The card in the mark matches the default accent, so it needs an outline.
  canvas.drawRRect(mark.inflate(7), Paint()..color = p.onAccent);
  canvas.clipRRect(mark);
  const AppMarkPainter().paint(canvas, const Size.square(120));
  canvas.restore();

  _text(
    canvas,
    data.headline,
    top: 215,
    height: 190,
    size: 90,
    color: p.onAccent,
  );

  // Up to six winners, in rows of three.
  final shown = data.winners.take(6).toList();
  final rows = shown.length > 3 ? 2 : 1;
  final avatar = shown.length == 1
      ? 340.0
      : rows == 2
      ? 160.0
      : 270.0;
  for (var i = 0; i < shown.length; i++) {
    final row = i ~/ 3;
    final inRow = row == 0 ? shown.length.clamp(0, 3) : shown.length - 3;
    final cell = 940 / (inRow == 0 ? 1 : inRow);
    final centre = 70 + cell * (i % 3) + cell / 2;
    final top = 420.0 + row * (avatar + 70);
    canvas.save();
    canvas.translate(centre - avatar / 2, top);
    SuspectPainter(
      shown[i].suspect,
      Expression.happy,
    ).paint(canvas, Size.square(avatar));
    canvas.restore();
    _text(
      canvas,
      shown[i].name,
      top: top + avatar + 6,
      height: 60,
      size: 46,
      left: centre - cell / 2 + 10,
      width: cell - 20,
      color: p.onAccent,
    );
  }

  if (data.word.isNotEmpty) {
    canvas.drawRRect(
      RRect.fromLTRBR(70, 920, 1010, 1230, const Radius.circular(36)),
      Paint()..color = p.card,
    );
    _text(
      canvas,
      data.wordLabel,
      top: 945,
      height: 50,
      size: 38,
      color: p.cardInk,
      black: false,
    );
    _text(
      canvas,
      data.word,
      top: 1005,
      height: 130,
      size: 70,
      color: p.cardInk,
    );
    _text(
      canvas,
      data.liars,
      top: 1150,
      height: 60,
      size: 38,
      color: p.cardInk,
      black: false,
    );
  }

  _text(
    canvas,
    shareAddress,
    top: 1262,
    height: 60,
    size: 44,
    color: p.onAccent,
    black: false,
  );
}

/// Centred text that shrinks until it fits the box, so long names and words
/// are never cut.
void _text(
  Canvas canvas,
  String text, {
  required double top,
  required double height,
  required double size,
  required Color color,
  double left = 90,
  double width = 900,
  bool black = true,
}) {
  if (text.isEmpty) return;
  var fontSize = size;
  while (true) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: black ? 'Archivo Black' : 'Archivo',
          fontSize: fontSize,
          fontWeight: black ? FontWeight.w400 : FontWeight.w800,
          height: 1.1,
          color: color,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: width, maxWidth: width);
    final splitsWord = text
        .split(' ')
        .any((word) => _widthOf(word, painter.text!.style!) > width);
    if ((painter.height <= height && !splitsWord) || fontSize <= 18) {
      painter.paint(canvas, Offset(left, top));
      painter.dispose();
      return;
    }
    painter.dispose();
    fontSize -= 4;
  }
}

double _widthOf(String word, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: word, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}
