# HD-2D 海上视图的画质档位参数（hd2d.md §7）：0 低、1 中、2 高，与 Hd2dStage 的档位编号一致。
# Hd2dStage 管的项（3D 渲染比例、阴影、移轴与泛光、雾）不在这里重复，这里只列海上模块自己的项。
# 低档要在 Mobile 渲染器（老设备 Compatibility）下能跑，目标 30 帧；中档手机 30–60 帧；高档桌面 60 帧。
class_name Hd2dSeaQuality
extends RefCounted

const LOW: int = 0
const MEDIUM: int = 1
const HIGH: int = 2

## 树画出的比例（区块里每棵树带 32 档的随机抽稀序号，只解码序号小于比例 × 32 的树，不用重新烘焙）
const TREE_KEEP: Array[float] = [0.35, 0.65, 1.0]
## 离焦点多远（格）以内的树扇区才上传实例数据；以外的扇区不占显存
const TREE_RADIUS: Array[float] = [44.0, 52.0, 60.0]
## 载入时把每格 8 像素的贴图（高度、海岸、河道）减半到每格 4 像素：低档每块显存约 31 MB → 13 MB（手机预算 128 MiB）。
## 高度图按偶数格点精确抽取，地形网格每格 4 段，顶点仍落在格点上；海岸、河道取最近点（海岸线最多偏 1/8 格）
const TEX_HALF: Array[bool] = [true, false, false]
## 地形扇区每格的网格段数：高度图每格 8 个格点，段数取 8 的约数，顶点正好落在格点上
const TERRAIN_SEGMENTS: Array[int] = [4, 8, 8]
## 海面扇区每格的网格段数：1 段时没有顶点起伏，浪只在法线与明暗上
const WATER_SEGMENTS: Array[int] = [1, 2, 4]
## 海面着色器细节（detail uniform）：0 不做零星碎浪、法线贴图只取一层
const WATER_DETAIL: Array[int] = [0, 1, 2]
## 航迹记录的点数（着色器每像素按点数逐段求距离）
const TRAIL_POINTS: Array[int] = [8, 16, 16]
## 雨粒子数（hd2d.md §7）：粒子寿命 1.2 秒、发射范围比画面大，要这么多才看得出雨点。
## 整屏雨幕三档都开（一次全屏绘制，便宜）
const RAIN: Array[int] = [400, 1200, 2500]
## 同时常驻的区块数、离块边多近开始预载相邻块（格）。拐角处对角块排在最后，常驻数不够时不预载它：
## 船真开进对角块时，当前块还有 40 格边距（镜头半宽约 18 格），约 3 秒内载好，期间画面不露边
const RESIDENT: Array[int] = [2, 3, 3]
const PRELOAD: Array[float] = [50.0, 60.0, 70.0]
## 地表树冠法线那一层光照
const CANOPY_LIT: Array[bool] = [false, true, true]
## 树投影（阴影本身由 Hd2dStage 按档位开关）
const TREE_SHADOW: Array[bool] = [false, false, true]


static func clamp_tier(tier: int) -> int:
	return clampi(tier, LOW, HIGH)
