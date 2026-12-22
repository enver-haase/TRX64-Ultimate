#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""ultimate_sys.vhd for the PYNQ-Z2, made from c64_basic's: the same file with
two changes:

  * the WiFi UART's module control (uart_dma's boot and enable, which c64_basic
    leaves open) as two more ports, so the application can reset the ESP32
    module and put it into its download mode;
  * the application's flash window as ports (xflash_*) in place of the SPI
    block and its write gate: the board has no flash on the FPGA, the ARM side
    answers every access (pynq_mgmt.v, arm/flash.c).

    make_sys.py <c64_basic/ultimate_sys.vhd> <out/ultimate_sys.vhd>
"""
import sys

src, dst = sys.argv[1], sys.argv[2]
s = open(src, encoding="utf-8").read()


def sub(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old)
    s = s.replace(old, new)


def cut(first, last, new):
    """Replaces the text from first through last, both of which occur once."""
    global s
    assert s.count(first) == 1, (s.count(first), first)
    a = s.index(first)
    b = s.index(last, a)
    assert s.count(last, a) >= 1 and b - a < 2000, (first, last)
    s = s[:a] + new + s[b + len(last):]


sub("    wifi_cts        : in  std_logic;\n",
    "    wifi_cts        : in  std_logic;\n"
    "    wifi_boot       : out std_logic;            -- uart_dma flowctrl bit 4\n"
    "    wifi_enable     : out std_logic;            -- uart_dma flowctrl bit 5\n")
sub("    wifi_boot       : out std_logic;",
    "    xflash_read     : out std_logic;            -- one access of the flash window: strobe,\n"
    "    xflash_write    : out std_logic;\n"
    "    xflash_addr     : out std_logic_vector(3 downto 0);\n"
    "    xflash_wdata    : out std_logic_vector(7 downto 0);\n"
    "    xflash_rdata    : in  std_logic_vector(7 downto 0);\n"
    "    xflash_ack      : in  std_logic;            -- one clock, with xflash_rdata\n"
    "    wifi_boot       : out std_logic;")
cut("    i_flash: entity work.spi_peripheral_io\n", "        SPI_MISO    => flash_miso );\n",
    "    xflash_read  <= flash_req.read;\n"
    "    xflash_write <= flash_req.write;\n"
    "    xflash_addr  <= std_logic_vector(flash_req.address(3 downto 0));\n"
    "    xflash_wdata <= flash_req.data;\n"
    "    flash_resp   <= (data => xflash_rdata, ack => xflash_ack, nc => '0');\n"
    "    flash_csn    <= '1';\n"
    "    flash_sck    <= '0';\n"
    "    flash_mosi   <= '0';\n")
cut("    i_flash_gate: entity work.flash_gate\n", "        flash_csn   => flash_csn );\n", "")
sub("        boot        => open,\n", "        boot        => wifi_boot,\n")
sub("        enable      => open,\n", "        enable      => wifi_enable,\n")
open(dst, "w", encoding="utf-8").write(s)
print(f"{dst}: {s.count(chr(10))} lines")
