import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:receipt_tracker/services/image_pipeline.dart';

void main() {
  late File photo;

  setUp(() {
    // A 300×400 (portrait 3:4) "photo".
    photo = File('${Directory.systemTemp.createTempSync().path}/p.jpg')
      ..writeAsBytesSync(img.encodeJpg(img.Image(width: 300, height: 400)));
  });

  const s = CompressionSettings(greyscale: false);

  test('no crop keeps the whole photo', () async {
    final r = await compressReceipt(photo.path, s);
    expect((r.width, r.height), (300, 400));
  });

  test('frame crop as fractions', () async {
    final r = await compressReceipt(photo.path, s, crop: const CropFraction(0.1, 0.25, 0.8, 0.5));
    expect((r.width, r.height), (240, 200));
  });

  test('a narrower 9:16 preview maps to the centre of a 3:4 photo', () async {
    final r = await compressReceipt(photo.path, s,
        crop: const CropFraction(0, 0, 1, 1, previewAspect: 9 / 16));
    expect((r.width, r.height), (225, 400));
  });
}
