# SPDX-License-Identifier: GPL-3.0-or-later
# TRX64 Ultimate on the PYNQ-Z2. DDR and MIO belong to the PS.
set_property -dict {PACKAGE_PIN H16 IOSTANDARD LVCMOS33} [get_ports clk125]
create_clock -name clk125 -period 8.000 [get_ports clk125]

# HDMI OUT (J11): TMDS pairs straight to the PL
set_property PACKAGE_PIN L16 [get_ports hdmi_clk_p]
set_property PACKAGE_PIN L17 [get_ports hdmi_clk_n]
set_property PACKAGE_PIN K17 [get_ports {hdmi_d_p[0]}]
set_property PACKAGE_PIN K18 [get_ports {hdmi_d_n[0]}]
set_property PACKAGE_PIN K19 [get_ports {hdmi_d_p[1]}]
set_property PACKAGE_PIN J19 [get_ports {hdmi_d_n[1]}]
set_property PACKAGE_PIN J18 [get_ports {hdmi_d_p[2]}]
set_property PACKAGE_PIN H18 [get_ports {hdmi_d_n[2]}]
set_property IOSTANDARD TMDS_33 [get_ports {hdmi_clk_p hdmi_clk_n hdmi_d_p[*] hdmi_d_n[*]}]
set_property -dict {PACKAGE_PIN R19 IOSTANDARD LVCMOS33} [get_ports hdmi_hpd]

set_property -dict {PACKAGE_PIN R14 IOSTANDARD LVCMOS33} [get_ports {led[0]}]
set_property -dict {PACKAGE_PIN P14 IOSTANDARD LVCMOS33} [get_ports {led[1]}]
set_property -dict {PACKAGE_PIN N16 IOSTANDARD LVCMOS33} [get_ports {led[2]}]
set_property -dict {PACKAGE_PIN M14 IOSTANDARD LVCMOS33} [get_ports {led[3]}]
set_property -dict {PACKAGE_PIN D19 IOSTANDARD LVCMOS33} [get_ports {btn[0]}]
set_property -dict {PACKAGE_PIN D20 IOSTANDARD LVCMOS33} [get_ports {btn[1]}]
set_property -dict {PACKAGE_PIN L20 IOSTANDARD LVCMOS33} [get_ports {btn[2]}]
set_property -dict {PACKAGE_PIN L19 IOSTANDARD LVCMOS33} [get_ports {btn[3]}]

# the application's console UART on PMODA: pin 1 (JA1_P) out, pin 2 (JA1_N) in
set_property -dict {PACKAGE_PIN Y18 IOSTANDARD LVCMOS33} [get_ports uart_txd]
set_property -dict {PACKAGE_PIN Y19 IOSTANDARD LVCMOS33 PULLUP true} [get_ports uart_rxd]

# the ESP32 WiFi module's UART on PMODB (3.3 V), pull-ups as on the C64 Ultimate:
# pin 1 (JB1_P) WIFI_TXD out, pin 2 (JB1_N) WIFI_RXD in, pin 3 (JB2_P) WIFI_RTS out, pin 4 (JB2_N) WIFI_CTS in
set_property -dict {PACKAGE_PIN W14 IOSTANDARD LVCMOS33} [get_ports WIFI_TXD]
set_property -dict {PACKAGE_PIN Y14 IOSTANDARD LVCMOS33 PULLUP true} [get_ports WIFI_RXD]
set_property -dict {PACKAGE_PIN T11 IOSTANDARD LVCMOS33} [get_ports WIFI_RTS]
set_property -dict {PACKAGE_PIN T10 IOSTANDARD LVCMOS33 PULLUP true} [get_ports WIFI_CTS]

set_false_path -to [get_ports {led[*] uart_txd WIFI_TXD WIFI_RTS}]
set_false_path -from [get_ports {uart_rxd hdmi_hpd btn[*] WIFI_RXD WIFI_CTS}]

set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
set_property BITSTREAM.CONFIG.USR_ACCESS TIMESTAMP [current_design]

# Clock domains as in c64_basic's pins.xdc: 50 MHz, the C64's clocks, the
# synthesizer reference, the audio clock, the RISC-V's 100 MHz and the HDMI
# clock are crossed only through synchronizers, toggles and dual-clock memories.
set_clock_groups -asynchronous \
  -group [get_clocks -of_objects [get_pins mmcm_main/CLKOUT1]] \
  -group [get_clocks -of_objects [get_pins {mmcm_sys/CLKOUT0 mmcm_sys/CLKOUT1}]] \
  -group [get_clocks -of_objects [get_pins mmcm_ref/CLKOUT0]] \
  -group [get_clocks -of_objects [get_pins mmcm_main/CLKOUT0]] \
  -group [get_clocks -of_objects [get_pins mmcm_main/CLKOUT2]] \
  -group [get_clocks -of_objects [get_pins mmcm_pix/CLKOUT0]]
# The C64's clocks pass through three MMCMs' worth of jitter budget in c64_basic too
set sysclk [get_clocks -of_objects [get_pins mmcm_sys/CLKOUT0]]
set sid2xclk [get_clocks -of_objects [get_pins mmcm_sys/CLKOUT1]]
set_clock_uncertainty -setup 1.2 -from $sysclk -to $sysclk
set_clock_uncertainty -setup 0.6 -from $sid2xclk -to $sid2xclk
set_clock_uncertainty -setup 0.6 -from $sysclk -to $sid2xclk
set_clock_uncertainty -setup 0.6 -from $sid2xclk -to $sysclk
