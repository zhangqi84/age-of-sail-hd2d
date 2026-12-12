"""立绘外缘去浅色描边（边缘去色）：生成透明底时人物最外几像素常带一圈浅色溢色，深色底上像一道白线。

decontaminate(im, thresh=200, band=4) 处理原始 RGBA 图（alpha<thresh 的去掉）：
- 外缘 band 像素（到透明处的距离 ≤ band）的颜色换成向内最近的“深处”像素（距离 > band）的颜色，alpha 不动，
  所以帽沿、袖口这些深色衣物的外缘就是衣物本色，不再发白；
- 发丝单独处理：向内最近色是浅灰（亮度 > 105、饱和度 < 60）的外缘像素算头发，只去色、不额外内收，免得吃掉卷发；
  其余外缘再内收 1 像素（MinFilter 3）；最后二值轮廓模糊 1 像素再拉陡，重新抗锯齿（主导 11-12：去边后轮廓毛糙）；
- 先把离轮廓 24 像素内的近白低饱和像素（亮度 > 185、饱和度 < 45；或 alpha < 245、亮度 > 150、饱和度 < 60，卷发夹缝里没抠干净的底色）当透明，
  取色源也不用近白像素；
- 离深处超过 band+2 像素的外缘像素（整块都是溢色的细碎卷发、飞边）直接去掉，再去掉面积小于 2000 像素的孤立碎块（发梢外挂的浅色碎片）。
export.py（DECON）与 refit_faces.py（manifest 的 defringe_decontaminate）共用，bust 与 face 处理一致。
"""

from __future__ import annotations

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage as nd


POCKET = 24
KEEP_PX = 2000  # 小于此面积的连通块都算碎片（卷发都连在头上）


def decontaminate(im: Image.Image, thresh: int = 200, band: int = 4) -> Image.Image:
    a = np.asarray(im.convert("RGBA")).copy()
    alpha0 = a[..., 3].astype(np.int16)
    solid = alpha0 >= thresh
    rgb0 = a[..., :3].astype(np.int16)
    lum0, sat0 = rgb0.mean(2), rgb0.max(2) - rgb0.min(2)
    # 近白低饱和，或偏浅且不完全不透明（实心发丝 alpha 约 255，夹缝残底多在 220～240）
    pale = ((lum0 > 185) & (sat0 < 45)) | ((alpha0 < 245) & (lum0 > 150) & (sat0 < 60))
    # 卷发、袖口夹缝里没抠干净的浅色底：离轮廓 POCKET 像素内的近白低饱和像素当透明
    solid &= ~(pale & (nd.distance_transform_edt(solid) <= POCKET))
    depth = nd.distance_transform_edt(solid)
    deep = (depth > band) & ~pale  # 取色源不用近白像素
    far, (iy, ix) = nd.distance_transform_edt(~deep, return_indices=True)
    solid &= far <= band + 2
    lab, n = nd.label(solid)
    if n:
        sizes = nd.sum(solid, lab, range(1, n + 1))
        solid &= np.isin(lab, 1 + np.nonzero(sizes >= KEEP_PX)[0])
    # 深处以外（外缘与外面一圈）的颜色都取向内最近的深处色，抗锯齿过渡像素也不会带浅色
    src = a[iy, ix, :3]
    a[..., :3][~deep] = src[~deep]
    rgb = src.astype(np.int16)
    hair = (rgb.mean(2) > 105) & (rgb.max(2) - rgb.min(2) < 60)
    mask = Image.fromarray((solid * 255).astype(np.uint8))
    eroded = np.asarray(mask.filter(ImageFilter.MinFilter(3))) > 0
    binary = np.where(hair & ~deep, solid, eroded)
    # 重新抗锯齿：二值轮廓模糊 1 像素后拉回陡峭的过渡，边缘平滑、不发虚
    soft = np.asarray(
        Image.fromarray((binary * 255).astype(np.uint8)).filter(
            ImageFilter.GaussianBlur(1.0)
        )
    ).astype(np.float32)
    a[..., 3] = np.clip((soft - 40) * 255 / 175, 0, 255).astype(np.uint8)
    return Image.fromarray(a)
