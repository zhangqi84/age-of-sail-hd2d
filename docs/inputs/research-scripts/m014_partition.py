# 研究期脚本，原样保存供独立核验参考；依赖研究目录中的 dk2_assets，不在本仓库运行，不纳入 lint。
"""DATA1.LZW member 14 (resident buffer [0C86]) byte-level partition + PNG check.

Static only.  Every block below is tied to the MAIN.EXE consumer that reads it
(see scan/m014-consumers.json and ghidra-out/MAIN.listing-full.tsv).

Blitter contracts (MAIN.EXE, Ghidra seg = file seg + 0x1000):
  1000:03D2 -> 1000:02A7  far planar blit. args [BP+6]=x (byte column 0..79),
      [BP+8]=y, [BP+A]=w (byte columns), [BP+C]=h (rows), [BP+E]=mode (0 copy,
      1/2/3 = VGA ROP 18/08/10, 4 = transparent; bit15 = line doubling, source
      re-read), [BP+10]=src off, [BP+12]=src seg.  Reads w*h*4 bytes, row-major,
      per byte column 4 bytes = planes 0..3 (map-mask 1,2,4,8).
  1000:063E -> 1000:0572  far 1bpp blit. same x/y/w/h, [BP+E] low byte = colour,
      high byte = 0 opaque (bg 0) / 4 transparent / other = GC function;
      [BP+10]=src seg, [BP+12]=src off.  Reads w*h bytes.
  1000:08A6  pattern fill: src = 8 rows x 1 byte column x 4 planes (32 bytes),
      row picked by (y & 7), tiled over w*h.  [BP+E]=src off, [BP+10]=seg.
  1000:5050 -> 1000:2F19  mouse cursor load: DX=off, AX=seg; copies src+0x48
      (AND mask) then src+0 (image) to CS:2C32, 0x90 bytes; 1000:3185 expands
      24 rows x 3 bytes.  DX==0x2840 also sets [8A92]=0x10.
  4000:5D44 (=3E09:7CB4) handle -> segment.  4000:5284 (=3E09:71F4) is the
      DATA1 member loader: member 14 at [0C86]:0000 (1FEA:75B9, 0x3EA0 bytes),
      member 6 or 7 at [0C86]:3EA0 (1000:8D13 / 1000:85E9).
"""
import json, os, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'dk2-rebuild', 'tools'))
from dk2_assets.ls11 import decode_ls11  # noqa: E402

DATA1 = os.path.join(HERE, '..', '..', 'DOS中文版原版', 'DATA1.LZW')
OUT = os.path.join(HERE, '..', 'scan', 'm014-partition')

# Default VGA 16-colour palette: the real palette is scene dependent, so the PNGs
# show index structure, not final colours.
VGA16 = [(0, 0, 0), (0, 0, 170), (0, 170, 0), (0, 170, 170), (170, 0, 0), (170, 0, 170),
         (170, 85, 0), (170, 170, 170), (85, 85, 85), (85, 85, 255), (85, 255, 85),
         (85, 255, 255), (255, 85, 85), (255, 85, 255), (255, 255, 85), (255, 255, 255)]

REGIONS = {'REMAINDER0': (0x0000, 0x0490), 'REMAINDER1': (0x20B0, 0x3CA0)}

def B(off, length, fmt, w, h, planes, users, note, name=None):
    return dict(off=off, len=length, fmt=fmt, w=w, h=h, planes=planes, users=users,
                note=note, name=name or '%04X' % off)

