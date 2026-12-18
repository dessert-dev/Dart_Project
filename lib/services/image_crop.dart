/// Crops the middle of a photo for the digital zoom of the browser camera.
///
/// `cropCenter(bytes, zoom)` keeps the middle 1/zoom of the width and height
/// (zoom 2 = the middle quarter), so the saved photo shows exactly what the
/// zoomed preview showed.
///
/// The browser version draws on a <canvas> and gives JPEG back. The other
/// platforms never use the web camera screen, so there it changes nothing.
library;

export 'image_crop_stub.dart'
    if (dart.library.js_interop) 'image_crop_web.dart';
