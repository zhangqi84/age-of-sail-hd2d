"""验收：无（#326 线 4：桌面渲染器、版本号、图标与签名占位的配置守护）"""

import configparser
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def _project() -> str:
    return (ROOT / "project.godot").read_text(encoding="utf-8")


def _presets() -> dict[str, dict[str, str]]:
    parser = configparser.ConfigParser(interpolation=None, strict=False)
    parser.optionxform = str
    text = re.sub(
        r"^;.*$",
        "",
        (ROOT / "export_presets.cfg").read_text(encoding="utf-8"),
        flags=re.M,
    )
    parser.read_string(text)
    result = {}
    for section in parser.sections():
        if re.fullmatch(r"preset\.\d+", section):
            name = parser[section]["name"].strip('"')
            result[name] = {
                **dict(parser[section]),
                **{k: v.strip('"') for k, v in parser[section + ".options"].items()},
            }
    return result


def test_desktop_uses_forward_plus_and_only_mobile_platforms_use_mobile_renderer():
    """#45：Mobile 渲染器首启崩溃出在独立原型强制 --rendering-method mobile；
    正式工程桌面平台走 Forward+，不得为 Windows/macOS 覆盖成 mobile。"""
    project = _project()
    assert re.search(r'^renderer/rendering_method="forward_plus"$', project, re.M)
    overrides = re.findall(r'^renderer/rendering_method\.(\w+)="(\w+)"$', project, re.M)
    assert ("mobile", "mobile") in overrides
    for feature, method in overrides:
        if feature in ("pc", "windows", "macos", "linuxbsd"):
            assert method == "forward_plus"


def test_single_version_and_icon_source():
    project = _project()
    version = re.search(r'^config/version="(\d+\.\d+\.\d+)"$', project, re.M)
    assert version
    icon = re.search(r'^config/icon="res://([^"]+)"$', project, re.M)
    assert icon and (ROOT / icon.group(1)).is_file()
    presets = _presets()
    windows, macos = presets["Windows Desktop"], presets["macOS"]
    for key in ("application/file_version", "application/product_version"):
        assert windows[key] == "", "Windows 预设留空即取 project.godot"
    for key in ("application/short_version", "application/version"):
        assert macos[key] == "", "macOS 预设留空即取 project.godot"
    # APP-19：两个预设的图标指向与 config/icon 同源导出的多尺寸 ico / icns
    assert windows["application/icon"] == "res://game/ui/icon/app_icon.ico"
    assert macos["application/icon"] == "res://game/ui/icon/app_icon.icns"


def test_signing_stays_off_until_user_provides_certificates():
    presets = _presets()
    assert presets["Windows Desktop"]["codesign/enable"] == "false"
    assert presets["macOS"]["codesign/codesign"] == "0"
    assert presets["macOS"]["notarization/notarization"] == "0"


def test_app_icon_and_boot_splash_files():
    """APP-19：正式图标母版 1024 透明底，ico 含 16–256 七档，icns 为 Mac 图标，启动画面已接入。"""
    icon_dir = ROOT / "game/ui/icon"
    png = (icon_dir / "app_icon.png").read_bytes()
    assert png[:8] == b"\x89PNG\r\n\x1a\n"
    assert (
        int.from_bytes(png[16:20], "big") == int.from_bytes(png[20:24], "big") == 1024
    )
    ico = (icon_dir / "app_icon.ico").read_bytes()
    assert ico[:4] == b"\x00\x00\x01\x00" and int.from_bytes(ico[4:6], "little") == 7
    assert (icon_dir / "app_icon.icns").read_bytes()[:4] == b"icns"
    splash = re.search(r'^boot_splash/image="res://([^"]+)"$', _project(), re.M)
    assert splash and (ROOT / splash.group(1)).is_file()


def test_display_name_changes_but_save_directory_and_identifiers_stay():
    """2026-11-18 用户改定名“大航海时代Ⅱ RE”（此前 10-21 为“新航海时代2”）：玩家看得到的名字都改；
    存档目录、包标识保留，旧存档不能因改名换目录。"""
    project = _project()
    # 11-18：config/name 保持 ASCII，macOS 包内可执行文件（CFBundleExecutable）与基础 .pck 都随它取名为 NewKoukai2；
    # 玩家看到的名字在 name_localized（macOS 显示名、WindowTitle 窗口标题）与 Windows 版本资源里。
    assert re.search(r'^config/name="NewKoukai2"$', project, re.M)
    localized = re.search(r"^config/name_localized=\{(.*?)^\}", project, re.M | re.S)
    assert localized
    for locale, name in (
        ("en", "Daikoukai Jidai II RE"),
        ("zh_CN", "大航海时代Ⅱ RE"),
        ("zh_TW", "大航海時代Ⅱ RE"),
    ):
        assert f'"{locale}": "{name}"' in localized.group(1)
    # 自定义目录名相对系统数据目录，必须写全 Godot/app_userdata/ 才与改名前的默认目录相同。
    assert re.search(r"^config/use_custom_user_dir=true$", project, re.M)
    assert re.search(
        r'^config/custom_user_dir_name="Godot/app_userdata/NewKoukai2"$', project, re.M
    )
    presets = _presets()
    windows = presets["Windows Desktop"]
    assert windows["application/product_name"] == "大航海时代Ⅱ RE"
    assert windows["application/file_description"] == "大航海时代Ⅱ RE"
    for name in ("macOS", "iOS"):
        assert presets[name]["application/bundle_identifier"] == "org.newkoukai2.game"
    assert presets["Android"]["package/unique_name"] == "org.newkoukai2.game"
    titles = {}
    for locale in ("zh_hans", "zh_hant"):
        text = (ROOT / f"content/text/ui/{locale}.json").read_text(encoding="utf-8")
        titles[locale] = re.search(
            r'"ui:menu\.app\.title": \{\s*"text": "([^"]+)"', text
        ).group(1)
    assert titles == {"zh_hans": "大航海时代Ⅱ RE", "zh_hant": "大航海時代Ⅱ RE"}
    # 游戏名两处来源必须一致：文案键（标题菜单）与 name_localized、Windows 版本资源（主导 11-18）。
    shown = dict(re.findall(r'"(\w+)": "([^"]+)"', localized.group(1)))
    assert shown["zh_CN"] == titles["zh_hans"] == windows["application/product_name"]
    assert shown["zh_TW"] == shown["zh_HK"] == titles["zh_hant"]


def test_desktop_does_not_fall_back_to_opengl():
    """DEC-RENDER-FALLBACK（2026-10-23 用户定方案 A）：桌面不自动退到 Compatibility。

    Godot 4.7.2 默认 fallback_to_opengl3=true；HD-2D 视图在 Compatibility 下没有验证过，
    发布包又不带忠实 2D 视图，所以 Windows、macOS 上不满足 Vulkan/D3D12/Metal 时由引擎报错退出。
    移动端保持默认，等移动版开工再定。
    """
    project = (ROOT / "project.godot").read_text(encoding="utf-8")
    for platform in ("windows", "macos"):
        assert re.search(
            rf"^rendering_device/fallback_to_opengl3\.{platform}=false$", project, re.M
        ), platform
    assert not re.search(r"^rendering_device/fallback_to_opengl3=", project, re.M)
