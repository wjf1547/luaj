# MiniShell LuaJ fork（3.0.2-minishell.1）

本仓库基于上游 LuaJ **3.0.2**（MIT，见 `LICENSE`），是 MiniShell 引擎自维护的 LuaJ 分支。
基线为 `daf3da9`（上游 3.0.2 最终快照，完整保留 `build.xml`、`src/jme`、`test/`、`examples/`），
在其上叠加 **5 个源文件**的最小补丁。

## 构建与验证

```bash
bash build-minishell.sh     # 仅用 JDK javac/jar，--release 8，产出 build/luaj-jse-3.0.2-minishell.1.jar
bash test-minishell.sh      # 自包含回归：format、Locale、gsub、采样钩子、abort 栈、协程取消
```

两脚本零外部依赖（不需要 bcel；上游可选的 `luajc` 未参与构建）。

## 相对上游 3.0.2 的补丁

### P1 `string.format` 收进 core，按 C/Lua 语义且 Locale 无关

上游 3.0.2 的毛病：core `StringLib` 的 `format(String,double)` 仍返回 `String.valueOf(x)`（忽略精度），
只有 `JseStringLib` 覆盖并转调 `String.format(src, x)`——依赖默认 Locale（德语/法语小数点是逗号），
且只有走 JsePlatform 的 globals 才生效。

本 fork 在 `src/core/org/luaj/vm2/lib/StringLib.java` 的 `FormatDesc` 里统一实现：

- `%f/%e/%E/%g/%G/%F`：`Locale.ROOT` 输出；精度生效（`%.1f` 1.2345 → `1.2`）；`%g` 按 C 去尾零
  （`1.23400e-05` → `1.234e-05`，`#` 保留）；`%g` 精度 0 按 C 视为 1；inf/nan 输出 `inf`/`nan`
  （大写转换符 `INF`/`NAN`）；宽度、`-`、`0`、`+`、空格、`#` 生效。
- `%s`：精度是最大输出字节数（`%.3s` "abcdef" → "abc"）；宽度/左对齐生效；仍截断内嵌 NUL。
- `%c`：宽度/左对齐生效。
- `%x/%X/%o/%u`：按无符号位模式输出（`-1` → `ffffffffffffffff` / `18446744073709551615`，
  与 C/Lua 一致，不再是 `-1`）；`#` 前缀（`0x`/`0`）与宽度/补零正确。
- `src/jse/org/luaj/vm2/lib/jse/JseStringLib.java` 不再覆盖 `format`（空子类保留二进制兼容），
  全平台走同一实现。

### P2 `string.lower/upper` 固定 `Locale.ROOT`

上游用无参 `toLowerCase()/toUpperCase()`，随设备默认 Locale 变化（土耳其语环境 `"I".toLowerCase()` → `"ı"`、
`"i".toUpperCase()` → `"İ"`）。改为 `Locale.ROOT`，与 `string.format` 一样不依赖系统语言环境。

### P3 采样式指令预算钩子（MiniShell 专用，替代 DebugLib 每指令回调）

MiniShell 的看门狗只需要「每 N 条 Lua 指令检查一次预算」，但旧实现通过替换 `globals.debuglib`
挂在 `DebugLib` 上：`LuaClosure.execute` 会**每条指令**虚调用一次 `onInstruction`，每次 Lua 函数
调用/返回还要维护 DebugLib 的 CallStack。实测（同机 JVM 基准，200 万次循环 / 30 万次函数调用）：

| 场景 | 无钩子 | 旧 DebugLib 钩子 | P3 采样 |
|---|---|---|---|
| 纯 Lua 循环 | ~83ms | ~120ms（+45%） | ~85ms（+2.8%） |
| Lua 函数调用 | ~19ms | ~47ms（+145%） | ~19.7ms（+2.8%） |

本 fork 新增：

- `Globals.instructionSampler`：`LuaClosure.execute` 每执行 4096 条指令（`INSTRUCTION_SAMPLE_MASK`）
  回调一次 `onInstructionSample(LuaClosure, int pc)`，取代每指令 `debuglib.onInstruction`。
  需要标准 debug 能力（`debug.sethook` 等）时仍可照常加载 `DebugLib`，两者可并存。
