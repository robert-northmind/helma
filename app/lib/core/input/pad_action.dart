/// Semantic button actions. Screens handle these, never raw keys. They come
/// from the keyboard on the Mac and from the device service on the Pi.
enum PadAction { up, down, left, right, a, b, x, y, select, home, start }

/// A press or release of one button.
typedef PadEvent = ({PadAction action, bool pressed});
