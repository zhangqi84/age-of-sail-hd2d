# 人工语言包与格式化期望

本目录只含人工文案。格式化期望来自 MOD13:DOS-CH:RULE:FORMAT 与 native-evidence 的 formatter（9394–959E），不运行原版代码。

- 94D7/94B1–94B7：负数参数槽原地取负；同一次format调用中再次使用该参数可观察到变更。TextRef.args由调用方所有，format入口复制一次；重复格式化同一TextRef应得到相同结果，不把原版栈槽副作用扩大成共享对象写回。
- 9534–9541：先输出补位字符，随后输出含负号的缓冲，因此05d/-3是000-3。
- 94E4–94F9与9548–9559：先按完整字节长度算补位，然后应用字符串精度。
- 951D–9529：数字格式取消精度限制。
- 32位数在现代TextRef中是一个int参数，不模拟原版调用栈的两个WORD。

## menu_text_bindings.json（ACC-M13-INPUT-C10 核对数据）

由 `tools/content/menu_text_check.py` 生成，只含 ID、菜单序号、字节长度与 SHA，不含原版中文或英文文案：

```
python -m tools.content.menu_text_check --research <研究 exports 目录> --data <内容构建产物 data 目录> --output tests/oracles/text/menu_text_bindings.json
```

- 研究输入经 `docs/inputs/research-exports.sha256` 校验：MENU.DAT 61 个菜单、289 条文案（`menu-resource-interfaces.json`、`all-menu-texts.json`），40 个普通设施命令与补给港 3 个命令的中英文菜单位置（`command-bindings.json`、`supply-variants.json`）。
- `menus[].entries[]`：每条文案的菜单位置、资源 ID、原字节 SHA、调用场景 ID、在 `data/text` 三个语言包中的导入状态，以及引用它的游戏菜单键（`content/text/ui`）。
- `commands[]`：中文菜单序号、英文菜单序号与英文标签 SHA；`index_differs`、`selector_differs` 标出中英文差异。
- `summary.body_sha256` 是 `menus`、`commands`、`problems` 的规范 JSON 摘要；`problems` 非空时脚本以 1 退出。
- 当前结果：61 菜单、289 条文案，其中 67 条被 77 个游戏菜单键引用（17 个菜单）；43 个命令全部绑定到游戏菜单键，中英文序号差异 0，问题 0。
