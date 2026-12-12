"""KAO同字节五层资源接口：只保留并组合raw-format2，不推断DOS消费者或配色。"""


def compose(raw: bytes, bank: int, descriptor: int, recipe: dict) -> bytes:
    if (
        not recipe["bank_range"][0] <= bank <= recipe["bank_range"][1]
        or not 0 <= descriptor < 16384
    ):
        raise ValueError("合成头像选择器越界")
    stride = max(
        layer["base"] + layer["count"] * layer["stride"] for layer in recipe["layout"]
    )
    base = recipe["tail_start"] + bank * stride
    result = bytearray(recipe["output_bytes"])
    for layer in recipe["layout"]:
        index = descriptor >> layer["shift"] & layer["mask"]
        start, count = base + layer["base"] + index * layer["stride"], layer["stride"]
        target = layer["dest"]
        if (
            index >= layer["count"]
            or start + count > len(raw)
            or target + count > len(result)
        ):
            raise ValueError("合成头像源/目标跨度越界")
        if layer["op"] == "replace":
            result[target : target + count] = raw[start : start + count]
        elif layer["op"] == "OR":
            for i, value in enumerate(raw[start : start + count]):
                result[target + i] |= value
        else:
            raise ValueError("未知头像组合操作")
    return bytes(result)
