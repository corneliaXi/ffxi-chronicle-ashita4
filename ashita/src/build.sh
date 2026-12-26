#!/bin/sh
# Builds libs/LuaCore.dll (32-bit). Any MinGW-w64 gcc whose -m32 compiles will do, also a 64-bit one without
# 32-bit libraries: nothing but kernel32 is linked, through an import library made here.
#   CC=i686-w64-mingw32-gcc OUT=elsewhere.dll sh ashita/src/build.sh
set -e
cd "$(dirname "$0")"
CC="${CC:-gcc}"; LD="${LD:-ld}"; DLLTOOL="${DLLTOOL:-dlltool}"; OUT="${OUT:-../../libs/LuaCore.dll}"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
cat > "$T/k.def" <<'K'
LIBRARY kernel32.dll
EXPORTS
GetProcessHeap@0
HeapAlloc@12
HeapFree@12
DisableThreadLibraryCalls@4
GetModuleHandleExA@12
K
(cd "$T" && "$DLLTOOL" -m i386 --as-flags=--32 -k -d k.def -l k.a)      # there: dlltool names its temp files after -l
"$CC" -m32 -march=i686 -mno-sse -O2 -Wall -Wextra -ffreestanding -fno-builtin -fno-stack-protector -fno-ident \
    -fno-asynchronous-unwind-tables -c luabridge.c -o "$T/b.o"
"$LD" -m i386pe -shared -s --no-insert-timestamp -e _DllMain@12 "$T/b.o" "$T/k.a" -o "$OUT"
echo "built $OUT"
