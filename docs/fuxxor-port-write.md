# CPU writes to $0000/$0001 and the Emu-Fuxx0r

A 6510 write to `$00`/`$01` goes into its I/O port. The 6510 does not drive the data bus in that cycle, but it
puts the address out and pulls R/W low, so the RAM cell below is written with what the bus still holds from phi1:
the VIC-II's fetch. Emu-Fuxx0r v2 checks this (VICE testprogs `general/fuxxortest/ef2-inst4a.prg`): it times
the two writes onto the sprite pointer fetches from `$37FA` (`$A5`) and `$3BFF` (`$42`) and reads the cells back
through a sprite collision.

`cores/icepi/c64_bus_arbiter.v` handles such a cycle with `cpu_port_wr` (set in `c64_top.v` for a CPU write to
`$0000`/`$0001`, not for an app DMA write): the bus keeps its hold (`last_bus`) and the RAM gets that byte. The
turbo path (port B) writes the CPU's byte as before.

## Simulation

Bench: `designs/c64_basic/sim/lorenz` (Verilator, `c64_core`), with `VICE_BORDER=1` for the VICE verdict
(border 5 pass, 2 fail). ROMs from `ci/roms.py fetch`; the test programs from VICE's SVN
(`testprogs/general/fuxxortest`).

```sh
cd designs/c64_basic/sim/lorenz && sh build.sh && cd build/run
../tb_lorenz boot boot.state
VICE_BORDER=1 ../tb_lorenz run boot.state ef2-inst4a.prg 6000000
```

| Program | without `cpu_port_wr` (20e62b3) | with it |
|---|---|---|
| `ef2-inst4a.prg` | FAIL | ok |
| `ef1-nmi`, `ef2-inst2`, `ef2-inst3`, `ef2-inst4b`, `ef2-inst4c` | not run | ok |
| `ef2-inst1.prg` (drive 8) | not run | timeout: the bench has no 1541 |
| `test-fuxxored.prg` (the whole Emu-Fuxx0r v2) | FAIL after 740k cycles | FAIL after 940k cycles |

The RAM write of the two timed cycles (`TRACE_CYCLES`, build with `--trace`):

| C64 cycle | address | CPU byte | `ram_din` without | `ram_din` with |
|---|---|---|---|---|
| 2181817 | `$0000` | `$2F` | `$2F` | `$A5` |
| 2181827 | `$0001` | `$35` | `$35` | `$42` |

`test-fuxxored.prg` still fails in the bench; its remaining check is most likely the drive test (`ef2-inst1`),
which needs the 1541 that the bench does not have.

## Open

- Board: the bitstream (`TRX_SID=redip2 TRX_FEATURES=jtag` for a JTAG load) on a C64 Ultimate, `ef2-inst4a.prg`
  and `test-fuxxored.prg` with the internal 1541.

## Build

`TRX_SID=redip2 TRX_FEATURES=jtag`, Vivado 2024.1, XC7A50T: timing met (WNS 0.148 ns, WHS 0.052 ns), 84 % of
the LUTs, every slice used. With `redip8` and `jtag` the design does not fit (6337 slices needed, 5906 free).
