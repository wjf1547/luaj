#!/usr/bin/env bash
# 构建 MiniShell LuaJ fork（upstream 3.0.2 + 5 个补丁文件）。
# 产物：build/luaj-jse-3.0.2-minishell.1.jar
# 仅用 JDK 自带 javac/jar，无外部依赖；--release 8 兼容 Android API 25。
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE"

command -v javac >/dev/null 2>&1 || { echo "javac 不在 PATH（需要 JDK 8+）" >&2; exit 1; }
command -v jar   >/dev/null 2>&1 || { echo "jar 不在 PATH（需要 JDK 8+）" >&2; exit 1; }

OUT="build/minishell"
JAR="build/luaj-jse-3.0.2-minishell.1.jar"

rm -rf "$OUT"
mkdir -p "$OUT/classes"
find src/core src/jse/org/luaj/vm2/lib -name '*.java' | sort > "$OUT/sources.txt"
echo "== 编译 luaj ($(wc -l < "$OUT/sources.txt") 个源文件) =="
javac -nowarn -encoding UTF-8 --release 8 -d "$OUT/classes" @"$OUT/sources.txt"

cat > "$OUT/MANIFEST.MF" <<'EOF'
Manifest-Version: 1.0
Implementation-Title: MiniShell LuaJ (upstream 3.0.2 + patches)
Implementation-Version: 3.0.2-minishell.1
Implementation-Vendor: MiniShell
EOF

jar cfm "$JAR" "$OUT/MANIFEST.MF" -C "$OUT/classes" .
echo "== 产出 $JAR =="
ls -l "$JAR"
