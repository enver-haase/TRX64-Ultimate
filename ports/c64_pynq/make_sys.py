#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""ultimate_sys.vhd for the PYNQ-Z2, made from c64_basic's: the same file with
the WiFi UART's module control (uart_dma's boot and enable, which c64_basic
leaves open) as two more ports, so the application can reset the ESP32 module
and put it into its download mode.

    make_sys.py <c64_basic/ultimate_sys.vhd> <out/ultimate_sys.vhd>
"""
import sys

src, dst = sys.argv[1], sys.argv[2]
s = open(src, encoding="utf-8").read()


def sub(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old)
    s = s.replace(old, new)


sub("    wifi_cts        : in  std_logic;\n",
    "    wifi_cts        : in  std_logic;\n"
    "    wifi_boot       : out std_logic;            -- uart_dma flowctrl bit 4\n"
    "    wifi_enable     : out std_logic;            -- uart_dma flowctrl bit 5\n")
sub("        boot        => open,\n", "        boot        => wifi_boot,\n")
sub("        enable      => open,\n", "        enable      => wifi_enable,\n")
open(dst, "w", encoding="utf-8").write(s)
print(f"{dst}: {s.count(chr(10))} lines")
