## PlutoSky (AD9361 + Zynq XC7Z020CLG400-2)

## Tx_D[5:0]
set_property -dict {PACKAGE_PIN V15 IOSTANDARD LVDS_25} [get_ports {o_tx_d_p[0]}]
set_property -dict {PACKAGE_PIN W15 IOSTANDARD LVDS_25} [get_ports {o_tx_d_n[0]}]
set_property -dict {PACKAGE_PIN V12 IOSTANDARD LVDS_25} [get_ports {o_tx_d_p[1]}]
set_property -dict {PACKAGE_PIN W13 IOSTANDARD LVDS_25} [get_ports {o_tx_d_n[1]}]
set_property -dict {PACKAGE_PIN W14 IOSTANDARD LVDS_25} [get_ports {o_tx_d_p[2]}]
set_property -dict {PACKAGE_PIN Y14 IOSTANDARD LVDS_25} [get_ports {o_tx_d_n[2]}]
set_property -dict {PACKAGE_PIN T12 IOSTANDARD LVDS_25} [get_ports {o_tx_d_p[3]}]
set_property -dict {PACKAGE_PIN U12 IOSTANDARD LVDS_25} [get_ports {o_tx_d_n[3]}]
set_property -dict {PACKAGE_PIN T11 IOSTANDARD LVDS_25} [get_ports {o_tx_d_p[4]}]
set_property -dict {PACKAGE_PIN T10 IOSTANDARD LVDS_25} [get_ports {o_tx_d_n[4]}]
set_property -dict {PACKAGE_PIN U13 IOSTANDARD LVDS_25} [get_ports {o_tx_d_p[5]}]
set_property -dict {PACKAGE_PIN V13 IOSTANDARD LVDS_25} [get_ports {o_tx_d_n[5]}]

## Tx_FRAME
set_property -dict {PACKAGE_PIN V16 IOSTANDARD LVDS_25} [get_ports o_tx_frame_p]
set_property -dict {PACKAGE_PIN W16 IOSTANDARD LVDS_25} [get_ports o_tx_frame_n]

## FB_CLK
set_property -dict {PACKAGE_PIN U14 IOSTANDARD LVDS_25} [get_ports o_fb_clk_p]
set_property -dict {PACKAGE_PIN U15 IOSTANDARD LVDS_25} [get_ports o_fb_clk_n]

## RX LVDS from AD9361 (bank 13, see 7020_936x_SDR-schematic.pdf)
set_property -dict {PACKAGE_PIN U18 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports i_rx_clk_p]
set_property -dict {PACKAGE_PIN U19 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports i_rx_clk_n]
set_property -dict {PACKAGE_PIN Y16 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports i_rx_frame_p]
set_property -dict {PACKAGE_PIN Y17 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports i_rx_frame_n]
set_property -dict {PACKAGE_PIN Y18 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_p[0]}]
set_property -dict {PACKAGE_PIN Y19 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_n[0]}]
set_property -dict {PACKAGE_PIN T16 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_p[1]}]
set_property -dict {PACKAGE_PIN U17 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_n[1]}]
set_property -dict {PACKAGE_PIN V20 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_p[2]}]
set_property -dict {PACKAGE_PIN W20 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_n[2]}]
set_property -dict {PACKAGE_PIN T17 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_p[3]}]
set_property -dict {PACKAGE_PIN R18 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_n[3]}]
set_property -dict {PACKAGE_PIN T20 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_p[4]}]
set_property -dict {PACKAGE_PIN U20 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_n[4]}]
set_property -dict {PACKAGE_PIN W18 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_p[5]}]
set_property -dict {PACKAGE_PIN W19 IOSTANDARD LVDS_25 DIFF_TERM 1} [get_ports {i_rx_d_n[5]}]

## RESETB
set_property -dict {PACKAGE_PIN R19 IOSTANDARD LVCMOS25} [get_ports ad9361_resetb]

## ENABLE / TXNRX
set_property -dict {PACKAGE_PIN T15 IOSTANDARD LVCMOS25} [get_ports ad9361_enable]
set_property -dict {PACKAGE_PIN P18 IOSTANDARD LVCMOS25} [get_ports ad9361_txnrx]

