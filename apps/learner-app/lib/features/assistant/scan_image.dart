import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:platform_client/platform_client.dart';

class ScanImage {
  const ScanImage(this.bytes, this.filename);
  final Uint8List bytes;
  final String filename;
}

bool get onDeviceOcr =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

Future<String> recognizeOnDevice(ScanImage input) async {
  try {
    final text = await const MethodChannel('hoc_han/ocr')
        .invokeMethod<String>('recognize', input.bytes)
        .timeout(const Duration(seconds: 30));
    if (text == null ||
        !RegExp(r'[\u1100-\u11FF\u3130-\u318F\uAC00-\uD7A3]').hasMatch(text)) {
      throw ClientFailure(
        'Không tìm thấy chữ Hàn. Hãy chụp rõ hơn hoặc dán văn bản.',
      );
    }
    return text;
  } on PlatformException catch (error) {
    throw ClientFailure(error.message ?? 'Không nhận diện được trên thiết bị.');
  }
}

Future<ScanImage?> pickScanImage(ImageSource source) async {
  try {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1800,
      maxHeight: 1800,
    );
    if (file == null) return null;
    if (await file.length() > 10 * 1024 * 1024) {
      throw ClientFailure('Chọn ảnh tối đa 10 MB.');
    }
    final bytes = await file.readAsBytes();
    final meta = img.findDecoderForData(bytes)?.startDecode(bytes);
    if (meta == null) {
      throw ClientFailure('Không đọc được ảnh. Hãy chọn ảnh JPEG hoặc PNG.');
    }
    if (meta.width * meta.height > 16 * 1000 * 1000) {
      throw ClientFailure('Ảnh tối đa 16 megapixel.');
    }
    final converted = await compute(_prepare, bytes);
    if (converted == null) {
      throw ClientFailure('Hãy chọn ảnh JPEG hoặc PNG hợp lệ.');
    }
    return converted;
  } on PlatformException {
    throw ClientFailure(
      'Không mở được camera hoặc ảnh. Bạn có thể chọn ảnh khác hoặc dán văn bản.',
    );
  }
}

ScanImage? _prepare(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final oriented = img.bakeOrientation(decoded);
  final prepared = oriented.width > 1800 || oriented.height > 1800
      ? img.copyResize(
          oriented,
          width: oriented.width >= oriented.height ? 1800 : null,
          height: oriented.height > oriented.width ? 1800 : null,
        )
      : oriented;
  // Re-encode to strip EXIF and other capture metadata before any upload.
  prepared
    ..exif = img.ExifData()
    ..iccProfile = null
    ..textData = null;
  return ScanImage(img.encodeJpg(prepared, quality: 90), 'scan.jpg');
}

Future<ScanImage?> cropScanImage(BuildContext context, ScanImage input) =>
    showDialog<ScanImage>(context: context, builder: (_) => _CropDialog(input));

class _CropDialog extends StatefulWidget {
  const _CropDialog(this.input);
  final ScanImage input;

  @override
  State<_CropDialog> createState() => _CropDialogState();
}

class _CropDialogState extends State<_CropDialog> {
  var angle = 0;
  var x = const RangeValues(0, 1);
  var y = const RangeValues(0, 1);
  late final dimensions = img
      .findDecoderForData(widget.input.bytes)!
      .startDecode(widget.input.bytes)!;

  @override
  Widget build(BuildContext context) => LearningDialog(
    title: 'Cắt và xoay ảnh',
    fields: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 4 / 3,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: Theme.of(context).colorScheme.surfaceContainer),
              RotatedBox(
                quarterTurns: angle ~/ 90,
                child: Image.memory(widget.input.bytes, fit: BoxFit.contain),
              ),
              LayoutBuilder(
                builder: (context, size) {
                  final normal = angle % 180 == 0;
                  final inputSize = Size(
                    (normal ? dimensions.width : dimensions.height).toDouble(),
                    (normal ? dimensions.height : dimensions.width).toDouble(),
                  );
                  final viewport = Size(size.maxWidth, size.maxHeight);
                  final fitted = applyBoxFit(
                    BoxFit.contain,
                    inputSize,
                    viewport,
                  );
                  final frame = Alignment.center.inscribe(
                    fitted.destination,
                    Offset.zero & viewport,
                  );
                  return CustomPaint(painter: _CropFrame(x, y, frame));
                },
              ),
            ],
          ),
        ),
        TextButton.icon(
          icon: const Icon(Icons.rotate_right),
          label: const Text('Xoay 90°'),
          onPressed: () => setState(() {
            angle = (angle + 90) % 360;
            x = const RangeValues(0, 1);
            y = const RangeValues(0, 1);
          }),
        ),
        const Text('Giới hạn ngang'),
        RangeSlider(
          values: x,
          divisions: 20,
          onChanged: (v) {
            if (v.end - v.start >= 0.09) setState(() => x = v);
          },
        ),
        const Text('Giới hạn dọc'),
        RangeSlider(
          values: y,
          divisions: 20,
          onChanged: (v) {
            if (v.end - v.start >= 0.09) setState(() => y = v);
          },
        ),
      ],
    ),
    save: () async {
      final crop = await compute(_crop, (
        widget.input.bytes,
        angle,
        x.start,
        x.end,
        y.start,
        y.end,
      ));
      if (crop == null) throw ClientFailure('Không cắt được ảnh này.');
      return crop;
    },
  );
}

ScanImage? _crop((Uint8List, int, double, double, double, double) args) {
  final (bytes, angle, left, right, top, bottom) = args;
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final rotated = angle == 0 ? decoded : img.copyRotate(decoded, angle: angle);
  final x = (rotated.width * left).floor();
  final y = (rotated.height * top).floor();
  final width = ((rotated.width * right).ceil() - x).clamp(
    1,
    rotated.width - x,
  );
  final height = ((rotated.height * bottom).ceil() - y).clamp(
    1,
    rotated.height - y,
  );
  final cropped = img.copyCrop(
    rotated,
    x: x,
    y: y,
    width: width,
    height: height,
  );
  return ScanImage(img.encodeJpg(cropped, quality: 92), 'scan.jpg');
}

class _CropFrame extends CustomPainter {
  const _CropFrame(this.x, this.y, this.frame);
  final RangeValues x;
  final RangeValues y;
  final Rect frame;
  @override
  void paint(Canvas canvas, Size size) {
    final inner = Rect.fromLTRB(
      frame.left + x.start * frame.width,
      frame.top + y.start * frame.height,
      frame.left + x.end * frame.width,
      frame.top + y.end * frame.height,
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(frame),
        Path()..addRect(inner),
      ),
      Paint()..color = const Color(0x65000000),
    );
    canvas.drawRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xff20a79a),
    );
  }

  @override
  bool shouldRepaint(_CropFrame oldDelegate) =>
      oldDelegate.x != x || oldDelegate.y != y || oldDelegate.frame != frame;
}
