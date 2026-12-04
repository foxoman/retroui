#!/bin/sh
# The Vulkan shaders (tools/vulkan/*.comp) compiled into SPIR-V and written into
# src/retroui/vulkanspv.nim: the kit builds with no shader compiler. Needs glslangValidator
# (apt install glslang-tools). Run it after changing a shader; tests/test_vulkan checks that the
# words match the sources.
set -e
here=$(cd "$(dirname "$0")" && pwd)
out="$here/../../src/retroui/vulkanspv.nim"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{
  echo "## (made by tools/vulkan/build_spv.sh from tools/vulkan/*.comp: not to be edited)"
  echo
  for f in "$here"/*.comp; do
    name=$(basename "$f" .comp)
    glslangValidator -V --quiet -o "$tmp/$name.spv" "$f" > /dev/null
    sum=$(sha256sum "$f" | cut -c1-64)
    echo "const ${name}Source* = \"$sum\""
    echo "  ## (the sha-256 of tools/vulkan/$name.comp)"
    echo "const ${name}Spv* = ["
    od -An -v -tx4 -w16 "$tmp/$name.spv" | sed 's/^ *//; s/ *$//; s/ \+/ /g' | \
      awk '{ line = "  "; for (i = 1; i <= NF; i++) line = line "0x" $i "'"'"'u32," (i < NF ? " " : ""); print line }'
    echo "]"
    echo
  done
} > "$out"
echo "wrote $out"
