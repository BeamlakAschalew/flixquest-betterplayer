import 'package:flutter/widgets.dart';

/// Exchanges the two colour channels (Cb and Cr) of a video picture.
///
/// Some GPU drivers read them the wrong way round when a video is drawn through
/// a texture: skin turns blue and blue turns orange, while greys and greens stay
/// right. Exchanging them once more restores the picture.
///
/// The driver has already turned the picture into RGB, so this goes back to
/// BT.709 luma and colour differences, exchanges those, and returns to RGB, all
/// in one matrix. Swapping red and blue would be simpler but gets brightness
/// wrong in strong colours.
final ColorFilter chromaSwapFilter = ColorFilter.matrix(chromaSwapMatrix);

/// The 4x5 matrix of [chromaSwapFilter]. Applying it twice changes nothing.
final List<double> chromaSwapMatrix = _buildChromaSwapMatrix();

List<double> _buildChromaSwapMatrix() {
  // BT.709 luma weights.
  const double kr = 0.2126, kg = 0.7152, kb = 0.0722;
  // Cb is (B - Y) / (2 - 2kb) and Cr is (R - Y) / (2 - 2kr).
  const double k = (1 - kr) / (1 - kb);

  // R' = Y + k(B - Y), B' = Y + (R - Y) / k, and G' keeps Y unchanged.
  const List<double> red = [(1 - k) * kr, (1 - k) * kg, (1 - k) * kb + k];
  const List<double> blue = [(1 - 1 / k) * kr + 1 / k, (1 - 1 / k) * kg, (1 - 1 / k) * kb];
  const List<double> luma = [kr, kg, kb];
  final List<double> green = [for (int i = 0; i < 3; i++) (luma[i] - kr * red[i] - kb * blue[i]) / kg];

  return [
    for (final row in [red, green, blue]) ...[...row, 0, 0],
    0, 0, 0, 1, 0, //
  ];
}
