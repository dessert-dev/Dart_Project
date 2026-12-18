import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Browser: decode the photo, draw its middle part on a canvas, save as JPEG.
/// On any problem the original photo is returned (never lose the shot).
Future<Uint8List> cropCenter(Uint8List bytes, double zoom) async {
  if (zoom <= 1.01) return bytes;
  final url = web.URL.createObjectURL(
    web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'image/jpeg')),
  );
  try {
    final image = web.HTMLImageElement()..src = url;
    await image.decode().toDart;
    final width = image.naturalWidth;
    final height = image.naturalHeight;
    final cropWidth = (width / zoom).round();
    final cropHeight = (height / zoom).round();
    if (cropWidth < 1 || cropHeight < 1) return bytes;

    final canvas = web.HTMLCanvasElement()
      ..width = cropWidth
      ..height = cropHeight;
    canvas.context2D.drawImage(
      image,
      (width - cropWidth) / 2, // source: the middle part
      (height - cropHeight) / 2,
      cropWidth,
      cropHeight,
      0, // destination: the whole canvas
      0,
      cropWidth,
      cropHeight,
    );

    final done = Completer<web.Blob?>();
    canvas.toBlob(
      (web.Blob? blob) {
        done.complete(blob);
      }.toJS,
      'image/jpeg',
      0.92.toJS,
    );
    final blob = await done.future;
    if (blob == null) return bytes;
    final buffer = await blob.arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  } catch (_) {
    return bytes;
  } finally {
    web.URL.revokeObjectURL(url);
  }
}
