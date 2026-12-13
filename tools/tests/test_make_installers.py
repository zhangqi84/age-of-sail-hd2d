"""验收：无（发布工具，不属游戏规则；用户 12-09 定 0.9.0 出 Windows 安装程序、免安装 zip 与 macOS DMG）

分发件脚本（tools/release/make_installers.py、installer/newkoukai2.iss）：只查不依赖 Inno Setup、访达与服务器的部分。
"""

from __future__ import annotations

import hashlib
import importlib.util
import sys
import zipfile
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
ISS = ROOT / "tools/release/installer/newkoukai2.iss"


@pytest.fixture(scope="module")
def mi():
    spec = importlib.util.spec_from_file_location(
        "make_installers_t", ROOT / "tools/release/make_installers.py"
    )
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def _manifest(folder: Path, platform: str, version: str, numeric: str) -> None:
    rows = []
    for path in sorted(
        p for p in folder.rglob("*") if p.is_file() and p.name != "MANIFEST.txt"
    ):
        data = path.read_bytes()
        rows.append(
            f"{len(data):>12}  {hashlib.sha256(data).hexdigest()}  {path.relative_to(folder).as_posix()}"
        )
    head = f"version: {version}\nnumeric_version: {numeric}\nplatform: {platform}\n\n大小（字节）  SHA256  路径\n"
    text = head + "\n".join(rows) + f"\n合计 {len(rows)} 个文件\n"
    (folder / "MANIFEST.txt").write_bytes(
        b"\xef\xbb\xbf" + text.replace("\n", "\r\n").encode("utf-8")
    )


def _fake_dist(
    root: Path, mi, version: str = "0.9.0-rc30", numeric: str = "0.9.0.30"
) -> Path:
    dist = root / "dist"
    win = dist / "windows"
    mac = dist / "macos"
    for folder in (win, mac):
        (folder / "licenses").mkdir(parents=True)
        (folder / "licenses/godot.txt").write_text("x", encoding="utf-8")
        for name in [*mi.WIN_TEXTS, "how-to-open.txt"]:
            if name != "MANIFEST.txt":
                (folder / name).write_text(name, encoding="utf-8")
    for name in mi.WIN_FILES:
        (win / name).write_bytes(name.encode())
    _bundle(mac, "NewKoukai2.app")
    _manifest(win, "windows", version, numeric)
    _manifest(mac, "macos", version, numeric)
    return dist


def _plan(mi, dist: Path):
    version, numeric = mi.versions_from(dist)
    return mi.Plan(dist, ROOT, version, numeric)


def test_iss_is_utf8_bom_crlf():
    raw = ISS.read_bytes()
    assert raw.startswith(b"\xef\xbb\xbf"), "Inno Setup 要带 BOM 的 UTF-8，中文才不乱码"
    assert b"\r\n" in raw and b"\n" not in raw.replace(b"\r\n", b"")


def test_iss_key_directives():
    text = ISS.read_text(encoding="utf-8-sig")
    assert "AppId={{C7D0B795-29F6-49B1-A847-D6B023D31D50}" in text, (
        "AppId 各版共用，改了新版就不能覆盖旧版"
    )
    for line in [
        "SetupArchitecture=x64",
        "ArchitecturesInstallIn64BitMode=x64compatible",
        "PrivilegesRequired=lowest",
        "PrivilegesRequiredOverridesAllowed=dialog",
        "DefaultDirName={autopf}\\NewKoukai2",
        "VersionInfoVersion={#NumVer}",
        "AppVersion={#AppVer}",
        "DiskSpanning=no",
        "SolidCompression=no",
        "compiler:Languages\\ChineseSimplified.isl",
        "compiler:Languages\\ChineseTraditional.isl",
    ]:
        assert line in text, line
    assert "[UninstallDelete]" not in text, "卸载不删存档"
    assert "app_userdata\\NewKoukai2" in text, "卸载完成提示存档位置"
    desktop = next(
        line for line in text.splitlines() if line.startswith('Name: "desktopicon"')
    )
    assert "unchecked" not in desktop, "桌面快捷方式默认勾上（用户 12-09）"


