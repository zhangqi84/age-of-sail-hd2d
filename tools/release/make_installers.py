#!/usr/bin/env python3
"""把 make_dist.py 产出的发布目录做成分发件：Windows 安装程序与免安装 zip、macOS DMG（线 7，用户 12-09 批准）。

用法：make_installers.py --dist <RC>/dist [--repo <仓库>] [--version 0.9.0-rc30] [--numeric 0.9.0.30]
          [--platform windows|macos|all] [--skip-hash] [--finder-ok] [--execute]
          [--sign-identity "Developer ID Application: …"] [--notary-profile <钥匙串配置名>]

- 输入：<RC>/dist/windows、<RC>/dist/macos（线 6 make_dist.py，只读，接口见共享笔记《发布目录接口-线6给线4.md》）。
  版本号默认取 MANIFEST.txt 前两行（version:、numeric_version:），两个平台必须一致；打包前按 MANIFEST 逐个
  核对文件大小与 SHA256（--skip-hash 只核大小）。
- 输出（放进 dist/，各带 .sha256）：
  newkoukai2-<版本>-windows-setup.exe、newkoukai2-<版本>-windows.zip、newkoukai2-<版本>-macos.dmg。
  中间文件放在 <RC>/installers-work/，不进 dist/。
- 不带 --execute 时只做本机、无副作用的部分：校验、布置 DMG 暂存目录、生成背景图、打印 Windows 一侧的步骤。
- Windows 安装程序：Inno Setup 7.1（ISCC）只在 Windows 服务器上跑。tar 上传 dist/windows、.iss 与图标 →
  ssh 调 ISCC → scp 取回。服务器作业遵守“每线同时 1 个”。
- 免安装 zip：dist/windows 原样打包（含 how-to-open 与 MANIFEST），顶层一个 NewKoukai2-<版本> 文件夹；
  art.pck、audio.pck 不压缩（压不动），其余 deflate。
- DMG：系统自带 hdiutil；窗口版式用 osascript 控制访达。首次控制访达时系统会弹“允许”授权，要用户本人在本机点，
  所以不带 --finder-ok 时脚本在这一步之前停下（主导 12-09：到这一步先停下告诉主导）。
  应用改名“大航海时代Ⅱ RE.app”：只改包目录名，可执行文件、pck 与存档目录名不变。
- macOS 签名（改名后最后一步）：
  - 候选包（默认）：临时签名重签，并核对主程序与签名清单和 dist 的 MANIFEST 一致（make_dist 已先签过，结果逐字节相同）。
  - 正式版（--sign-identity，用户 12-09 定用本人的 Developer ID）：hardened runtime、时间戳、installer/entitlements.plist
    （最小集为空，逐项理由见文件内），包内代码逐个签再签外层，DMG 也签；DMG 里的 MANIFEST 按签名后内容重写。
  - 公证（--notary-profile）：notarytool submit --wait → stapler staple/validate → spctl 验收。凭据由用户本人
    notarytool store-credentials 存进钥匙串，脚本不碰账号密码。正式出包前不上传（用户 12-09）。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import plistlib
import re
import shutil
import subprocess
import sys
import zipfile
from dataclasses import dataclass
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
ISS = HERE / "installer" / "newkoukai2.iss"
ENTITLEMENTS = HERE / "installer" / "entitlements.plist"
MACHO_MAGIC = {
    b"\xcf\xfa\xed\xfe",
    b"\xce\xfa\xed\xfe",
    b"\xca\xfe\xba\xbe",
    b"\xfe\xed\xfa\xcf",
}

VOLUME_NAME = "大航海时代Ⅱ RE"
# 指向 /Applications 的替身：访达按文件名原样显示，用中文名（英文 Applications 对中文玩家不直观）。
APPLICATIONS_LINK = "应用程序"
APP_NAME = "大航海时代Ⅱ RE.app"
SOURCE_APP = "NewKoukai2.app"
WIN_FILES = ["NewKoukai2.exe", "NewKoukai2.pck", "art.pck", "audio.pck"]
WIN_TEXTS = [
    "README.txt",
    "README.zh_hant.txt",
    "known-issues.txt",
    "known-issues.zh_hant.txt",
    "MANIFEST.txt",
]
ZIP_STORED_NAMES = {"art.pck", "audio.pck"}
MANIFEST_ROW = re.compile(r"^\s*(\d+)\s{2}([0-9a-f]{64}|-)\s{2}(.+)$")

# DMG 里的名字 ← dist/macos 里的名字。窗口里直接看得见的四样，其余收进“更多说明”。
OPEN_NOTE = "打开说明.txt"
DMG_TOP = {
    OPEN_NOTE: "how-to-open.txt",
    "说明.txt": "README.txt",
    "已知问题.txt": "known-issues.txt",
}
DMG_MORE_DIR = "更多说明"
DMG_MORE = {
    "說明（繁體）.txt": "README.zh_hant.txt",
    "已知問題（繁體）.txt": "known-issues.zh_hant.txt",
    "MANIFEST.txt": "MANIFEST.txt",
    "licenses": "licenses",
}

# DMG 窗口版式（点，1x）：背景图同尺寸，@2x 另出一张，合成多分辨率 TIFF。
# 大标题上方在示意图的留白之外再多留 TOP_INSET（主导 12-09 嫌实拍贴顶）；12-09 实测本机访达标题栏不压内容，
# 当时贴顶是左上角的隐藏项把视图撑开所致（见 HIDDEN_POS）。
TOP_INSET = 12
WINDOW = (640, 500 + TOP_INSET)
WINDOW_ORIGIN = (200, 120)
ICON_SIZE = 96
TEXT_SIZE = 13
ICON_POS = {
    APP_NAME: (170, 170 + TOP_INSET),
    APPLICATIONS_LINK: (470, 170 + TOP_INSET),
    OPEN_NOTE: (110, 382 + TOP_INSET),
    "说明.txt": (250, 382 + TOP_INSET),
    "已知问题.txt": (390, 382 + TOP_INSET),
    DMG_MORE_DIR: (530, 382 + TOP_INSET),
}
# 隐藏项只在打开“显示隐藏文件”的机器上可见：叠放在窗口内、提示行右侧空白处，不越出窗口，不带出滚动条（主导 12-09）。
HIDDEN_POS = {
    ".background": (500, 280 + TOP_INSET),
    ".VolumeIcon.icns": (500, 280 + TOP_INSET),
}
TITLE_FONT = "content/fonts/hd_serif/nk2_han_serif_sc_bold.otf"
BODY_FONT = "content/fonts/hd_serif/nk2_han_serif_sc_medium.otf"
BACKGROUND_ART = "content/art/shared/title/1920/menu.webp"
LINE_DRAG = "把游戏拖到“应用程序”文件夹即可安装"
LINE_FIRST = "首次打开前，请先读《打开说明》"

# Windows 服务器（ssh 别名 win，与 rgut 相同）。
REMOTE_ROOT = "D:/nk2-run/installer"
ISCC_CANDIDATES = [
    "C:/Program Files/Inno Setup 7/ISCC.exe",
    "C:/Program Files (x86)/Inno Setup 7/ISCC.exe",
]


@dataclass
class Plan:
    dist: Path
    repo: Path
    version: str
    numeric: str
    # 正式版（用户 12-09 终版）：Developer ID 签名身份与 notarytool 钥匙串配置名；默认空＝临时签名、不公证。
    sign_identity: str = ""
    notary_profile: str = ""

    @property
    def work(self) -> Path:
        return self.dist.parent / "installers-work"

    def target(self, kind: str) -> Path:
        suffix = {
            "setup": "windows-setup.exe",
            "zip": "windows.zip",
            "dmg": "macos.dmg",
        }[kind]
        return self.dist / f"newkoukai2-{self.version}-{suffix}"


def clone(src: Path, dst: Path) -> None:
    """大文件用 APFS 克隆（cp -c），不占额外空间；目录整棵克隆。"""
    dst.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["cp", "-cRp", str(src), str(dst)], check=True)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def write_sha(path: Path) -> Path:
    target = path.with_name(path.name + ".sha256")
    target.write_text(f"{sha256_file(path)}  {path.name}\n", encoding="utf-8")
    return target


def check_numeric(numeric: str) -> None:
    parts = numeric.split(".")
    if len(parts) != 4 or not all(p.isdigit() and int(p) < 65536 for p in parts):
        sys.exit(f"数字版本必须是四段数字（如 0.9.0.30），收到 {numeric}")


# ---------- MANIFEST ----------


def read_manifest(folder: Path) -> tuple[dict[str, str], list[tuple[int, str, str]]]:
    """返回（头部字段，文件行 [大小, sha 或 -, 相对路径]）。"""
    path = folder / "MANIFEST.txt"
    if not path.is_file():
        sys.exit(f"缺 {path}，先跑 make_dist.py")
    lines = path.read_text(encoding="utf-8-sig").splitlines()
    head: dict[str, str] = {}
    for line in lines[:3]:
        key, _, value = line.partition(":")
        head[key.strip()] = value.strip()
    rows = []
    for line in lines[3:]:
        match = MANIFEST_ROW.match(line)
        if match:
            rows.append((int(match[1]), match[2], match[3].strip()))
    if not {"version", "numeric_version", "platform"} <= head.keys() or not rows:
        sys.exit(
            f"{path} 格式不对：前三行要有 version、numeric_version、platform，后面要有文件行"
        )
    return head, rows


def verify_manifest(folder: Path, hashes: bool) -> int:
    """按 MANIFEST 核对每个文件的大小（和 SHA256）；返回核对的文件数，不符就停。"""
    _, rows = read_manifest(folder)
    for size, digest, relative in rows:
        path = folder / relative
        if not path.is_file():
            sys.exit(f"MANIFEST 列了 {relative}，目录里没有")
        if path.stat().st_size != size:
            sys.exit(f"{relative} 大小 {path.stat().st_size}，MANIFEST 写 {size}")
        if hashes and digest != "-" and sha256_file(path) != digest:
            sys.exit(f"{relative} 的 SHA256 与 MANIFEST 不符")
    return len(rows)


def versions_from(dist: Path) -> tuple[str, str]:
    heads = [read_manifest(dist / plat)[0] for plat in ("windows", "macos")]
    pairs = {(h["version"], h["numeric_version"]) for h in heads}
    if len(pairs) != 1:
        sys.exit(f"两个平台的 MANIFEST 版本不一致：{sorted(pairs)}")
    return pairs.pop()


# ---------- 免安装 zip ----------


def build_zip(plan: Plan) -> Path:
    source = plan.dist / "windows"
    target = plan.target("zip")
    top = f"NewKoukai2-{plan.version}"
    partial = target.with_suffix(".zip.part")
    with zipfile.ZipFile(partial, "w", allowZip64=True) as archive:
        for path in sorted(source.rglob("*")):
            if path.is_dir() or path.name.startswith("._") or path.name == ".DS_Store":
                continue
            relative = path.relative_to(source).as_posix()
            method = (
                zipfile.ZIP_STORED
                if path.name in ZIP_STORED_NAMES
                else zipfile.ZIP_DEFLATED
            )
            archive.write(
                path, f"{top}/{relative}", compress_type=method, compresslevel=6
            )
    partial.replace(target)
    write_sha(target)
    print(f"ZIP_OK {target}")
    return target


# ---------- macOS DMG ----------


def make_background(repo: Path, folder: Path) -> list[Path]:
    """背景图：浅羊皮纸底（访达图标文字是黑色，底色必须浅），淡淡叠一层标题油画，中间画拖拽箭头，两行提示。"""
    from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

    folder.mkdir(parents=True, exist_ok=True)
    outputs: list[Path] = []
    for scale, name in ((1, "background.png"), (2, "background@2x.png")):
        width, height = WINDOW[0] * scale, WINDOW[1] * scale
        base = Image.new("RGB", (width, height), (239, 227, 198))
        art_path = repo / BACKGROUND_ART
        if art_path.is_file():
            art = Image.open(art_path).convert("RGB")
            ratio = max(width / art.width, height / art.height)
            art = art.resize(
                (round(art.width * ratio), round(art.height * ratio)), Image.LANCZOS
            )
            left = (art.width - width) // 2
            top = (art.height - height) // 2
            art = art.crop((left, top, left + width, top + height))
            art = (
                ImageEnhance.Color(art)
                .enhance(0.35)
                .filter(ImageFilter.GaussianBlur(2 * scale))
            )
            base = Image.blend(base, art, 0.16)
        draw = ImageDraw.Draw(base)
        ink = (74, 50, 28)
        title = ImageFont.truetype(str(repo / TITLE_FONT), 22 * scale)
        body = ImageFont.truetype(str(repo / BODY_FONT), 16 * scale)
        _centered(draw, LINE_DRAG, title, width // 2, (44 + TOP_INSET) * scale, ink)
        _centered(
            draw, LINE_FIRST, body, width // 2, (290 + TOP_INSET) * scale, (128, 40, 24)
        )
        # 箭头：应用图标与“应用程序”替身之间，图标中心高度。
        y = ICON_POS[APP_NAME][1] * scale
        x0 = (ICON_POS[APP_NAME][0] + 70) * scale
        x1 = (ICON_POS[APPLICATIONS_LINK][0] - 70) * scale
        head = 16 * scale
        draw.line([(x0, y), (x1 - head, y)], fill=ink, width=6 * scale)
        draw.polygon(
            [(x1, y), (x1 - head * 1.4, y - head), (x1 - head * 1.4, y + head)],
            fill=ink,
        )
        # 第二行文件上方一条细分隔线。
        line_y = (312 + TOP_INSET) * scale
        draw.line(
            [(60 * scale, line_y), (width - 60 * scale, line_y)],
            fill=(176, 150, 110),
            width=scale,
        )
        path = folder / name
        base.save(path, optimize=True)
        outputs.append(path)
    tiff = folder / "background.tiff"
    subprocess.run(
        [
            "tiffutil",
            "-cathidpicheck",
            str(outputs[0]),
            str(outputs[1]),
            "-out",
            str(tiff),
        ],
        check=True,
        capture_output=True,
    )
    outputs.append(tiff)
    return outputs


def _centered(draw, text: str, font, cx: int, cy: int, fill) -> None:
    box = draw.textbbox((0, 0), text, font=font)
    x = cx - (box[2] - box[0]) / 2 - box[0]
    y = cy - (box[3] - box[1]) / 2 - box[1]
    draw.text((x, y), text, font=font, fill=fill)


def stage_macos(
    dist_macos: Path,
    stage: Path,
    background: Path | None,
    icon: Path | None,
    link_applications: bool = True,
) -> Path:
    """DMG 暂存目录：改名后的应用、“应用程序”替身、看得见的三份说明、“更多说明”子文件夹、隐藏的背景与卷图标。"""
    app = dist_macos / SOURCE_APP
    if not app.is_dir():
        sys.exit(f"缺 {app}，先跑 make_dist.py")
    if stage.exists():
        shutil.rmtree(stage)
    stage.mkdir(parents=True)
    clone(app, stage / APP_NAME)
    # hdiutil -srcfolder 会顺着符号链接把整个 /Applications 拷进镜像：出件时改为挂载后再建（link_applications=False）。
    if link_applications:
        (stage / APPLICATIONS_LINK).symlink_to("/Applications")
    for shown, source in DMG_TOP.items():
        if not (dist_macos / source).exists():
            sys.exit(f"缺 {dist_macos / source}")
        clone(dist_macos / source, stage / shown)
    for shown, source in DMG_MORE.items():
        if not (dist_macos / source).exists():
            sys.exit(f"缺 {dist_macos / source}")
        clone(dist_macos / source, stage / DMG_MORE_DIR / shown)
    if background is not None:
        (stage / ".background").mkdir()
        shutil.copyfile(background, stage / ".background" / "background.tiff")
    if icon is not None:
        shutil.copyfile(icon, stage / ".VolumeIcon.icns")
    return stage


def adhoc_sign(app: Path) -> None:
    """包内容全部就位、改名之后的最后一步：临时签名（ad-hoc）重签并严格校验（主导 12-09，发布阻断项）。

    导出预设不签名（codesign/codesign=0）时，主程序上留着 Godot 官方模板的 Developer ID 签名，
    它声明有资源封印、包里却没有 _CodeSignature，带下载隔离标记时系统直接拒绝启动、连提示都不弹。
    重签后资源封印覆盖 Resources 里的三个 pck；改包目录名不影响签名。
    """
    subprocess.run(
        ["codesign", "--force", "--deep", "--sign", "-", str(app)], check=True
    )
    if not signature_valid(app):
        sys.exit(f"{app} 重签后仍通不过 codesign --verify --deep --strict")


def nested_code(app: Path) -> list[Path]:
    """包内除主程序外的可执行代码（dylib、framework、插件、helper），深的在前，供逐个签名。"""
    found: list[Path] = []
    for folder in ("Frameworks", "PlugIns", "Helpers", "XPCServices"):
        root = app / "Contents" / folder
        if not root.is_dir():
            continue
        for path in root.rglob("*"):
            if (
                path.suffix in (".framework", ".app", ".xpc", ".bundle")
                and path.is_dir()
            ):
                found.append(path)
            elif path.is_file() and not path.is_symlink() and _is_macho(path):
                found.append(path)
    return sorted(found, key=lambda p: len(p.parts), reverse=True)


def _is_macho(path: Path) -> bool:
    with path.open("rb") as handle:
        return handle.read(4) in MACHO_MAGIC


def sign_commands(app: Path, identity: str, nested: list[Path]) -> list[list[str]]:
    """Developer ID 签名：hardened runtime、时间戳；先逐个签包内代码，最后签外层并带 entitlements。"""
    base = [
        "codesign",
        "--force",
        "--options",
        "runtime",
        "--timestamp",
        "--sign",
        identity,
    ]
    commands = [[*base, str(path)] for path in nested]
    commands.append([*base, "--entitlements", str(ENTITLEMENTS), str(app)])
    return commands


def sign_app(app: Path, identity: str) -> None:
    """包内容全部就位、改名之后的最后一步签名：没给身份就临时签名，给了就 Developer ID；之后都严格校验。"""
    if not identity:
        adhoc_sign(app)
        return
    run_all(sign_commands(app, identity, nested_code(app)))
    if not signature_valid(app):
        sys.exit(f"{app} 用 {identity} 签名后通不过 codesign --verify --deep --strict")
    detail = subprocess.run(
        ["codesign", "-dv", "--verbose=4", str(app)], capture_output=True, text=True
    ).stderr
    if "runtime" not in detail or "Timestamp=" not in detail:
        sys.exit(f"{app} 签名缺 hardened runtime 或时间戳：\n{detail}")
    print(f"SIGN_OK {identity}")


def dmg_sign_commands(dmg: Path, identity: str) -> list[list[str]]:
    return [
        ["codesign", "--force", "--timestamp", "--sign", identity, str(dmg)],
        ["codesign", "--verify", "--strict", "--verbose=2", str(dmg)],
    ]


def notary_commands(dmg: Path, profile: str) -> list[list[str]]:
    """公证：提交并等待、装订票据、校验。凭据由用户本人 notarytool store-credentials 存进钥匙串，脚本只引用配置名。"""
    return [
        [
            "xcrun",
            "notarytool",
            "submit",
            str(dmg),
            "--keychain-profile",
            profile,
            "--wait",
            "--output-format",
            "json",
        ],
        ["xcrun", "stapler", "staple", str(dmg)],
        ["xcrun", "stapler", "validate", str(dmg)],
        [
            "spctl",
            "--assess",
            "--type",
            "open",
            "--context",
            "context:primary-signature",
            "-vv",
            str(dmg),
        ],
    ]


def notarize(dmg: Path, profile: str) -> None:
    submit, *rest = notary_commands(dmg, profile)
    result = subprocess.run(submit, capture_output=True, text=True)
    print(result.stdout)
    try:
        status = json.loads(result.stdout).get("status", "")
    except json.JSONDecodeError:
        status = ""
    if result.returncode != 0 or status != "Accepted":
        sys.exit(
            f"公证未通过（status={status or '未知'}）：用 xcrun notarytool log <id> --keychain-profile {profile} 看原因"
        )
    run_all(rest)
    print(f"NOTARY_OK {dmg}")


def run_all(commands: list[list[str]]) -> None:
    for argv in commands:
        subprocess.run(argv, check=True)


MANIFEST_APP_ROWS = (
    "Contents/MacOS/NewKoukai2",
    "Contents/_CodeSignature/CodeResources",
)


def check_dmg_manifest(stage: Path, plan: Plan) -> None:
    """临时签名对同样的内容逐字节一致（12-09 实测）：DMG 里那份重签后，主程序与签名清单必须和 dist 的 MANIFEST 相同。"""
    _, rows = read_manifest(plan.dist / "macos")
    digests = {relative: digest for _, digest, relative in rows}
    for tail in MANIFEST_APP_ROWS:
        expected = digests.get(f"{SOURCE_APP}/{tail}", "-")
        if expected == "-":
            continue
        if sha256_file(stage / APP_NAME / tail) != expected:
            sys.exit(
                f"DMG 里的 {tail} 与 dist 的 MANIFEST 不符：dist 的应用要先由 make_dist 临时签名"
            )


def rewrite_dmg_manifest(stage: Path, plan: Plan) -> Path:
    """Developer ID 签名带时间戳，每签一次都不同：DMG 里的 MANIFEST 按签名后的实际内容重写（platform: macos-dmg）。"""
    head, _ = read_manifest(plan.dist / "macos")
    rows = []
    total = 0
    for path in sorted(
        p for p in (stage / APP_NAME).rglob("*") if p.is_file() and not p.is_symlink()
    ):
        size = path.stat().st_size
        total += size
        rows.append(
            f"{size:>12}  {sha256_file(path)}  {path.relative_to(stage).as_posix()}"
        )
    text = (
        f"version: {head['version']}\nnumeric_version: {head['numeric_version']}\nplatform: macos-dmg\n\n"
        "大小（字节）  SHA256  路径\n"
        + "\n".join(rows)
        + f"\n合计 {len(rows)} 个文件，{total} 字节\n"
    )
    target = stage / DMG_MORE_DIR / "MANIFEST.txt"
    target.unlink(missing_ok=True)
    target.write_bytes(b"\xef\xbb\xbf" + text.replace("\n", "\r\n").encode("utf-8"))
    return target


def signature_valid(app: Path) -> bool:
    result = subprocess.run(
        ["codesign", "--verify", "--deep", "--strict", str(app)],
        capture_output=True,
        text=True,
    )
    return result.returncode == 0


def finder_script(volume: str) -> str:
    """控制访达排版的 AppleScript：图标视图、隐藏工具栏和状态栏、窗口大小、背景、各图标位置。"""
    x, y = WINDOW_ORIGIN
    width, height = WINDOW
    # bounds 含标题栏，高度多给 28 点，内容区就是 WINDOW 高。
    bounds = f"{{{x}, {y}, {x + width}, {y + height + 28}}}"
    positions = "\n".join(
        f'      set position of item "{name}" of container window to {{{px}, {py}}}'
        for name, (px, py) in ICON_POS.items()
    )
    # 打开了“显示隐藏文件”的机器上隐藏项也会出现：摆在右上角空白处，免得落在左上角把视图撑开、图标整体下移。
    positions += "\n" + "\n".join(
        f'      try\n        set position of item "{name}" of container window to {{{px}, {py}}}\n      end try'
        for name, (px, py) in HIDDEN_POS.items()
    )
    return f'''tell application "Finder"
  tell disk "{volume}"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {bounds}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to {ICON_SIZE}
    set text size of viewOptions to {TEXT_SIZE}
    set background picture of viewOptions to file ".background:background.tiff"
{positions}
    update without registering applications
    delay 2
    close
  end tell
end tell
'''


def build_dmg(plan: Plan, finder_ok: bool) -> Path | None:
    work = plan.work / "dmg"
    backgrounds = make_background(plan.repo, work / "background")
    icon = plan.repo / "game/ui/icon/app_icon.icns"
    stage = stage_macos(
        plan.dist / "macos",
        work / "stage",
        backgrounds[-1],
        icon,
        link_applications=False,
    )
    if not signature_valid(plan.dist / "macos" / SOURCE_APP):
        print(
            "DMG_WARN dist/macos 里的应用签名无效（导出模板的签名留在主程序上、没有资源封印），"
            "make_dist 应在算 MANIFEST 之前临时签名重签"
        )
    sign_app(stage / APP_NAME, plan.sign_identity)
    if plan.sign_identity:
        rewrite_dmg_manifest(stage, plan)
    else:
        check_dmg_manifest(stage, plan)
    print(f"DMG_STAGED {stage}")
    if not finder_ok:
        print(
            "DMG_STOP 下一步要用 osascript 控制访达排版，首次会弹系统授权，需要用户本人在本机点“允许”。"
        )
        print("DMG_STOP 用户准备好后加 --finder-ok 重跑。")
        return None
    writable = work / "rw.dmg"
    for path in (writable, plan.target("dmg")):
        if path.exists():
            path.unlink()
    subprocess.run(
        [
            "hdiutil",
            "create",
            "-srcfolder",
            str(stage),
            "-volname",
            VOLUME_NAME,
            "-fs",
            "HFS+",
            "-format",
            "UDRW",
            "-size",
            _dmg_size(stage),
            str(writable),
        ],
        check=True,
    )
    # 挂到自定义目录要 root（权限被拒绝），只能挂到默认的 /Volumes/<卷标>；挂载点从 plist 输出里取。
    mount = _attach(writable)
    try:
        (mount / APPLICATIONS_LINK).symlink_to("/Applications")
        subprocess.run(["SetFile", "-a", "C", str(mount)], check=True)
        # 打开“显示隐藏文件”的机器上，.background 等会露出来并把视图挤乱：打上隐藏标记，系统生成的目录推出前删掉。
        for hidden in (".background", ".VolumeIcon.icns"):
            subprocess.run(["SetFile", "-a", "V", str(mount / hidden)], check=True)
            subprocess.run(["chflags", "hidden", str(mount / hidden)], check=True)
        _drop_system_dirs(mount)
        subprocess.run(
            ["osascript", "-"], input=finder_script(VOLUME_NAME), text=True, check=True
        )
        _drop_system_dirs(mount)
        _ensure_volume_icon(mount, plan.repo / "game/ui/icon/app_icon.icns")
        subprocess.run(["sync"], check=True)
    finally:
        subprocess.run(["hdiutil", "detach", str(mount)], check=True)
    subprocess.run(
        [
            "hdiutil",
            "convert",
            str(writable),
            "-format",
            "ULFO",
            "-o",
            str(plan.target("dmg")),
        ],
        check=True,
    )
    writable.unlink()
    if plan.sign_identity:
        run_all(dmg_sign_commands(plan.target("dmg"), plan.sign_identity))
    if plan.notary_profile:
        notarize(plan.target("dmg"), plan.notary_profile)
    write_sha(plan.target("dmg"))
    print(f"DMG_OK {plan.target('dmg')}")
    return plan.target("dmg")


def _ensure_volume_icon(mount: Path, icon: Path) -> None:
    """访达排版后卷图标偶尔不见（12-09 实测），补拷并重新打标记；仍不在就停下。"""
    target = mount / ".VolumeIcon.icns"
    if not target.is_file():
        print("DMG_NOTE 访达排版后卷图标不见了，补拷")
        shutil.copyfile(icon, target)
    subprocess.run(["SetFile", "-a", "V", str(target)], check=True)
    subprocess.run(["SetFile", "-a", "C", str(mount)], check=True)
    if not target.is_file():
        sys.exit("卷图标写不进镜像")


def _drop_system_dirs(mount: Path) -> None:
    for name in (".fseventsd", ".Trashes", ".Spotlight-V100"):
        target = mount / name
        if target.exists():
            subprocess.run(["rm", "-rf", str(target)], check=False)


def _attach(image: Path) -> Path:
    if Path("/Volumes", VOLUME_NAME).exists():
        sys.exit(
            f"/Volumes/{VOLUME_NAME} 已挂着别的镜像，先推出再出 DMG（访达按卷标找窗口）"
        )
    result = subprocess.run(
        [
            "hdiutil",
            "attach",
            str(image),
            "-readwrite",
            "-noverify",
            "-noautoopen",
            "-plist",
        ],
        check=True,
        capture_output=True,
    )
    for entity in plistlib.loads(result.stdout).get("system-entities", []):
        if entity.get("mount-point"):
            return Path(entity["mount-point"])
    sys.exit("hdiutil attach 没有给出挂载点")


def _dmg_size(stage: Path) -> str:
    """读写镜像的容量：内容大小加 10% 和 200 MiB 余量（HFS+ 开销，访达还要写 .DS_Store）。"""
    used = sum(
        p.stat().st_size for p in stage.rglob("*") if p.is_file() and not p.is_symlink()
    )
    return f"{int(used * 1.1 / 1048576) + 200}m"


# ---------- Windows 安装程序 ----------


def windows_commands(plan: Plan, iscc: str) -> list[list[str]]:
    """Windows 一侧的命令：建目录、上传、编译、取回。每条是一个 argv，按顺序执行。"""
    remote = f"{REMOTE_ROOT}/{plan.version}"
    base = plan.target("setup").stem
    defines = [
        f"/DAppVer={plan.version}",
        f"/DNumVer={plan.numeric}",
        f"/DSrc={remote}/windows",
        f"/DIcon={remote}/app_icon.ico",
        f"/DOutDir={remote}/out",
        f"/DOutBase={base}",
    ]
    quoted = " ".join(f"'{d}'" for d in defines)
    compile_ps = f"& '{iscc}' {quoted} '{remote}/newkoukai2.iss'"
    make_dir = f"New-Item -ItemType Directory -Force -Path '{remote}/out' | Out-Null"
    upload = f"COPYFILE_DISABLE=1 tar -cf - -C '{plan.dist}' windows | ssh win \"tar -xf - -C {remote}\""
    return [
        ["ssh", "win", f'powershell -NoProfile -Command "{make_dir}"'],
        ["bash", "-c", upload],
        [
            "scp",
            str(ISS),
            str(plan.repo / "game/ui/icon/app_icon.ico"),
            f"win:{remote}/",
        ],
        ["ssh", "win", f'powershell -NoProfile -Command "{compile_ps}"'],
        ["scp", f"win:{remote}/out/{base}.exe", str(plan.dist) + "/"],
    ]


def find_iscc() -> str | None:
    probe = "; ".join(f"if (Test-Path '{p}') {{ '{p}' }}" for p in ISCC_CANDIDATES)
    result = subprocess.run(
        ["ssh", "win", f'powershell -NoProfile -Command "{probe}"'],
        capture_output=True,
        text=True,
        stdin=subprocess.DEVNULL,
    )
    lines = [line.strip() for line in result.stdout.splitlines() if line.strip()]
    return lines[0] if lines else None


def build_setup(plan: Plan, iscc: str | None) -> Path:
    iscc = iscc or find_iscc()
    if iscc is None:
        sys.exit("服务器上没有 Inno Setup 7（C:/Program Files/Inno Setup 7/ISCC.exe）")
    for argv in windows_commands(plan, iscc):
        subprocess.run(argv, check=True, stdin=subprocess.DEVNULL)
    write_sha(plan.target("setup"))
    print(f"SETUP_OK {plan.target('setup')}")
    return plan.target("setup")


def check_windows_dist(folder: Path) -> None:
    for name in WIN_FILES + WIN_TEXTS + ["how-to-open.txt", "licenses"]:
        if not (folder / name).exists():
            sys.exit(f"缺 {folder / name}，先跑 make_dist.py")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--dist", required=True, help="make_dist.py 的输出目录 <RC>/dist")
    ap.add_argument(
        "--repo", default=str(REPO), help="仓库检出（取图标、字体、背景素材）"
    )
    ap.add_argument("--version", help="显示版本；默认取 MANIFEST.txt")
    ap.add_argument("--numeric", help="四段数字版本；默认取 MANIFEST.txt")
    ap.add_argument("--platform", choices=("windows", "macos", "all"), default="all")
    ap.add_argument(
        "--skip-hash", action="store_true", help="MANIFEST 只核大小，不算 SHA256"
    )
    ap.add_argument("--iscc", help="服务器上 ISCC.exe 的路径；不给就在常见位置找")
    ap.add_argument(
        "--finder-ok",
        action="store_true",
        help="用户已在本机允许控制访达，DMG 才排版出件",
    )
    ap.add_argument(
        "--execute", action="store_true", help="真正出件；不给只校验、布置与打印步骤"
    )
    ap.add_argument(
        "--sign-identity",
        default="",
        help="正式版 Developer ID 签名身份（如 'Developer ID Application: …'）；不给＝临时签名",
    )
    ap.add_argument(
        "--notary-profile",
        default="",
        help="notarytool 钥匙串配置名（用户本人 store-credentials 存）；给了才上传公证",
    )
    a = ap.parse_args()
    if a.notary_profile and not a.sign_identity:
        sys.exit("--notary-profile 要和 --sign-identity 一起用：临时签名的包不能公证")
    dist = Path(a.dist).resolve()
    version, numeric = versions_from(dist)
    version = a.version or version
    numeric = a.numeric or numeric
    check_numeric(numeric)
    plan = Plan(
        dist,
        Path(a.repo).resolve(),
        version,
        numeric,
        a.sign_identity,
        a.notary_profile,
    )
    print(f"VERSION {version} {numeric}")
    platforms = ["windows", "macos"] if a.platform == "all" else [a.platform]
    for plat in platforms:
        count = verify_manifest(dist / plat, not a.skip_hash)
        print(f"MANIFEST_OK {plat} {count} 个文件")
    if "windows" in platforms:
        check_windows_dist(dist / "windows")
        if a.execute:
            build_zip(plan)
            build_setup(plan, a.iscc)
        else:
            for argv in windows_commands(plan, a.iscc or ISCC_CANDIDATES[0]):
                print("WIN_STEP", " ".join(argv))
    if "macos" in platforms:
        if a.execute:
            build_dmg(plan, a.finder_ok)
        else:
            build_dmg(plan, False)


if __name__ == "__main__":
    main()
