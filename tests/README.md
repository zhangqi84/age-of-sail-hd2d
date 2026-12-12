# 测试入口（K16 / TS-1）

GUT 固定为 9.7.1，上游提交 `aeb5d4f3f7f0a6c9b5e178876d6c99b791fda605`，
只引入上游 `addons/gut/`，保留其中 `LICENSE.md`，不改第三方源码。
这四个目录中的示例仅验证测试基础设施，不代表游戏规则验收。

使用官方 Godot 4.7.2.stable。Windows PowerShell：

```powershell
$env:GODOT_BIN = '你的 Godot 控制台可执行文件绝对路径'
./tools/run_tests.ps1
```

若 Windows 默认执行策略阻止脚本，可仅对本次进程使用
`powershell -NoProfile -ExecutionPolicy Bypass -File tools/run_tests.ps1`，不修改系统策略。

macOS、Linux 或 Windows Git Bash：

```bash
GODOT_BIN='/你的/godot/可执行文件路径' bash tools/run_tests.sh
```

入口先执行无头导入，再递归运行 unit、flows、data、game 四类测试。
不会启动冻结原型的主场景；无需在 project.godot 中启用编辑器插件。
按 Issue #3 的批准升级至 9.7.1，以兼容 Godot 4.7.2 的警告设置；
不保留无效的 `debug/gdscript/warnings/exclude_addons` 配置。
入口仍检查引擎 ERROR 与脚本错误日志；不会仅凭测试计数判断成功。
Godot 路径缺失、版本不符、导入失败或测试失败应返回非零。

Python 3.11+ 建议使用独立虚拟环境：

```bash
python -m pip install -r tools/requirements.txt
python -m pytest tools/tests
python -m ruff check tools/tests
python -m ruff format --check tools/tests
gdlint tests
gdformat --check tests
```

第三方 addons 不纳入本项目的代码风格改写。引擎导入缓存与 Python 缓存不提交。
测试失败路径由维护者临时把 unit 示例中的正确期望值改错验证，再恢复后提交；
不得提交永久失败测试，也不得把未运行的检查写成通过。