def test_iss_installs_every_dist_file(mi):
    text = ISS.read_text(encoding="utf-8-sig")
    for name in mi.WIN_FILES + mi.WIN_TEXTS:
        assert f'Source: "{{#Src}}\\{name}"' in text, name
    art = next(line for line in text.splitlines() if "\\art.pck" in line)
    assert "nocompression" in art, "art.pck 压不动，原样存放"
    files = text.split("\n[Files]\n")[1].split("\n[Icons]\n")[0]
    assert 'Source: "{#Src}\\how-to-open.txt"' in files, (
        "README 指向 how-to-open，安装版也带上"
    )
    icons = text.split("\n[Icons]\n")[1].split("\n[Run]\n")[0]
    assert "how-to-open.txt" in icons, "开始菜单有打开说明"


def test_numeric_version_checked(mi):
    mi.check_numeric("0.9.0.30")
    for bad in ["0.9.0", "0.9.0.x", "0.9.0.70000"]:
        with pytest.raises(SystemExit):
            mi.check_numeric(bad)


def test_versions_from_manifest(mi, tmp_path):
    dist = _fake_dist(tmp_path, mi)
    assert mi.versions_from(dist) == ("0.9.0-rc30", "0.9.0.30")
    _manifest(dist / "macos", "macos", "0.9.0-rc29", "0.9.0.29")
    with pytest.raises(SystemExit):
        mi.versions_from(dist)


def test_manifest_catches_changed_file(mi, tmp_path):
    dist = _fake_dist(tmp_path, mi)
    assert mi.verify_manifest(dist / "windows", True) >= len(mi.WIN_FILES)
    (dist / "windows/art.pck").write_bytes(b"other!!")
    with pytest.raises(SystemExit):
        mi.verify_manifest(dist / "windows", True)


def test_windows_commands_pass_versions(mi, tmp_path):
    plan = _plan(mi, _fake_dist(tmp_path, mi))
    steps = [" ".join(argv) for argv in mi.windows_commands(plan, "C:/ISCC.exe")]
    compile_step = next(step for step in steps if "ISCC.exe" in step)
    assert "/DAppVer=0.9.0-rc30" in compile_step
    assert "/DNumVer=0.9.0.30" in compile_step
    assert "/DOutBase=newkoukai2-0.9.0-rc30-windows-setup" in compile_step
    assert any("COPYFILE_DISABLE=1 tar" in step for step in steps), "tar 去掉 ._ 文件"
    assert steps[-1].startswith("scp win:") and steps[-1].endswith(str(plan.dist) + "/")


def test_portable_zip(mi, tmp_path):
    plan = _plan(mi, _fake_dist(tmp_path, mi))
    target = mi.build_zip(plan)
    assert target == plan.dist / "newkoukai2-0.9.0-rc30-windows.zip"
    with zipfile.ZipFile(target) as archive:
        names = set(archive.namelist())
        top = "NewKoukai2-0.9.0-rc30/"
        assert {top + n for n in mi.WIN_FILES} <= names, "四个文件同在一个文件夹"
        assert top + "how-to-open.txt" in names and top + "MANIFEST.txt" in names
        assert archive.getinfo(top + "art.pck").compress_type == zipfile.ZIP_STORED
    assert (plan.dist / (target.name + ".sha256")).is_file()