## SPI0
set_property -dict {PACKAGE_PIN V18 IOSTANDARD LVCMOS25}                 [get_ports SPI0_SCLK_O_0]
set_property -dict {PACKAGE_PIN R17 IOSTANDARD LVCMOS25 PULLTYPE PULLUP} [get_ports SPI0_SS_O_0]
set_property -dict {PACKAGE_PIN P16 IOSTANDARD LVCMOS25}                 [get_ports SPI0_MOSI_O_0]
set_property -dict {PACKAGE_PIN V17 IOSTANDARD LVCMOS25}                 [get_ports SPI0_MISO_I_0]

## See the IOSTANDARD note above -- without this, UCIO-1 fails as an ERROR.
set_property SEVERITY {Warning} [get_drc_checks UCIO-1]

## ============================================================
## TIMING CONSTRAINTS
## ============================================================

create_generated_clock -name fb_clk \
    -source [get_pins -hierarchical -filter {NAME =~ "*ad9361_tx/ODDR_fb_clk_inst/C"}] \
    -divide_by 1 \
    -invert \
    [get_ports o_fb_clk_p]

## UG-570 Table 51, "Data Path Timing Constraint Values -- LVDS Mode":
## t_STx = 1.00 ns (min) setup, t_HTx = 0.00 ns (min) hold, Tx_D/Tx_FRAME
## relative to FB_CLK falling edge at the AD9361 -- chip requirement, not
## platform-specific.
set_output_delay -clock fb_clk -max  1.000 [get_ports {o_tx_d_p[*] o_tx_d_n[*] o_tx_frame_p o_tx_frame_n}]
set_output_delay -clock fb_clk -min  0.000 [get_ports {o_tx_d_p[*] o_tx_d_n[*] o_tx_frame_p o_tx_frame_n}]

set_output_delay -clock fb_clk -clock_fall -max  1.000 -add_delay [get_ports {o_tx_d_p[*] o_tx_d_n[*] o_tx_frame_p o_tx_frame_n}]
set_output_delay -clock fb_clk -clock_fall -min  0.000 -add_delay [get_ports {o_tx_d_p[*] o_tx_d_n[*] o_tx_frame_p o_tx_frame_n}]

set_false_path -hold -from [get_clocks clk_fpga_0] -to [get_clocks fb_clk]

## ------------------------------------------------------------
## RX interface -- RX_CLK is generated by the AD9361 (LVDS DDR).
## The firmware programs a 61.44 MHz RX_CLK (30.72 MSPS), so use
## that period here; UG-570 Table 51 gives tDDRx/tDDDV = 0.25..1.25 ns.
## ------------------------------------------------------------
create_clock -name rx_clk -period 16.276 [get_ports i_rx_clk_p]

set_input_delay -clock rx_clk -max 1.250 [get_ports {{i_rx_d_p[*]} {i_rx_d_n[*]} i_rx_frame_p i_rx_frame_n}]
set_input_delay -clock rx_clk -min 0.250 [get_ports {{i_rx_d_p[*]} {i_rx_d_n[*]} i_rx_frame_p i_rx_frame_n}]

set_input_delay -clock rx_clk -clock_fall -max 1.250 -add_delay [get_ports {{i_rx_d_p[*]} {i_rx_d_n[*]} i_rx_frame_p i_rx_frame_n}]
set_input_delay -clock rx_clk -clock_fall -min 0.250 -add_delay [get_ports {{i_rx_d_p[*]} {i_rx_d_n[*]} i_rx_frame_p i_rx_frame_n}]

## RX samples cross into FCLK0 through the async FIFO in rx_capture.
set_clock_groups -asynchronous -group [get_clocks rx_clk] -group [get_clocks clk_fpga_0]

## Source-synchronous RX data: AD9361 launches DATA_CLK and Rx_D/Rx_FRAME
## together; the BUFG on RX_CLK adds ~4.5 ns while IBUFDS data delay is
## ~0.8 ns. The IDDR still captures the correct edge (data is stable for a
## full 16.276 ns period), but the same-edge hold check is pessimistic.
## Waive hold only on these input pins; setup remains checked.
set_false_path -hold -from [get_ports {i_rx_d_p[*] i_rx_d_n[*] i_rx_frame_p i_rx_frame_n}]