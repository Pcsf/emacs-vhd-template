#!/bin/sh
# Every fault in test/cdc_mutants.txt, planted in the rendered fifo_async or
# bus_sync_handshake, must make test/tb_cdc_stress.vhd fail with the text the
# list names.  Needs `make render' first.
# Usage: test/run-cdc-mutants.sh   (from the repository root)
set -eu
ghdl=${GHDL:-ghdl}
rendered=build/rendered
out=build/cdc_mutants
units="fifo_async bus_sync_handshake"
rm -rf "$out"

grep -v '^#' test/cdc_mutants.txt | while IFS='|' read -r name unit expr expect; do
  [ -n "$name" ] || continue
  m=$out/$name
  mkdir -p "$m/work"
  sed "$expr" "$rendered/$unit.vhd" > "$m/$unit.vhd"
  if cmp -s "$rendered/$unit.vhd" "$m/$unit.vhd"; then
    echo "mutant $name: the sed expression changes nothing"
    exit 1
  fi
  for u in $units; do
    f=$rendered/$u.vhd
    [ "$u" = "$unit" ] && f=$m/$unit.vhd
    "$ghdl" -a --std=08 --workdir="$m/work" "$f"
  done
  "$ghdl" -a --std=08 --workdir="$m/work" test/tb_cdc_stress.vhd
  "$ghdl" -e --std=08 --workdir="$m/work" tb_cdc_stress
  if "$ghdl" -r --std=08 --workdir="$m/work" tb_cdc_stress --stop-time=1sec > "$m/run.log" 2>&1 \
     && grep -q "TEST PASSED" "$m/run.log"; then
    echo "mutant $name: survived, the testbench still passes"
    exit 1
  fi
  if ! grep -qF -- "$expect" "$m/run.log"; then
    echo "mutant $name: failed, but without $expect in the log"
    exit 1
  fi
  echo "mutant $name: killed, $expect reported"
done