def test_stage_macos_layout(mi, tmp_path):
    dist = _fake_dist(tmp_path, mi)
    stage = mi.stage_macos(dist / "macos", tmp_path / "stage", None, None)
    assert (stage / mi.APP_NAME / "Contents/MacOS/NewKoukai2").is_file(), (
        "只改包目录名，可执行文件名不变"
    )
    assert (
        mi.APP_NAME == "大航海时代\u2161 RE.app"
        and mi.VOLUME_NAME == "大航海时代\u2161 RE"
    ), "全角Ⅱ"
    assert (
        stage / mi.APPLICATIONS_LINK
    ).is_symlink() and mi.APPLICATIONS_LINK == "应用程序"
    visible = {p.name for p in stage.iterdir() if not p.name.startswith(".")}
    assert visible == {mi.APP_NAME, mi.APPLICATIONS_LINK}, (
        "DMG 窗口只保留游戏应用与应用程序替身，不放说明文档"
    )
    assert set(mi.ICON_POS) == {mi.APP_NAME, mi.APPLICATIONS_LINK}


def test_finder_script_places_every_icon(mi):
    script = mi.finder_script(mi.VOLUME_NAME)
    assert f'tell disk "{mi.VOLUME_NAME}"' in script
    for name in mi.ICON_POS:
        assert f'item "{name}"' in script, name
    assert (
        'background picture of viewOptions to file ".background:background.tiff"'
        in script
    )


def test_dmg_stops_before_finder(mi, tmp_path, capsys):
    plan = _plan(mi, _fake_dist(tmp_path, mi))
    assert mi.build_dmg(plan, False) is None, "没有用户授权就停在访达这一步"
    assert "DMG_STOP" in capsys.readouterr().out
    assert not plan.target("dmg").exists()
    assert (plan.work / "dmg/stage/.background/background.tiff").is_file()


def test_background_sizes(mi, tmp_path):
    made = mi.make_background(ROOT, tmp_path)
    from PIL import Image

    assert Image.open(made[0]).size == mi.WINDOW
    assert Image.open(made[1]).size == (mi.WINDOW[0] * 2, mi.WINDOW[1] * 2)


def test_layout_fits_without_scrollbars(mi):
    """图标（96 点）连文字标签都在内容区内；隐藏项同样不越界，文字标签按 120 点宽算。"""
    width, height = mi.WINDOW
    half = mi.ICON_SIZE / 2
    for name, (x, y) in {**mi.ICON_POS, **mi.HIDDEN_POS}.items():
        assert max(half, 60) <= x <= width - max(half, 60), name
        assert y - half >= 0 and y + half + 24 <= height, name
    assert mi.ICON_POS[mi.APP_NAME][1] - half >= mi.TOP_INSET + 60, (
        "大标题与标题栏之间留白"
    )


def _bundle(root: Path, name: str) -> Path:
    """最小的 .app：可执行文件是一段 shell 脚本，codesign 照样能临时签名和校验。"""
    app = root / name
    (app / "Contents/MacOS").mkdir(parents=True)
    (app / "Contents/Resources").mkdir()
    (app / "Contents/Resources/art.pck").write_bytes(b"pck")
    exe = app / "Contents/MacOS/NewKoukai2"
    exe.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
    exe.chmod(0o755)
    (app / "Contents/Info.plist").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>'
        "<key>CFBundleExecutable</key><string>NewKoukai2</string>"
        "<key>CFBundleIdentifier</key><string>org.newkoukai2.game</string>"
        "<key>CFBundlePackageType</key><string>APPL</string></dict></plist>\n",
        encoding="utf-8",
    )
    return app


@pytest.mark.skipif(sys.platform != "darwin", reason="codesign 只在 macOS 上有")
def test_signed_app_passes_strict_verify(mi, tmp_path):
    """产出的 .app 必须通过 codesign --verify --deep --strict（主导 12-09 发布阻断项）。"""
    app = _bundle(tmp_path, mi.APP_NAME)
    assert not mi.signature_valid(app), "没签名的包不能当成有效"
    mi.adhoc_sign(app)
    assert mi.signature_valid(app)
    (app / "Contents/Resources/art.pck").write_bytes(b"changed")
    assert not mi.signature_valid(app), (
        "签名后再改 Resources 就失效：重签必须是最后一步"
    )


