"""需求：REQ-M01-IMAGE   验收：ACC-M01-IMAGE、ACC-X-CONTENT
人工资源族验证：同族已绑定项不能掩盖其余未绑定项。
"""


def test_audit_preserves_each_unbound_id_and_source():
    from tools.content.palette_audit import palette_audit

    views = [
        {
            "id": "family:0",
            "source": {"file": "a", "sha256": "abc"},
            "palette_id": "day",
        },
        {
            "id": "family:1",
            "source": {"file": "a", "sha256": "abc"},
            "palette_id": None,
        },
    ]
    rows = palette_audit(views)
    assert rows == [
        {
            "file": "a",
            "source_sha256": "abc",
            "resource_ids": ["family:0", "family:1"],
            "bindings": [{"palette_id": "day", "resource_ids": ["family:0"]}],
            "unbound_resource_ids": ["family:1"],
            "status": "partially_bound",
        }
    ]
