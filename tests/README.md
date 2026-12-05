# 测试

## 运行

```bash
godot --headless --path . -s tests/test_runner.gd
```

带过滤：

```bash
godot --headless --path . -s tests/test_runner.gd -- --filter=damage
```

棋盘样式检查（默认棋盘 + 1 星棋子）：

```bash
godot --headless --path . -s tests/integration/board_style_check.gd
```

## 结构

```text
tests/
├─ test_case.gd        # 断言基类
├─ test_runner.gd      # 扫描 tests/unit/**/*.gd，运行 test_* 方法
└─ unit/
   └─ smoke/
      └─ test_smoke.gd
```

## 写测试

```gdscript
extends TestCase

func test_damage_physical_with_def_returns_mitigated() -> void:
    assert_eq(16, 16)
```

- 测试文件放 `tests/unit/<area>/test_<behavior>.gd`。
- 方法名以 `test_` 开头。
- 用 `assert_eq` / `assert_true` / `assert_almost_eq` 等断言。
- 失败会打印文件、方法、期望值、实际值；有失败时进程退出码非 0。
