#!/bin/sh
# Rebuild the .qsb files after changing a shader (needs Qt's qsb, from the
# qt6-shadertools package).
cd "$(dirname "$0")" || exit 1
qsb=$(command -v qsb || echo /usr/lib/qt6/bin/qsb)
for f in *.vert *.frag; do
    "$qsb" --glsl "100 es,120,150" -o "$f.qsb" "$f" || exit 1
done
