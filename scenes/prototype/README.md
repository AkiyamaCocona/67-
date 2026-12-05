# 1 星棋子原型

最小可玩原型：验证「1 星普通棋子」的移动、攻击、2D 棋子表现。

## 运行

在 Godot 4.7 打开项目后，按 F6 运行：

```text
res://scenes/prototype/PiecePlayground.tscn
```

或命令行：

```bash
godot --path . res://scenes/prototype/PiecePlayground.tscn
```

## 当前规则

- 棋子：`ink_blade`，`rarity=1`，HP 70，ATK 12，MOV 3。
- 移动：上下左右 BFS，最多 3 格；单位阻挡路径。
- 攻击：`attack_pattern="any"` + `rng=1` → 周围 8 格。
- 每回合移动/攻击二选一；行动后点「下一回合」重置。
- 敌人是木桩：HP 30，DEF 2，不行动。

## 2D 表现

- 棋子是 2D 平面圆盘，不是 3D 模型。
- 阴影、选中金环、攻击缩放、命中粒子只做层次感。
- 选取靠棋盘格子 + 棋子自身范围，不依赖 3D 射线。

## 后续

- 接入正式 `MatchState` / `ActivationQueue` / 回合流程。
- 增加更多 1 星棋子与技能。
- 把 2D 棋子图标换成正式资产（`assets/art/pieces/...`）。
