/// Oto treats `sw600dp` (and wide windows) as its tablet layout; the same
/// threshold drives Sayuri's navigation rail and grid density (G49).
const double tabletBreakpoint = 600;
const double wideWindowBreakpoint = 720;

/// True when the window should use the tablet/wide layout: a shortest side of
/// at least 600 dp, or any window at least 720 dp wide.
bool isTabletOrWideSize({required double shortestSide, required double width}) =>
    shortestSide >= tabletBreakpoint || width >= wideWindowBreakpoint;

/// Grid columns for albums/artists: a user-chosen 1–5, widened to at least
/// three columns on tablets so the extra space is used, while a list choice
/// (`baseColumns == 1`) is never turned back into a grid.
int gridColumnsFor({
  required int baseColumns,
  required double shortestSide,
  required double width,
}) {
  final base = baseColumns.clamp(1, 5);
  if (base == 1) return 1;
  return isTabletOrWideSize(shortestSide: shortestSide, width: width)
      ? base.clamp(3, 5)
      : base;
}
