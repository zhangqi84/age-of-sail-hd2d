"""HD-2D 界面字库（docs/art/ui-hd2d.md §3）：从思源黑体、思源宋体按游戏全部简繁文本取字做子集。

用法（-I 隔离运行，zip 只在隔离目录，不入库）：
    python3 -I tools/text/build_hd_fonts.py [--family sans|serif] --archives <隔离目录> --text <data/text>
    python3 -I tools/text/build_hd_fonts.py [--family sans|serif] --check --text <data/text>

- --family：sans（默认）为界面正文的思源黑体；serif 为羊皮纸类卡片（委托卡、短讯卡、大事卡）用的思源宋体
  （adobe-fonts/source-han-serif 2.003R，同为 OFL 1.1、保留字体名 “Source”，改名 “NK2 Han Serif SC/TC”，
  产物写到 content/fonts/hd_serif/；用户 2026-11-03 定）。下面各条两套相同。

- 来源：adobe-fonts/source-han-sans 2.005R 官方发布的 09_SourceHanSansSC.zip、10_SourceHanSansTC.zip，
  许可 SIL OFL 1.1，保留字体名 “Source”。子集是修改版本，按 OFL 第 3 条改名为 “NK2 Han Sans SC/TC”，
  保留版权与许可信息。只取 Medium、Bold 两个字重；简体界面用 SC，繁体界面用 TC。
- 取字：--text 目录（递归）下全部 JSON 的字符串值，加仓库内 content/text、content/text_supplements，
  再加固定基础集（ASCII、常用标点、全角符号、罗马数字、箭头，及界面代码里直接写的 −、✓、扑克花色）和常用汉字基底（GB2312 全部 6763 个汉字、
  Big5 常用字 5401 个），保证玩家自己输入的名字和新文案里的常用字都有字形。结果写入 charset.txt，
  一行一个码位。
- 产物写到 content/fonts/hd_sans/，source.json 记录来源 zip、字库文件与字符集的 SHA256。
- 原版句点 U+2024（`․`，繁体文本约一万二千处，也当小数点）思源黑体没有。子集化后补一个字形：复制同一字库的
  U+2027（`‧`）再整体下移 PERIOD_SHIFT，贴近原版点阵 1.PAT:5 的低位点（TEXT-16）；文本里的 U+2024 不动。
- --check：只核对 charset.txt 是否覆盖当前文本、产物 SHA256 是否与 source.json 一致，不写文件。
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
from pathlib import Path
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[2]
WEIGHTS = ("Medium", "Bold")
FAMILIES: dict[str, dict] = {
    "sans": {
        "upstream": "adobe-fonts/source-han-sans",
        "release": "2.005R",
        "upstream_name": "SourceHanSans",
        "family": "NK2 Han Sans {region}",
        "stem": "nk2_han_sans",
        "out": ROOT / "content/fonts/hd_sans",
    },
    "serif": {
        "upstream": "adobe-fonts/source-han-serif",
        "release": "2.003R",
        "upstream_name": "SourceHanSerif",
        "family": "NK2 Han Serif {region}",
        "stem": "nk2_han_serif",
        "out": ROOT / "content/fonts/hd_serif",
    },
}
# 黑体的旧常量名，测试与其他工具沿用。
OUT = FAMILIES["sans"]["out"]
RELEASE = FAMILIES["sans"]["release"]
FAMILY = FAMILIES["sans"]["family"]


def archives_of(family: str) -> dict[str, tuple[str, str]]:
    name = FAMILIES[family]["upstream_name"]
    return {
        "sc": (f"09_{name}SC.zip", f"OTF/SimplifiedChinese/{name}SC-{{weight}}.otf"),
        "tc": (f"10_{name}TC.zip", f"OTF/TraditionalChinese/{name}TC-{{weight}}.otf"),
    }


def url_of(family: str) -> str:
    spec = FAMILIES[family]
    return f"https://github.com/{spec['upstream']}/releases/download/{spec['release']}/"


ARCHIVES = archives_of("sans")
URL = url_of("sans")
REPO_TEXT = ("content/text", "content/text_supplements")
BASE_RANGES = (
    (0x20, 0x7E),  # ASCII
    (0xA0, 0xFF),  # 拉丁补充（·×÷等）
    (0x2000, 0x206F),  # 通用标点（—…‘’“”‰）
    (0x2150, 0x218F),  # 数字形式（Ⅰ–Ⅻ）
    (0x2190, 0x21FF),  # 箭头
    (0x2212, 0x2212),  # 数学减号（加减按钮“− 数值 +”，写在界面代码里）
    (0x2660, 0x2667),  # 扑克花色（赌场牌桌，写在界面代码里）
    (0x2713, 0x2713),  # 对勾（海上确认键，写在界面代码里）
    (0x2460, 0x24FF),  # 带圈数字
    (0x25A0, 0x25FF),  # 几何图形（■▲●等）
    (0x3000, 0x303F),  # CJK 标点
    (0xFF00, 0xFFEF),  # 全角 ASCII 与半角片假名区的全角符号
)
# 常用汉字基底：GB2312 汉字区（B0A1..F7FE，6763 字）与 Big5 常用字区（A440..C67E，5401 字），
# 用 Python 自带编解码器逐码位解出，不另存字表。
COMMON_HAN = (
    ("gb2312", range(0xB0, 0xF8), range(0xA1, 0xFF)),
    ("big5", range(0xA4, 0xC7), (*range(0x40, 0x7F), *range(0xA1, 0xFF))),
)
BIG5_COMMON_END = 0xC67E


def common_han() -> set[int]:
    codepoints: set[int] = set()
    for codec, leads, trails in COMMON_HAN:
        for lead in leads:
            for trail in trails:
                if codec == "big5" and (lead << 8 | trail) > BIG5_COMMON_END:
                    continue
                try:
                    char = bytes((lead, trail)).decode(codec)
                except UnicodeDecodeError:
                    continue
                codepoints.add(ord(char))
    return codepoints


# TEXT-16：原版句点（DOS 中文版编码 0x8134，字模 1.PAT:5）是 16×14 格里第 9–10 行的 2×2 点，
# 左右居中、上下在字高约 68% 处；思源 U+2027 在字面正中。新字形整体下移这么多单位（em=1000）。
PERIOD = 0x2024
PERIOD_SOURCE = 0x2027
PERIOD_SHIFT = 180
PERIOD_CID = "cid65500"


def _strings(value: object) -> list[str]:
    if isinstance(value, str):
        return [value]
    if isinstance(value, dict):
        return [text for item in value.values() for text in _strings(item)]
    if isinstance(value, list):
        return [text for item in value for text in _strings(item)]
    return []


def collect(text_dirs: list[Path]) -> set[int]:
    codepoints: set[int] = set()
    for low, high in BASE_RANGES:
        codepoints.update(range(low, high + 1))
    codepoints.update(common_han())
    for directory in [*text_dirs, *(ROOT / path for path in REPO_TEXT)]:
        if not directory.is_dir():
            raise ValueError(f"文本目录不存在：{directory}")
        for path in sorted(directory.rglob("*.json")):
            for text in _strings(json.loads(path.read_text(encoding="utf-8"))):
                codepoints.update(ord(char) for char in text if ord(char) >= 0x20)
    return codepoints


def charset_text(codepoints: set[int]) -> str:
    return "".join(f"U+{code:04X}\n" for code in sorted(codepoints))


def read_charset(path: Path) -> set[int]:
    return {int(line[2:], 16) for line in path.read_text(encoding="utf-8").split()}


def subset(
    source: bytes, codepoints: set[int], region: str, weight: str, family: str = "sans"
) -> bytes:
    from fontTools import subset as ft_subset
    from fontTools.ttLib import TTFont

    font = TTFont(io.BytesIO(source))
    options = ft_subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.recalc_bounds = True
    subsetter = ft_subset.Subsetter(options)
    subsetter.populate(unicodes=codepoints)
    subsetter.subset(font)
    _add_period(font)
    spec = FAMILIES[family]
    _rename(font, spec["family"].format(region=region.upper()), weight, spec["release"])
    output = io.BytesIO()
    font.save(output)
    return output.getvalue()


def _add_period(font: object) -> None:
    """复制 U+2027 的字形、下移 PERIOD_SHIFT 后作为 U+2024 加进 CID 字库（TEXT-16）。"""
    from fontTools.pens.t2CharStringPen import T2CharStringPen
    from fontTools.pens.transformPen import TransformPen

    cmap = font.getBestCmap()  # type: ignore[attr-defined]
    source = cmap[PERIOD_SOURCE]
    cff = font["CFF "].cff  # type: ignore[index]
    top = cff.topDictIndex[0]
    if PERIOD_CID in top.charset:
        raise ValueError(f"{PERIOD_CID} 已被占用")
    glyphs = font.getGlyphSet()  # type: ignore[attr-defined]
    fd_index = top.FDSelect.gidArray[font.getGlyphID(source)]  # type: ignore[attr-defined]
    private = top.FDArray[fd_index].Private
    width, lsb = font["hmtx"][source]  # type: ignore[index]
    pen = T2CharStringPen(
        None if width == private.defaultWidthX else width - private.nominalWidthX,
        glyphs,
    )
    glyphs[source].draw(TransformPen(pen, (1, 0, 0, 1, 0, -PERIOD_SHIFT)))
    charstring = pen.getCharString(private=private, globalSubrs=cff.GlobalSubrs)
    order = font.getGlyphOrder()  # type: ignore[attr-defined]
    font.setGlyphOrder([*order, PERIOD_CID])  # type: ignore[attr-defined]
    top.charset.append(PERIOD_CID)
    top.FDSelect.gidArray.append(fd_index)
    strings = top.CharStrings
    strings.charStringsIndex.append(charstring)
    strings.charStrings[PERIOD_CID] = len(strings.charStringsIndex) - 1
    font["hmtx"][PERIOD_CID] = (width, lsb)  # type: ignore[index]
    if "vmtx" in font:  # type: ignore[operator]
        font["vmtx"][PERIOD_CID] = font["vmtx"][source]  # type: ignore[index]
    font["maxp"].numGlyphs = len(order) + 1  # type: ignore[index]
    for table in font["cmap"].tables:  # type: ignore[index]
        if table.isUnicode() and PERIOD_SOURCE in table.cmap:
            table.cmap[PERIOD] = PERIOD_CID


def _rename(font: object, family: str, weight: str, release: str = RELEASE) -> None:
    """OFL 第 3 条：修改版本不得使用保留字体名 “Source”。改写名称表的族名、全名与 PostScript 名，
    版权（1）、许可（13、14）等记录原样保留。"""
    postscript = family.replace(" ", "") + "-" + weight
    names = {
        1: family if weight in ("Regular", "Bold") else f"{family} {weight}",
        2: weight if weight in ("Regular", "Bold") else "Regular",
        3: f"{release};NK2;{postscript}",
        4: f"{family} {weight}",
        6: postscript,
        16: family,
        17: weight,
    }
    table = font["name"]  # type: ignore[index]
    for record in list(table.names):
        if record.nameID in names or record.nameID in (18, 21, 22):
            table.removeNames(nameID=record.nameID)
    for name_id, value in names.items():
        table.setName(value, name_id, 3, 1, 0x409)
        table.setName(value, name_id, 1, 0, 0)
    if "CFF " in font:  # type: ignore[operator]
        cff = font["CFF "].cff  # type: ignore[index]
        cff.fontNames = [postscript]
        top = cff.topDictIndex[0]
        top.FullName = names[4]
        top.FamilyName = family
        if hasattr(top, "CIDFontName"):
            top.CIDFontName = postscript


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def build(archives: Path, text_dirs: list[Path], family: str = "sans") -> dict:
    spec = FAMILIES[family]
    out: Path = spec["out"]
    codepoints = collect(text_dirs)
    out.mkdir(parents=True, exist_ok=True)
    charset = charset_text(codepoints)
    (out / "charset.txt").write_text(charset, encoding="utf-8", newline="\n")
    record: dict = {
        "upstream": spec["upstream"],
        "release": spec["release"],
        "license": "OFL-1.1",
        "reserved_font_name": "Source",
        "renamed_to": [spec["family"].format(region=r) for r in ("SC", "TC")],
        "archives": [],
        "charset": {
            "file": "charset.txt",
            "count": len(codepoints),
            "sha256": sha256(charset.encode("utf-8")),
        },
        "files": [],
    }
    for region, (archive_name, pattern) in archives_of(family).items():
        archive_path = archives / archive_name
        payload = archive_path.read_bytes()
        record["archives"].append(
            {
                "name": archive_name,
                "url": url_of(family) + archive_name,
                "size": len(payload),
                "sha256": sha256(payload),
            }
        )
        with zipfile.ZipFile(archive_path) as archive:
            if region == "sc":
                license_text = archive.read("LICENSE.txt")
                (out / "ofl.txt").write_bytes(license_text)
                record["files"].append(
                    {
                        "file": "ofl.txt",
                        "archive_path": "LICENSE.txt",
                        "sha256": sha256(license_text),
                    }
                )
            for weight in WEIGHTS:
                inner = pattern.format(weight=weight)
                source = archive.read(inner)
                data = subset(source, codepoints, region, weight, family)
                name = f"{spec['stem']}_{region}_{weight.lower()}.otf"
                (out / name).write_bytes(data)
                record["files"].append(
                    {
                        "file": name,
                        "archive": archive_name,
                        "archive_path": inner,
                        "source_sha256": sha256(source),
                        "sha256": sha256(data),
                        "size": len(data),
                    }
                )
    (out / "source.json").write_text(
        json.dumps(record, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    return record


def check(text_dirs: list[Path], family: str = "sans") -> list[str]:
    out: Path = FAMILIES[family]["out"]
    errors: list[str] = []
    record = json.loads((out / "source.json").read_text(encoding="utf-8"))
    covered = read_charset(out / "charset.txt")
    missing = sorted(collect(text_dirs) - covered)
    if missing:
        sample = "".join(chr(code) for code in missing[:20])
        errors.append(f"字符集缺 {len(missing)} 个字（如 {sample}），需重新子集化")
    for row in record["files"]:
        data = (out / row["file"]).read_bytes()
        if sha256(data) != row["sha256"]:
            errors.append(f"{row['file']} 与 source.json 的 SHA256 不符")
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--archives", type=Path, help="放官方 zip 的隔离目录")
    parser.add_argument(
        "--text", type=Path, action="append", default=[], help="运行时文本目录"
    )
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--family", choices=sorted(FAMILIES), default="sans")
    args = parser.parse_args(argv)
    if args.check:
        errors = check(args.text, args.family)
        for error in errors:
            print(error, file=sys.stderr)
        return 1 if errors else 0
    if args.archives is None:
        parser.error("生成时必须给 --archives")
    record = build(args.archives, args.text, args.family)
    print(
        f"HD_FONTS_OK charset={record['charset']['count']} files={len(record['files'])}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