- `Globals.InstructionAbort`：采样钩子用来中止执行的 `Error` 基类。异常穿过 `LuaClosure.execute`
  时由每个活跃 Lua 帧记录 `source:line`（最多 64 帧），**正常路径零开销**；宿主据此拼出
  Lua 位置（如 `位置: main.lua:12`）并打完整栈，不再依赖 DebugLib 的 CallStack。
- `src/core/org/luaj/vm2/LuaClosure.java`：解释循环改为 `dbg != null` 才走 DebugLib，
  否则仅计数采样；`InstructionAbort` 展开时记录帧。

### P4 `LuaThread.cancel()`：关闭宿主时立即回收挂起协程线程

旧模型下挂起在 await 的协程线程卡在 `LuaThread.State.lua_yield` 的 `wait(5s)` 轮询里，只有
LuaThread 被 GC 后才会退出；宿主关闭时只清引用，热重载/切换 app 时会遗留若干 `Coroutine-N`
线程最多 5 秒。本 fork 在 `src/core/org/luaj/vm2/LuaThread.java` 增加 `cancel()`：对
SUSPENDED/INITIAL 协程置 `cancelled` + DEAD + `notifyAll()`，`lua_yield` 醒来抛 `OrphanedThread`
让 runner 线程立刻退出；宿主关闭时可对挂起协程逐一 cancel。

## 直接继承上游 3.0.2 的修复（相对 3.0.1）

- **UTF-8 字节分类**：3.0.1 的 `CHAR_TABLE` 把 `0x80–0xFF` 按 Latin-1 当字母（`0xE4='ä'` 命中
  `%w/%a`），旧 `enc` 的 `gsub("[^%w%-%._~]", ...)` 会放过 UTF-8 首字节，中文编码乱码。
  3.0.2 字符表只定义 ASCII `0–127`，已修。
- **`string.format` 浮点精度**：见 P1。

### 更正的历史记录

旧注释里“LuaJ `string.gsub` 回调返回值被当替换模板二次解析”是**误诊**：
3.0.1/3.0.2 的 `gsub` 对 function/table 替换都是直接 `Buffer.append(repl.strvalue())`，回调返回
`%E4%B8%AD` 原样输出；中文编码乱码的真实原因是上面的 `%w/%a` 字符分类。

## 仍存在、宿主侧必须守住的约束（fork 有意未改）

这些是 LuaJ 的执行模型/线程模型，改动等于重写 VM 或协程调度，收益不成比例；由 MiniShell 的 `LuaHost` 统一兜底：

1. `Globals.running` 是实例字段（非 ThreadLocal），`Globals`/`LuaTable`/字符串驻留非线程安全。
   `LuaHost.luaLock` 强制「一个 host 同一时刻只有一个线程跑 Lua」，所有入口走 `withLua*`；跨 host 可并行。
2. 每个协程对应**一条** `Coroutine-N` Java 线程：首次 `resume` 时 `new Thread`，`yield` 时 `wait`，
   后续 `resume` 用 `notify` 复用同一条，协程结束才退出（不是每次 resume 新建）。
   代价是每个事件回调/await 一条线程的创建与（等待期间的）栈占用；宿主侧应控制长 await 的协程数量，
   关闭时调 `LuaThread.cancel()` 及时回收。
3. `LuaThread.coroutine_count` 是 static，只用于线程命名，竞争不影响正确性。

## 上游 3.0.2 的已知兼容提示

- `LuaClosure.processErrorHooks` 会调用 `globals.debuglib.getCallFrame(level)`。若宿主把
  `globals.debuglib` 换成自定义 `DebugLib` 子类（且未由 `load` 初始化 `globals` 字段），
  必须覆写并委托 `getCallFrame`/`traceback`，否则协程报错会变 NPE。MiniShell 路径已不实例化
  `DebugLib`（看门狗走 `instructionSampler`），不受影响。
