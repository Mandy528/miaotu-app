import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaotu/core/ui/design_tokens.dart';

import 'support/test_app.dart';

void main() {
  testWidgets('P1-1 全站默认字族为 HarmonyOS Sans SC 且字距为 0', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    final BuildContext context = tester.element(find.text('今日任务'));
    final DefaultTextStyle defaultStyle = DefaultTextStyle.of(context);
    expect(defaultStyle.style.fontFamily, AppTextStyles.fontFamily);
    expect(defaultStyle.style.letterSpacing, 0);

    final TextTheme textTheme = Theme.of(context).textTheme;
    expect(textTheme.bodyMedium?.fontFamily, AppTextStyles.fontFamily);
    expect(textTheme.titleLarge?.fontFamily, AppTextStyles.fontFamily);
    expect(textTheme.labelSmall?.fontFamily, AppTextStyles.fontFamily);
    expect(textTheme.bodyMedium?.letterSpacing, 0);
  });

  testWidgets('P1-2 悬浮按钮头像背景透明且四边留白', (WidgetTester tester) async {
    late int width;
    late int height;
    late ByteData pixels;
    await tester.runAsync(() async {
      final Uint8List bytes = await File('assets/images/ip_avatar.png')
          .readAsBytes();
      final ui.Codec codec = await ui.instantiateImageCodec(bytes);
      final ui.FrameInfo frame = await codec.getNextFrame();
      final ui.Image image = frame.image;
      width = image.width;
      height = image.height;
      pixels = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      image.dispose();
    });

    // 背景必须透明，否则 56 圆形按钮会变成白底方图。
    expect(pixels.getUint8(3), 0);

    int minX = width;
    int minY = height;
    int maxX = -1;
    int maxY = -1;
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final int alpha = pixels.getUint8((y * width + x) * 4 + 3);
        if (alpha <= 128) {
          continue;
        }
        if (x < minX) {
          minX = x;
        }
        if (x > maxX) {
          maxX = x;
        }
        if (y < minY) {
          minY = y;
        }
        if (y > maxY) {
          maxY = y;
        }
      }
    }

    const int minPadding = 10;
    expect(minX, greaterThanOrEqualTo(minPadding));
    expect(minY, greaterThanOrEqualTo(minPadding));
    expect(width - 1 - maxX, greaterThanOrEqualTo(minPadding));
    expect(height - 1 - maxY, greaterThanOrEqualTo(minPadding));
  });
}