def test_developer_id_sign_order(mi, tmp_path):
    """正式版：包内代码逐个签（深的先签）再签外层；都带 hardened runtime 与时间戳；entitlements 只给外层。"""
    app = tmp_path / "x.app"
    inner = [
        app / "Contents/Frameworks/a.framework",
        app / "Contents/Frameworks/libb.dylib",
    ]
    commands = mi.sign_commands(app, "Developer ID Application: Test (TEAM)", inner)
    assert [c[-1] for c in commands] == [*map(str, inner), str(app)]
    for argv in commands:
        assert argv[:2] == ["codesign", "--force"]
        assert "--options" in argv and argv[argv.index("--options") + 1] == "runtime"
        assert "--timestamp" in argv
    assert all("--entitlements" not in argv for argv in commands[:-1])
    assert commands[-1][commands[-1].index("--entitlements") + 1] == str(
        mi.ENTITLEMENTS
    )


def test_entitlements_minimal_and_no_debugging(mi):
    import plistlib

    data = plistlib.loads(mi.ENTITLEMENTS.read_bytes())
    assert data == {}, "最小集为空；加项要先在本机试签验证（见文件内说明）"
    assert "get-task-allow" in mi.ENTITLEMENTS.read_text(encoding="utf-8"), (
        "文件里写明了不开 debugging 的理由"
    )


def test_nested_code_finds_dylibs_deepest_first(mi, tmp_path):
    app = _bundle(tmp_path, "y.app")
    lib = app / "Contents/Frameworks/libz.dylib"
    lib.parent.mkdir(parents=True)
    lib.write_bytes(b"\xcf\xfa\xed\xfe" + b"\0" * 16)
    fw = app / "Contents/Frameworks/Q.framework/Versions/A"
    fw.mkdir(parents=True)
    (app / "Contents/Frameworks/readme.txt").write_text("x", encoding="utf-8")
    found = mi.nested_code(app)
    assert lib in found and app / "Contents/Frameworks/Q.framework" in found
    assert app / "Contents/Frameworks/readme.txt" not in found
    assert app / "Contents/MacOS/NewKoukai2" not in found, "主程序随外层一起签"


def test_notary_commands_use_keychain_profile(mi, tmp_path):
    dmg = tmp_path / "x.dmg"
    steps = [" ".join(argv) for argv in mi.notary_commands(dmg, "nk2-notary")]
    assert (
        steps[0].startswith("xcrun notarytool submit")
        and "--keychain-profile nk2-notary" in steps[0]
    )
    assert "--wait" in steps[0]
    assert "--password" not in " ".join(steps) and "--apple-id" not in " ".join(
        steps
    ), "不碰账号密码"
    assert steps[1] == f"xcrun stapler staple {dmg}"


def test_dmg_manifest_rewritten_for_signed_app(mi, tmp_path):
    plan = _plan(mi, _fake_dist(tmp_path, mi))
    stage = mi.stage_macos(plan.dist / "macos", tmp_path / "stage", None, None)
    target = mi.rewrite_dmg_manifest(stage, plan)
    assert stage not in target.parents, "签名清单写到工作目录，不放进 DMG 窗口"
    head, rows = mi.read_manifest(target.parent)
    assert head["platform"] == "macos-dmg" and head["version"] == "0.9.0-rc30"
    assert any(r[2] == f"{mi.APP_NAME}/Contents/MacOS/NewKoukai2" for r in rows)


def test_dmg_manifest_mismatch_stops(mi, tmp_path):
    plan = _plan(mi, _fake_dist(tmp_path, mi))
    stage = mi.stage_macos(plan.dist / "macos", tmp_path / "stage", None, None)
    mi.check_dmg_manifest(stage, plan)
    (stage / mi.APP_NAME / "Contents/MacOS/NewKoukai2").write_text(
        "#!/bin/sh\nexit 1\n", encoding="utf-8"
    )
    with pytest.raises(SystemExit):
        mi.check_dmg_manifest(stage, plan)
