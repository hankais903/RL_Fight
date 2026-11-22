#!/usr/bin/env python3
"""產生天降掌用的平面手掌圖 assets/fx/palm.png（手指朝上、手背視角的右手剪影）。
紅色頻道＝亮度（邊緣一圈亮線、掌心往外漸暗、幾道掌紋），透明度＝手的形狀（邊緣柔化）。
用法：python3 tools/palm_texture.py"""
import math, os
from PIL import Image, ImageDraw, ImageFilter, ImageChops

N = 2048                      # 先畫大張再縮小，邊緣才平滑
OUT = 512
mask = Image.new("L", (N, N), 0)
d = ImageDraw.Draw(mask)

def P(x, y):                  # 以 0～1 的座標畫（y 往下）
    return (x * N, y * N)

def limb(pts, radii):
    """一串關節連成的肢體：每一節是兩端半徑不同的圓角長條"""
    for i in range(len(pts) - 1):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        r0, r1 = radii[i], radii[i + 1]
        a = math.atan2(y1 - y0, x1 - x0) + math.pi / 2
        c, s = math.cos(a), math.sin(a)
        d.polygon([P(x0 + c * r0, y0 + s * r0), P(x1 + c * r1, y1 + s * r1), P(x1 - c * r1, y1 - s * r1), P(x0 - c * r0, y0 - s * r0)], fill=255)
    for (x, y), r in zip(pts, radii):
        d.ellipse([P(x - r, y - r), P(x + r, y + r)], fill=255)

# 掌心：上寬下窄的圓角形
d.rounded_rectangle([P(0.315, 0.50), P(0.705, 0.885)], radius=0.085 * N, fill=255)
d.polygon([P(0.30, 0.56), P(0.715, 0.545), P(0.70, 0.80), P(0.345, 0.86)], fill=255)
d.ellipse([P(0.33, 0.70), P(0.69, 0.93)], fill=255)                       # 掌根
# 四指（食指、中指、無名指、小指）：指根、兩個關節、指尖
limb([(0.355, 0.545), (0.335, 0.40), (0.325, 0.30), (0.32, 0.215)], [0.050, 0.046, 0.042, 0.036])
limb([(0.455, 0.53), (0.455, 0.36), (0.455, 0.245), (0.455, 0.145)], [0.052, 0.048, 0.044, 0.038])
limb([(0.555, 0.535), (0.57, 0.385), (0.58, 0.28), (0.588, 0.19)], [0.050, 0.046, 0.042, 0.036])
limb([(0.65, 0.565), (0.685, 0.45), (0.705, 0.37), (0.72, 0.30)], [0.044, 0.040, 0.036, 0.031])
# 拇指：從掌根外側斜出去
limb([(0.36, 0.80), (0.255, 0.69), (0.185, 0.60), (0.135, 0.52)], [0.075, 0.058, 0.048, 0.040])
d.ellipse([P(0.27, 0.66), P(0.45, 0.88)], fill=255)                       # 魚際

mask = mask.filter(ImageFilter.GaussianBlur(N * 0.004))
hard = mask.point(lambda v: 255 if v > 128 else 0)
# 邊緣亮線：形狀減掉往內縮的自己
inner = hard.filter(ImageFilter.MinFilter(int(N * 0.018) | 1))
edge = ImageChops.subtract(hard, inner).filter(ImageFilter.GaussianBlur(N * 0.004))
# 內部的明暗：越靠中心越亮（把形狀大幅模糊就是「離邊緣多遠」的近似）
depth = hard.filter(ImageFilter.GaussianBlur(N * 0.045))
# 掌紋與指節的橫紋：幾道細線，畫暗一點
lines = Image.new("L", (N, N), 0)
ld = ImageDraw.Draw(lines)
w = int(N * 0.007)
ld.arc([P(0.33, 0.50), P(0.75, 0.78)], 200, 300, fill=255, width=w)       # 上面那道
ld.arc([P(0.30, 0.56), P(0.72, 0.90)], 190, 285, fill=255, width=w)       # 中間那道
for (x, y, r) in [(0.335, 0.40, 0.046), (0.325, 0.30, 0.042), (0.455, 0.36, 0.048), (0.455, 0.245, 0.044), (0.57, 0.385, 0.046), (0.58, 0.28, 0.042), (0.685, 0.45, 0.040), (0.705, 0.37, 0.036)]:
    ld.line([P(x - r * 0.75, y), P(x + r * 0.75, y)], fill=255, width=w)
lines = lines.filter(ImageFilter.GaussianBlur(N * 0.0025))

lum = Image.eval(depth, lambda v: int(70 + v * 0.42))
lum = ImageChops.subtract(lum, Image.eval(lines, lambda v: int(v * 0.3)))
lum = ImageChops.add(lum, edge)
img = Image.merge("RGBA", (lum, lum, lum, mask)).resize((OUT, OUT), Image.LANCZOS)
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "fx", "palm.png")
img.save(out, optimize=True)
print("已輸出", os.path.normpath(out), os.path.getsize(out) // 1024, "KB")
