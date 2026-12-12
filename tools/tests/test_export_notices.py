"""验收：无（发布包第三方许可与致谢的完整性自检）"""

from pathlib import Path
import re
import subprocess

from tools.export import build_notices

ROOT = Path(__file__).resolve().parents[2]


def test_committed_license_bundle_is_current():
    assert build_notices.is_current(ROOT)


def test_every_shipped_license_file_is_bundled_verbatim():
    bundle = (ROOT / build_notices.OUTPUT).read_text(encoding="utf-8")
    shipped = sorted(
        path.relative_to(ROOT).as_posix()
        for pattern in ("content/fonts/**/*", "content/music/**/licenses/*")
        for path in ROOT.glob(pattern)
        if path.is_file() and re.search(r"(ofl|licen[cs]e)", path.name, re.I)
    )
    assert shipped
    listed = [path for _, _, path in build_notices.SOURCES]
    assert shipped == sorted(listed)
    for path in listed:
        text = (ROOT / path).read_text(encoding="utf-8").replace("\r\n", "\n")
        assert text.rstrip("\n") in bundle


def test_musescore_acknowledgements_are_listed_in_notices():
    notices = (ROOT / "THIRD_PARTY_NOTICES.md").read_text(encoding="utf-8")
    for credit in (
        "FluidR3 (original version) by Frank Wen",
        "Mono conversion (FluidR3Mono) by Michael Cowgill",
        "Adaptation for MuseScore_General.sf2 by S. Christian Collins",
        "Temple Blocks instrument provided by Ethan Winer",
        "Drumline Cymbals provided by Michael Schorsch",
    ):
        assert credit in notices


def test_release_presets_pack_the_license_bundle():
    presets = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
    filters = re.findall(r'^include_filter="([^"]*)"', presets, re.M)
    assert filters and all(build_notices.OUTPUT in row.split(",") for row in filters)


def test_package_copies_notices_and_dumps_engine_licenses(tmp_path, monkeypatch):
    calls = []

    def fake_run(command, **kwargs):
        calls.append(command)
        Path(command[-1]).write_text("Godot Engine", encoding="utf-8")

    monkeypatch.setattr(build_notices.subprocess, "run", fake_run)
    written = build_notices.package("godot", ROOT, tmp_path / "licenses")
    assert sorted(path.name for path in written) == [
        "GODOT_LICENSES.txt",
        "THIRD_PARTY_LICENSES.txt",
        "THIRD_PARTY_NOTICES.md",
    ]
    assert "res://tools/export/dump_engine_licenses.gd" in calls[0]


MODEL_SUFFIXES = {".gltf", ".glb", ".fbx", ".obj", ".dae", ".blend"}
# 导出预设 exclude_filter 排除的顶层目录；带 .gdignore 的目录 Godot 不导入，也不会进包。
EXCLUDED_TOP = {"tests", "tools", "docs", "prototypes", "addons"}


def _exportable(relative: Path, ignored: set[str]) -> bool:
    """ignored：仓库里登记的 .gdignore 所在目录。稀疏检出（slim_wt.sh 跳过 art_source/）时
    这些文件不在磁盘上，只看磁盘会把 art_source 下的模型误判成可导出；磁盘上另有的也算。"""
    if relative.parts[0] in EXCLUDED_TOP:
        return False
    for depth in range(1, len(relative.parts)):
        directory = Path(*relative.parts[:depth])
        if (
            directory.as_posix() in ignored
            or (ROOT / directory / ".gdignore").is_file()
        ):
            return False
    return True


def test_cc0_models_stay_out_of_release_packages_unless_registered():
    """外部 CC0 3D 模型（如原型用 KayKit）若落进可导出目录必须先登记许可。"""
    tracked = subprocess.run(
        ["git", "ls-files"], cwd=ROOT, capture_output=True, text=True, check=True
    ).stdout.splitlines()
    models = [
        Path(path)
        for path in tracked
        if Path(path).suffix.lower() in MODEL_SUFFIXES
        and not path.startswith("content/art/hd2d/")
    ]
    ignored = {
        Path(path).parent.as_posix()
        for path in tracked
        if Path(path).name == ".gdignore"
    }
    leaked = [path.as_posix() for path in models if _exportable(path, ignored)]
    assert leaked == [], (
        "外部模型进了可导出目录，先在 THIRD_PARTY 与 build_notices 登记许可"
    )
    notices = (ROOT / "THIRD_PARTY_NOTICES.md").read_text(encoding="utf-8")
    for license_file in sorted(
        {path.parent / "License.txt" for path in models if "models_cc0" in path.parts}
    ):
        assert license_file.as_posix() in tracked, license_file
        assert license_file.as_posix() in notices


def test_build_source_audio_is_not_imported_twice():
    """运行时只读 data/ 下的构建产物；素材源目录被引擎导入会在发布包里重复一份。"""
    for directory in ("content/music/remaster", "content/audio/sfx"):
        assert (ROOT / directory / ".gdignore").is_file(), directory