BLOCKS = [
    # ---- REMAINDER0 ----
    B(0x0000, 0x280, 'mono', 128, 40, 1,
      ['1000:527A (grid of 1000:51A9: 3 cols x 24 rows = 72 B)', '1000:9396 (3 x 80 = 240 B)',
       '1FEA:33D8 (current hot-rect [A160]: w=(x1>>3)-(x0>>3), h=y1-y0)'],
      'all 0xFF; XOR-highlight source (mode 0x107, colour 7). Readers start at 0 and read w*h; '
      'only rects <= 640 B stay inside the solid run', 'solid_ff'),
    B(0x0280, 0x10, 'mono', 8, 16, 1, ['1000:6A67 (063E 1x16, mode [BP+6]|0x400, x advanced per loop)'],
      'AA/55 checker dither column'),
    B(0x0290, 0x80, 'planar', 16, 16, 4, [], 'no reader (no immediate 0x290, no computed path)'),
    B(0x0310, 0x80, 'planar', 16, 16, 4, [], 'no reader (2FD9:DF09 MOV AX,0x310 is a print arg, not [0C86])'),
    B(0x0390, 0x80, 'planar', 16, 16, 4, ['1FEA:F2A1', '2FD9:094D', '2FD9:14AA'], 'icon, paired with 0410'),
    B(0x0410, 0x80, 'planar', 16, 16, 4, ['1FEA:F2A1', '2FD9:094D', '2FD9:14AA'], 'icon, paired with 0390'),
    # ---- between remainders (already partitioned, listed for completeness) ----
] + [B(0x0490 + 0x320 * n, 0x320, 'planar', 40, 40, 4, ['1000:8F4F', '1000:C581'],
       'dial frame n=%d (0x490+0x320n, n=0..8; 8F4F uses 0x1D90 for n=8)' % n) for n in range(9)] + [
    # ---- REMAINDER1 ----
    B(0x20B0, 0x20, 'mono', 16, 16, 1, ['1FEA:490B (063E 2x16, mode 0x402)'], 'V-shaped marker'),
] + [B(0x20D0 + 0x100 * k, 0x100, 'planar', 16, 32, 4, ['1FEA:C303'],
       'frame k=%d, offset 0x20D0+((2a+b)<<8), a,b in {0,1}' % k) for k in range(4)] + [
    B(0x24D0, 0xA0, 'mono', 8, 160, 1, [], 'digits 0-9, 8x16 each; no reader (no 0x24D0 immediate or computed path)',
      'digits'),
] + [B(0x2570 + 0x90 * m, 0x90, 'cursor', 24, 24, 1,
       {0: ['1000:FCF9', '1FEA:2AF8', '1FEA:39DA', '1FEA:47FC', '1FEA:B81A', '2FD9:13C1', '1FEA:BAC6[0]'],
        1: ['1000:6CFC (c=2,r=0)'], 2: ['1000:6CFC (c=2,r=1)', '1FEA:BAC6[3]'],
        3: ['1000:6CFC (c=2,r=2)'], 4: ['1000:6CFC (c=1,r=0)', '1FEA:BAC6[4]'],
        5: ['1000:6CFC (c=1,r=1)', '3E09:310B (sets [8A92]=0x10)'],
        6: ['1000:6CFC (c=1,r=2)', '1FEA:BAC6[2]'], 7: ['1000:6CFC (c=0,r=0)'],
        8: ['1000:6CFC (c=0,r=1)', '1FEA:BAC6[1]'], 9: ['1000:6CFC (c=0,r=2)'],
        10: ['1000:6CFC (outside 3x3 grid)']}[m],
       'mouse cursor %d: +0 image 24x24 (3 B/row), +0x48 AND mask; 6CFC picks 0x2960+0x90*(r-3c)' % m)
   for m in range(11)] + [
    B(0x2BA0, 0x80, 'planar', 16, 16, 4, ['1FEA:D248'], 'icon'),
    B(0x2C20, 0x20, 'planar', 8, 8, 4, ['1000:7358', '1000:74F7'], 'window corner TL'),
    B(0x2C40, 0x20, 'planar', 8, 8, 4, ['1000:7358', '1000:74F7'], 'window corner TR'),
    B(0x2C60, 0x20, 'planar', 8, 8, 4, ['1000:7358', '1000:74F7'], 'window corner BL'),
    B(0x2C80, 0x20, 'planar', 8, 8, 4, ['1000:7358', '1000:74F7'], 'window corner BR'),
] + [B(0x2CA0 + 0x80 * s + 0x20 * e, 0x20, 'planar', 8, 8, 4,
       ['1000:7358 (08A6 tile fill)', '1000:74F7 (03D2 per tile)'],
       'window style s=%d edge %s (style arg only 0/1/2 across all 79 call sites)' % (s, ['top', 'left', 'right', 'bottom'][e]))
   for s in range(3) for e in range(4)] + [
    x for k in range(4) for x in (
        B(0x2E20 + 0x280 * k, 0x200, 'planar', 32, 32, 4, ['1000:D1EB (03D2 mode 3 = OR)'],
          'sprite frame %d image; frame order table 0,1,2,3,1,3,0,2' % k),
        B(0x3020 + 0x280 * k, 0x80, 'mono', 32, 32, 1, ['1000:D1EB (063E mode 0x20F, AND mask)'],
          'sprite frame %d mask (= image + 0x200)' % k))] + [
    B(0x3820, 0x80, 'mono', 32, 32, 1, ['1000:BD3F (BL=1,2)', '1FEA:5CD1 (mode 0x407)'], 'map marker A'),
    B(0x38A0, 0x80, 'mono', 32, 32, 1, ['1000:BD3F (BL=3, colour 6)'], 'map marker B'),
    B(0x3920, 0x80, 'mono', 32, 32, 1, ['1000:BD3F (BL=4, colour 3)'], 'map marker C'),
] + [B(0x39A0 + 0x20 * i, 0x20, 'planar', 8, 8, 4, ['1FEA:4FFB'],
       'frame piece %d (0x3A60 is drawn twice)' % i) for i in range(16)] + [
    B(0x3BA0, 0x80, 'planar', 16, 16, 4, ['1FEA:4FFB'], 'frame ornament L'),
    B(0x3C20, 0x80, 'planar', 16, 16, 4, ['1FEA:4FFB'], 'frame ornament R'),
    B(0x3CA0, 0x200, 'mono', 64, 64, 1, ['1000:8DFD', '1FEA:B5F6 (whole 0x3CA0, halves 0x3CA0/0x3DA0)'],
      '64x64 1bpp background'),
]

