"""需求：DEC-SFX / REQ-M13-AUDIO   验收：ACC-M13-AUDIO
仅SFX成品导入可以省略受保护的原件/研究输入。
"""

import pytest

from tools import build_content


@pytest.mark.parametrize("steps", ["ls", "music", "music,sfx", "initial,sfx"])
def test_other_steps_require_explicit_inputs(tmp_path, steps):
    with pytest.raises(ValueError, match="只有单独sfx"):
        build_content.run_steps(steps, tmp_path, None, None, True)


def test_sfx_only_cli_passes_absent_inputs_to_copy_path(tmp_path, monkeypatch):
    calls = []

    def copied(project, original, research, verify, repo):
        calls.append((project, original, research, verify, repo))
        return {"verified": True, "errors": [], "build_mode": "published_copy"}

    monkeypatch.setitem(build_content.STEPS, "sfx", copied)
    monkeypatch.setattr(
        "sys.argv",
        ["build_content.py", "--project", str(tmp_path), "--only", "sfx", "--verify"],
    )
    assert build_content.main() == 0
    assert calls == [(tmp_path, None, None, True, build_content.REPO)]
    assert (tmp_path / "build/content-report.json").exists()
