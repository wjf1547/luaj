#!/usr/bin/env bash
# MiniShell LuaJ fork 自包含回归测试（无 MiniShell 宿主依赖）。
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE"

CLASSES="build/minishell/classes"
[ -d "$CLASSES" ] || bash build-minishell.sh

T="build/minishell-test"
rm -rf "$T" && mkdir -p "$T/src" "$T/out"

cat > "$T/src/ForkTest.java" <<'JAVA'
import org.luaj.vm2.*;
import org.luaj.vm2.lib.jse.*;
import java.util.Locale;

public class ForkTest {
    static int passed = 0, failed = 0;

    static void check(String name, Object actual, Object expected) {
        boolean ok = expected == null ? actual == null : expected.equals(actual);
        if (ok) { passed++; }
        else { failed++; System.out.println("FAIL " + name + ": got [" + actual + "], want [" + expected + "]"); }
    }

    static String lua(Globals g, String code) {
        return g.load(code, "t").call().tojstring();
    }

    public static void main(String[] args) throws Exception {
        Locale orig = Locale.getDefault();
        try {
            Locale.setDefault(Locale.GERMANY);
            Globals g = JsePlatform.standardGlobals();
            check("%.1f 1.2345", lua(g, "return string.format('%.1f', 1.2345)"), "1.2");
            check("%.2f 3.14159", lua(g, "return string.format('%.2f', 3.14159)"), "3.14");
            check("%5.2f", lua(g, "return string.format('%5.2f', 3.14159)"), " 3.14");
            check("%06.2f", lua(g, "return string.format('%06.2f', -3.14159)"), "-03.14");
            check("%.3s", lua(g, "return string.format('%.3s', 'abcdef')"), "abc");
            check("%5s", lua(g, "return string.format('%5s', 'ab')"), "   ab");
            check("%g", lua(g, "return string.format('%g', 0.00001234)"), "1.234e-05");
            check("%f inf", lua(g, "return string.format('%f', 1/0)"), "inf");
            check("%x -1", lua(g, "return string.format('%x', -1)"), "ffffffffffffffff");
            check("%u -1", lua(g, "return string.format('%u', -1)"), "18446744073709551615");
            check("lower de", lua(g, "return string.lower('ABC')"), "abc");
            check("upper de", lua(g, "return string.upper('abc')"), "ABC");
        } finally {
            Locale.setDefault(orig);
        }

        Locale.setDefault(new Locale("tr", "TR"));
        try {
            Globals g = JsePlatform.standardGlobals();
            check("lower tr-TR", lua(g, "return string.lower('I')"), "i");
            check("upper tr-TR", lua(g, "return string.upper('i')"), "I");
            check("format tr-TR", lua(g, "return string.format('%.2f', 3.14159)"), "3.14");
        } finally {
            Locale.setDefault(orig);
        }

        Globals g = JsePlatform.standardGlobals();
        check("gsub fn %XX", lua(g, "return ('x'):gsub('x', function() return '%E4%B8%AD' end)"), "%E4%B8%AD");
        check("gsub table %41", lua(g, "return ('x'):gsub('x', {x='%41'})"), "%41");
        check("utf8 enc", lua(g,
            "local function enc(s) return (s:gsub('[^%w%-%._~]', function(c) return string.format('%%%02X', string.byte(c)) end)) end return enc('中文')"),
            "%E4%B8%AD%E6%96%87");

        // P3: sampler frequency
        final int[] samples = {0};
        g.instructionSampler = new Globals.InstructionSampler() {
            @Override public void onInstructionSample(org.luaj.vm2.LuaClosure c, int pc) { samples[0]++; }
        };
        g.load("local s=0 for i=1,100000 do s=s+i end return s", "s").call();
        check("sampler count", samples[0] > 0 && samples[0] < 5000, true);

        // P3: InstructionAbort frame trace
        final Globals ga = JsePlatform.standardGlobals();
        final int[] n = {0};
        ga.instructionSampler = new Globals.InstructionSampler() {
            @Override public void onInstructionSample(org.luaj.vm2.LuaClosure c, int pc) {
                if (++n[0] == 1) throw new Globals.InstructionAbort("stop");
            }
        };
        String f0 = "?", f1 = "?";
        try {
            ga.load("local function inner() local s=0 while true do s=s+1 end end\ninner()", "abort").call();
        } catch (Globals.InstructionAbort e) {
            if (!e.trace.isEmpty()) f0 = e.trace.get(0);
            if (e.trace.size() > 1) f1 = e.trace.get(1);
        }
        check("abort inner frame", f0.startsWith("abort:1"), true);
        check("abort outer frame", f1.startsWith("abort:2"), true);

        // P4: cancel suspended coroutine
        Globals gc = JsePlatform.standardGlobals();
        LuaValue body = gc.load("return function() coroutine.yield(7); return 1 end", "co").call();
        LuaThread co = new LuaThread(gc, body);
        co.resume(LuaValue.NONE);
        check("yield suspended", co.getStatus(), "suspended");
        co.cancel();
        long deadline = System.currentTimeMillis() + 1000;
        while (!"dead".equals(co.getStatus()) && System.currentTimeMillis() < deadline) Thread.sleep(5);
        check("cancel dead", co.getStatus(), "dead");
        check("dead resume false", co.resume(LuaValue.NONE).arg1().toboolean(), false);

        System.out.println("PASS " + passed + ", FAIL " + failed);
        if (failed > 0) System.exit(1);
    }
}
JAVA

javac -encoding UTF-8 -cp "$CLASSES" -d "$T/out" "$T/src/ForkTest.java"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) SEP=';' ;;
  *) SEP=':' ;;
esac
java -Dfile.encoding=UTF-8 -cp "$T/out$SEP$CLASSES" ForkTest
