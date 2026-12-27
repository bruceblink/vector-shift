# 装配站环境美术

`station-wall.svg` 和 `station-gantry.svg` 是原创环境图形。墙面宽 1280 px，高 520 px，从视口 y=80 延伸到地面。桁架宽 1192 px，高 48 px。灰蓝钢材、沉暗凹槽与低饱和锈色用于背景。局内的青色、琥珀色和红色提示由 Godot 绘制。

使用 [Agent Sprite Forge](https://github.com/0x0funky/agent-sprite-forge/tree/dfdb45086a2a660443215f5780d73c1b0bae401a) 提交 `dfdb45086a2a660443215f5780d73c1b0bae401a` 的 `codeart2d` 烘焙。使用 `resvg-py` 0.5.0。图形由代码绘制，未使用图像模型。`station-palette.json` 提供两张图共用的钢材和锈色。

在仓库根目录运行下列命令。将 `<forge>` 换成该仓库的本地目录，并为每次烘焙指定新的输出目录。

```text
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-wall.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/wall --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-gantry.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/gantry --backend resvg_py --strict-qc
```

检查各输出的 `codeart-meta.json` 和 `base/` 中的 PNG，再将验收后的 PNG 放入 `assets/assembly_station/`。两张现有 PNG 均通过 Forge 的可移植 SVG 检查。Godot 由场景逻辑加载这些 PNG。
