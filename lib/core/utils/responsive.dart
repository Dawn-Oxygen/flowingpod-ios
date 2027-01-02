/// 宽屏（平板 / 横屏）断点：达到后使用侧边导航栏代替底部导航栏。
const double wideLayoutBreakpoint = 720;

/// 按可用宽度与最小卡片宽度计算网格列数，并夹紧在 [min]..[max]。
int responsiveGridColumns(
  double width, {
  required double minTileWidth,
  int min = 2,
  int max = 6,
}) {
  if (!width.isFinite || width <= 0) return min;
  final columns = (width / minTileWidth).floor();
  return columns.clamp(min, max);
}
