# 把一組逐格特效圖拼成一張大圖（遊戲裡用 shaders/fx_sprite.gdshader 一格一格播）
# 用法：python3 tools/fx_atlas.py <逐格圖資料夾> <輸出名稱> [每格最大邊長=192] [跳格=1]
# 輸出 assets/fx/sheets/<名稱>.png，並印出 [欄數, 列數, 格數, 寬高比] 給 skill_base.gd 的 SHEETS 表用
# 所有格子先裁到「全部格子的聯集範圍」再縮小，所以動畫不會跳位置
import os, re, sys, math
from PIL import Image
src, name = sys.argv[1], sys.argv[2]
cell = int(sys.argv[3]) if len(sys.argv) > 3 else 192
step = int(sys.argv[4]) if len(sys.argv) > 4 else 1
def nkey(s): return [int(t) if t.isdigit() else t for t in re.split(r'(\d+)', s)]
files = sorted([f for f in os.listdir(src) if f.lower().endswith('.png')], key=nkey)[::step]
ims = []
for f in files:
    try: ims.append(Image.open(os.path.join(src, f)).convert('RGBA'))
    except Exception as e: print('略過', f, e)
W = max(i.width for i in ims); H = max(i.height for i in ims)
box = None
for i in ims:
    c = Image.new('RGBA', (W, H)); c.paste(i, ((W - i.width) // 2, (H - i.height) // 2))
    b = c.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox()
    if b: box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
bw, bh = box[2] - box[0], box[3] - box[1]
s = cell / max(bw, bh)
cw, ch = max(1, round(bw * s)), max(1, round(bh * s))
n = len(ims); cols = math.ceil(math.sqrt(n)); rows = math.ceil(n / cols)
sheet = Image.new('RGBA', (cols * cw, rows * ch))
for k, i in enumerate(ims):
    c = Image.new('RGBA', (W, H)); c.paste(i, ((W - i.width) // 2, (H - i.height) // 2))
    c = c.crop(box).resize((cw, ch), Image.LANCZOS)
    sheet.paste(c, ((k % cols) * cw, (k // cols) * ch))
os.makedirs('assets/fx/sheets', exist_ok=True)
out = 'assets/fx/sheets/%s.png' % name
sheet.save(out, optimize=True)
print('"%s": [%d, %d, %d, %.3f],   # %s，%d KB' % (name, cols, rows, n, bw / bh, out, os.path.getsize(out) // 1024))
