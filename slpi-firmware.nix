# Pass one privately obtained, complete nabu image, not a firmware tree.
{ runCommandLocal, image }:
runCommandLocal "xiaomi-nabu-slpi-firmware" { inherit image; } ''
  bash ${./modules/install-slpi.sh} "$image" "$out"
''