def render(blk, data):
    raw = data[blk['off']:blk['off'] + blk['len']]
    w, h = blk['w'], blk['h']
    if blk['fmt'] == 'planar':
        img = Image.new('P', (w, h)); img.putpalette([c for rgb in VGA16 for c in rgb])
        cols = w // 8; px = img.load()
        for y in range(h):
            for c in range(cols):
                p = raw[(y * cols + c) * 4:(y * cols + c) * 4 + 4]
                for b in range(8):
                    px[c * 8 + b, y] = sum(((p[k] >> (7 - b)) & 1) << k for k in range(4))
        return img
    if blk['fmt'] == 'mono':
        img = Image.new('1', (w, h)); px = img.load(); cols = w // 8
        for y in range(h):
            for c in range(cols):
                v = raw[y * cols + c]
                for b in range(8):
                    px[c * 8 + b, y] = (v >> (7 - b)) & 1
        return img
    if blk['fmt'] == 'cursor':  # left: image (+0), right: AND mask (+0x48)
        img = Image.new('RGB', (w * 2 + 2, h), (128, 128, 128)); px = img.load()
        for y in range(h):
            for x in range(w):
                bi = (raw[y * 3 + x // 8] >> (7 - x % 8)) & 1
                bm = (raw[0x48 + y * 3 + x // 8] >> (7 - x % 8)) & 1
                px[x, y] = (255, 255, 255) if bi else (0, 0, 0)
                px[w + 2 + x, y] = (255, 255, 255) if bm else (0, 0, 0)
        return img
    raise ValueError(blk['fmt'])

def main():
    data = decode_ls11(open(DATA1, 'rb').read())[14].data
    assert len(data) == 0x3EA0
    os.makedirs(OUT, exist_ok=True)
    owner = [None] * len(data)
    for i, blk in enumerate(BLOCKS):
        for o in range(blk['off'], blk['off'] + blk['len']):
            assert owner[o] is None, 'overlap at %X' % o
            owner[o] = i
    report = {}
    for rname, (a, b) in REGIONS.items():
        holes = [o for o in range(a, b) if owner[o] is None]
        blks = sorted({owner[o] for o in range(a, b)} - {None})
        report[rname] = dict(range=[a, b], blocks=len(blks), holes=len(holes),
                             unreferenced=[BLOCKS[i]['name'] for i in blks if not BLOCKS[i]['users']],
                             unreferenced_bytes=sum(BLOCKS[i]['len'] for i in blks if not BLOCKS[i]['users']))
        assert not holes, (rname, hex(holes[0]))
    whole_holes = [o for o in range(len(data)) if owner[o] is None]
    sheet = []
    for blk in BLOCKS:
        img = render(blk, data)
        img.convert('RGB').resize((img.width * 4, img.height * 4), Image.NEAREST).save(
            os.path.join(OUT, 'm014_%04X_%s.png' % (blk['off'], blk['fmt'])))
        sheet.append(img.convert('RGB'))
    # contact sheet
    W = 4 * max(i.width for i in sheet) + 8; y = 0; rows = []
    for im in sheet:
        rows.append((y, im)); y += im.height * 3 + 6
    cs = Image.new('RGB', (W, y), (40, 40, 40))
    for yy, im in rows:
        cs.paste(im.resize((im.width * 3, im.height * 3), Image.NEAREST), (4, yy))
    cs.save(os.path.join(OUT, 'm014_contact_sheet.png'))
    out = dict(source='DATA1.LZW member 14 (16032 B)', regions=report,
               member_holes=len(whole_holes),
               blocks=[dict(blk, off='0x%04X' % blk['off'], end='0x%04X' % (blk['off'] + blk['len'])) for blk in BLOCKS])
    json.dump(out, open(os.path.join(OUT, 'partition.json'), 'w'), ensure_ascii=False, indent=1)
    print(json.dumps(report, indent=1)); print('member holes:', len(whole_holes), 'blocks:', len(BLOCKS))

if __name__ == '__main__':
    main()
