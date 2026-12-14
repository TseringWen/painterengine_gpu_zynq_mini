# ============================================================================
# ZYNQ_MINI REVB  HDMI  pin constraints
# DVI transmitter (TMDS_33 differential) -> on-board HDMI connector
# Board pins (from 02ZYNQ_MINI 硬件规格说明书 / 原理图 第11部分):
#   HDMI_CLK_P  -> H16      HDMI_CLK_N  -> H17
#   HDMI_DATA0_P-> D19      HDMI_DATA0_N-> D20   (blue)
#   HDMI_DATA1_P-> C20      HDMI_DATA1_N-> B20   (green)
#   HDMI_DATA2_P-> B19      HDMI_DATA2_N-> A20   (red)
#   HDMI_OUT_EN -> H18      (HDMI +5V 输出使能, 高有效)
# ============================================================================

# TMDS clock
set_property PACKAGE_PIN H16 [get_ports tmds_clk_p_0]
set_property PACKAGE_PIN H17 [get_ports tmds_clk_n_0]

# TMDS data channel 2 (red)
set_property PACKAGE_PIN B19 [get_ports {tmds_data_p_0[2]}]
set_property PACKAGE_PIN A20 [get_ports {tmds_data_n_0[2]}]

# TMDS data channel 1 (green)
set_property PACKAGE_PIN C20 [get_ports {tmds_data_p_0[1]}]
set_property PACKAGE_PIN B20 [get_ports {tmds_data_n_0[1]}]

# TMDS data channel 0 (blue)
set_property PACKAGE_PIN D19 [get_ports {tmds_data_p_0[0]}]
set_property PACKAGE_PIN D20 [get_ports {tmds_data_n_0[0]}]

# HDMI +5V output enable (active high)
set_property PACKAGE_PIN H18 [get_ports hdmi_out_en_0]

# ---- IO standards ----
set_property IOSTANDARD TMDS_33   [get_ports tmds_clk_p_0]
set_property IOSTANDARD TMDS_33   [get_ports tmds_clk_n_0]
set_property IOSTANDARD TMDS_33   [get_ports {tmds_data_p_0[*]}]
set_property IOSTANDARD TMDS_33   [get_ports {tmds_data_n_0[*]}]
set_property IOSTANDARD LVCMOS33  [get_ports hdmi_out_en_0]
