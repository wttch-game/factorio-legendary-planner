# Factorio Legendary Planner

在 Factorio 2.1 太空时代中计算不同品质的每分钟产量、外部原料消耗和回收负载。可从游戏内选取配方、手动配置插件和信标，或绑定已放置的机器读取实际效果。

## 安装

需要 Factorio 2.1.13 或更高的 2.1 版本，启用太空时代、品质和回收模组。使用 Python 3 在仓库根目录运行以下命令，无需安装第三方依赖。

```sh
python package_legendary_rates.py
```

将生成的 `legendary-rates_0.1.1.zip` 放进游戏的 `mods` 目录，启用后进入存档，点击左上角 Mod 按钮框中的品质插件图标「传奇产线」。首条预设通过蓝板合成、回收和分级重制获取最高品质的绿板和红板。

[使用说明与计算范围](legendary-rates/README.md)

## 测试

在仓库根目录用 Lua 5.2 运行下列脚本。运行时测试使用模拟接口，实际游戏中的界面与模组兼容性还需在客户端验证。

```sh
lua tests/solver_test.lua
lua tests/legendary_runtime.lua
```
