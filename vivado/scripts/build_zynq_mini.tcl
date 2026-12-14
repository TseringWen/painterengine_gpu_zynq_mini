# ============================================================================
# PainterEngine fpga_gpu  ->  ZYNQ_MINI (REVB)  porting build script
# Vivado 2024.2  |  Part: xc7z010clg400-1
#
# Reconstructs the block design (PS7 16-bit DDR + UART1 MIO48/49 debug,
# AXI VDMA MM2S 800x480 RGB888 -> v_tc -> v_axi4s_vid_out -> DVI transmitter)
# then runs synthesis/implementation/bitstream and exports the .xsa for Vitis.
#
# Usage (from a Vivado TCL console):
#   source <this-file>
# ============================================================================

# ---- resolve paths relative to this script ----
set script_dir [file dirname [file normalize [info script]]]
set vivado_dir [file dirname $script_dir]
set src_dir    $vivado_dir
set proj_dir   [file join $vivado_dir prj]
set proj_name  painterengine_gpu_zynq_mini

puts "============================================================="
puts "== PainterEngine GPU -> ZYNQ_MINI build"
puts "== script_dir : $script_dir"
puts "== proj_dir   : $proj_dir"
puts "============================================================="

# ---- create project ----
# NOTE: ZYNQ_MINI REVB uses Zynq-7010 in the 400-ball CLG400 package
#       (schematic part "xc7z010-clg400").  NOT clg484.
if {[llength [get_projects -quiet]] > 0} { close_project -quiet }
create_project -force $proj_name $proj_dir -part xc7z010clg400-1
set_property target_language Verilog [current_project]
set_property board_part {} [current_project]

# ---- IP repository (custom DVI transmitter) ----
set_property ip_repo_paths [list [file join $src_dir gpu_ip DVI_Transmitter]] [current_project]
update_ip_catalog

# ---- add GPU RTL sources ----
add_files -norecurse [glob -nocomplain [file join $src_dir gpu_ip *.v]]
update_compile_order -fileset sources_1

# ============================================================================
# Block design
# ============================================================================
create_bd_design "design_1"

# ---------------------------------------------------------------- PS7 ----
set ps7 [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 processing_system7_0]
set_property -dict [list \
  CONFIG.PCW_EN_CLK0_PORT {1} \
  CONFIG.PCW_EN_RST0_PORT {1} \
  CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {50} \
  CONFIG.PCW_USE_M_AXI_GP0 {1} \
  CONFIG.PCW_USE_S_AXI_HP0 {1} \
  CONFIG.PCW_USE_S_AXI_HP1 {1} \
  CONFIG.PCW_EN_UART1 {1} \
  CONFIG.PCW_UART1_PERIPHERAL_ENABLE {1} \
  CONFIG.PCW_UART1_UART1_IO {MIO 48 49} \
  CONFIG.PCW_UART1_BAUD_RATE {115200} \
  CONFIG.PCW_UART1_GRP_FULL_ENABLE {0} \
  CONFIG.PCW_UIPARAM_DDR_ENABLE {1} \
  CONFIG.PCW_UIPARAM_DDR_MEMORY_TYPE {DDR 3} \
  CONFIG.PCW_UIPARAM_DDR_PARTNO {MT41K256M16 RE-125} \
  CONFIG.PCW_UIPARAM_DDR_BUS_WIDTH {16 Bit} \
  CONFIG.PCW_UIPARAM_DDR_DRAM_WIDTH {16 Bits} \
  CONFIG.PCW_UIPARAM_DDR_DEVICE_CAPACITY {4096 MBits} \
  CONFIG.PCW_UIPARAM_DDR_SPEED_BIN {DDR3_1066F} \
  CONFIG.PCW_UIPARAM_DDR_FREQ_MHZ {533.333333} \
  CONFIG.PCW_UIPARAM_DDR_CL {7} \
  CONFIG.PCW_UIPARAM_DDR_CWL {6} \
  CONFIG.PCW_UIPARAM_DDR_T_RCD {7} \
  CONFIG.PCW_UIPARAM_DDR_T_RP {7} \
  CONFIG.PCW_UIPARAM_DDR_T_RAS_MIN {35.0} \
  CONFIG.PCW_UIPARAM_DDR_T_RC {48.75} \
  CONFIG.PCW_UIPARAM_DDR_T_FAW {40.0} \
  CONFIG.PCW_UIPARAM_DDR_ROW_ADDR_COUNT {15} \
  CONFIG.PCW_UIPARAM_DDR_COL_ADDR_COUNT {10} \
  CONFIG.PCW_UIPARAM_DDR_BANK_ADDR_COUNT {3} \
  CONFIG.PCW_UIPARAM_DDR_BL {8} \
  CONFIG.PCW_UIPARAM_DDR_AL {0} \
  CONFIG.PCW_UIPARAM_DDR_ECC {Disabled} \
  CONFIG.PCW_UIPARAM_DDR_HIGH_TEMP {Normal (0-85)} \
  CONFIG.PCW_UIPARAM_DDR_USE_INTERNAL_VREF {0} \
  CONFIG.PCW_UIPARAM_DDR_TRAIN_DATA_EYE {1} \
  CONFIG.PCW_UIPARAM_DDR_TRAIN_READ_GATE {1} \
  CONFIG.PCW_UIPARAM_DDR_TRAIN_WRITE_LEVEL {1} \
] $ps7

# make DDR / FIXED_IO external
create_bd_intf_port -mode Master -vlnv xilinx.com:interface:ddrx_rtl:1.0 DDR
connect_bd_intf_net [get_bd_intf_pins $ps7/DDR] [get_bd_intf_ports DDR]
create_bd_intf_port -mode Master -vlnv xilinx.com:display_processing_system7:fixedio_rtl:1.0 FIXED_IO
connect_bd_intf_net [get_bd_intf_pins $ps7/FIXED_IO] [get_bd_intf_ports FIXED_IO]

# ---------------------------------------------------------- clk_wiz ----
set clk [create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 clk_wiz_0]
set_property -dict [list \
  CONFIG.PRIMITIVE {MMCM} \
  CONFIG.PRIM_IN_FREQ {50.000} \
  CONFIG.USE_LOCKED {true} \
  CONFIG.USE_RESET {false} \
  CONFIG.CLKOUT1_USED {true} \
  CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {33.33333} \
  CONFIG.CLKOUT2_USED {true} \
  CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {100.000} \
  CONFIG.CLKOUT3_USED {true} \
  CONFIG.CLKOUT3_REQUESTED_OUT_FREQ {166.66667} \
] $clk

# ------------------------------------------------------------ v_tc ----
set vtc [create_bd_cell -type ip -vlnv xilinx.com:ip:v_tc:6.2 v_tc_0]
set_property -dict [list \
  CONFIG.HAS_AXI4_LITE {false} \
  CONFIG.VIDEO_MODE {Custom} \
  CONFIG.enable_detection {false} \
  CONFIG.enable_generation {true} \
  CONFIG.GEN_HACTIVE_SIZE {800} \
  CONFIG.GEN_VACTIVE_SIZE {480} \
  CONFIG.GEN_HFRAME_SIZE {1056} \
  CONFIG.GEN_F0_VFRAME_SIZE {505} \
  CONFIG.GEN_HSYNC_START {840} \
  CONFIG.GEN_HSYNC_END {968} \
  CONFIG.GEN_F0_VSYNC_VSTART {481} \
  CONFIG.GEN_F0_VSYNC_VEND {484} \
  CONFIG.GEN_HSYNC_POLARITY {High} \
  CONFIG.GEN_VSYNC_POLARITY {High} \
  CONFIG.GEN_HBLANK_POLARITY {High} \
  CONFIG.GEN_VBLANK_POLARITY {High} \
  CONFIG.GEN_INTERLACED {false} \
] $vtc

# ---------------------------------------------------------- axi_vdma ----
set vdma [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_vdma:6.3 axi_vdma_0]
set_property -dict [list \
  CONFIG.c_include_s2mm {0} \
  CONFIG.c_include_sg {0} \
  CONFIG.c_include_mm2s_dre {0} \
  CONFIG.c_m_axis_mm2s_tdata_width {24} \
  CONFIG.c_mm2s_linebuffer_depth {512} \
  CONFIG.c_num_fstores {2} \
  CONFIG.c_mm2s_genlock_mode {3} \
  CONFIG.c_include_internal_genlock {1} \
] $vdma

# --------------------------------------------------- v_axi4s_vid_out ----
set vidout [create_bd_cell -type ip -vlnv xilinx.com:ip:v_axi4s_vid_out:4.0 v_axi4s_vid_out_0]
set_property -dict [list \
  CONFIG.C_HAS_ASYNC_CLK {1} \
] $vidout

# --------------------------------------------------- DVI transmitter ----
set dvi [create_bd_cell -type ip -vlnv openedv.com:user:DVI_Transmitter:1.0 DVI_Transmitter_0]

# --------------------------------------------------- GPU (module ref) ----
set gpu [create_bd_cell -type module -reference painterengine_gpu painterengine_gpu_0]
set_property CONFIG.ASSOCIATED_BUSIF {m00_axi} [get_bd_pins $gpu/i_wire_clock]

# --------------------------------------------------- utility cells ----
set uvl [create_bd_cell -type ip -vlnv xilinx.com:ip:util_vector_logic:2.0 util_vector_logic_0]
set_property -dict [list CONFIG.C_OPERATION {not} CONFIG.C_SIZE {1}] $uvl

set rst [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_clk_wiz_0_100M]

set periph [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 ps7_0_axi_periph]
set_property -dict [list CONFIG.NUM_MI {2}] $periph

set mem [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 axi_mem_intercon]
set_property -dict [list CONFIG.NUM_MI {1}] $mem

set mem1 [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 axi_mem_intercon_1]
set_property -dict [list CONFIG.NUM_MI {1}] $mem1

# ============================================================================
# Clock connections
# ============================================================================
# FCLK_CLK0 -> clk_wiz input
connect_bd_net [get_bd_pins $ps7/FCLK_CLK0] [get_bd_pins $clk/clk_in1]
# FCLK_RESET0_N -> proc_sys_reset ext_reset_in
connect_bd_net [get_bd_pins $ps7/FCLK_RESET0_N] [get_bd_pins $rst/ext_reset_in]
# proc_sys_reset slowest_sync_clk = 100 MHz
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $rst/slowest_sync_clk]
connect_bd_net [get_bd_pins $clk/locked]   [get_bd_pins $rst/dcm_locked]

# 33.333 MHz (clk_out1) -> DVI pclk / vid_out vid_io_out_clk / v_tc clk
connect_bd_net [get_bd_pins $clk/clk_out1] [get_bd_pins $dvi/pclk]
connect_bd_net [get_bd_pins $clk/clk_out1] [get_bd_pins $vidout/vid_io_out_clk]
connect_bd_net [get_bd_pins $clk/clk_out1] [get_bd_pins $vtc/clk]

# 166.667 MHz (clk_out3) -> DVI pclk_x5
connect_bd_net [get_bd_pins $clk/clk_out3] [get_bd_pins $dvi/pclk_x5]

# 100 MHz (clk_out2) -> GPU / AXI / VDMA / vid_out aclk
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $gpu/i_wire_clock]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $gpu/S_AXI_ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $vidout/aclk]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $vdma/s_axi_lite_aclk]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $vdma/m_axi_mm2s_aclk]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $vdma/m_axis_mm2s_aclk]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $ps7/M_AXI_GP0_ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $ps7/S_AXI_HP0_ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $ps7/S_AXI_HP1_ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $periph/ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $periph/S00_ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $periph/M00_ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $periph/M01_ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $mem/ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $mem/S00_ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $mem/M00_ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $mem1/ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $mem1/S00_ACLK]
connect_bd_net [get_bd_pins $clk/clk_out2] [get_bd_pins $mem1/M00_ACLK]

# ============================================================================
# Reset connections
# ============================================================================
connect_bd_net [get_bd_pins $clk/locked] [get_bd_pins $dvi/reset_n]
connect_bd_net [get_bd_pins $clk/locked] [get_bd_pins $gpu/i_wire_resetn]
connect_bd_net [get_bd_pins $clk/locked] [get_bd_pins $vdma/axi_resetn]
connect_bd_net [get_bd_pins $clk/locked] [get_bd_pins $uvl/Op1]
connect_bd_net [get_bd_pins $clk/locked] [get_bd_pins $vidout/aclken]
connect_bd_net [get_bd_pins $clk/locked] [get_bd_pins $vidout/aresetn]
connect_bd_net [get_bd_pins $clk/locked] [get_bd_pins $vidout/vid_io_out_ce]
connect_bd_net [get_bd_pins $clk/locked] [get_bd_pins $vtc/clken]
connect_bd_net [get_bd_pins $clk/locked] [get_bd_pins $vtc/resetn]

# util_vector_logic (NOT locked) -> vid_out vid_io_out_reset
connect_bd_net [get_bd_pins $uvl/Res] [get_bd_pins $vidout/vid_io_out_reset]

# proc_sys_reset peripheral_aresetn -> all interconnects
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $periph/ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $periph/S00_ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $periph/M00_ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $periph/M01_ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $mem/ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $mem/S00_ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $mem/M00_ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $mem1/ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $mem1/S00_ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $mem1/M00_ARESETN]

# ============================================================================
# AXI connections
# ============================================================================
connect_bd_intf_net [get_bd_intf_pins $ps7/M_AXI_GP0] [get_bd_intf_pins $periph/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $periph/M00_AXI] [get_bd_intf_pins $vdma/S_AXI_LITE]
connect_bd_intf_net [get_bd_intf_pins $periph/M01_AXI] [get_bd_intf_pins $gpu/S_AXI]
connect_bd_intf_net [get_bd_intf_pins $gpu/m00_axi] [get_bd_intf_pins $mem/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $mem/M00_AXI] [get_bd_intf_pins $ps7/S_AXI_HP0]
connect_bd_intf_net [get_bd_intf_pins $vdma/M_AXI_MM2S] [get_bd_intf_pins $mem1/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $mem1/M00_AXI] [get_bd_intf_pins $ps7/S_AXI_HP1]

# ============================================================================
# Video stream connections
# ============================================================================
connect_bd_intf_net [get_bd_intf_pins $vdma/M_AXIS_MM2S] [get_bd_intf_pins $vidout/video_in]
connect_bd_intf_net [get_bd_intf_pins $vidout/vid_io_out] [get_bd_intf_pins $dvi/Video_In]
connect_bd_intf_net [get_bd_intf_pins $vtc/vtiming_out] [get_bd_intf_pins $vidout/vtiming_in]
connect_bd_net [get_bd_pins $vidout/vtg_ce] [get_bd_pins $vtc/gen_clken]

# ============================================================================
# External HDMI / TMDS ports
# ============================================================================
# TMDS differential pins -> external scalar ports
create_bd_port -dir O tmds_clk_p_0
create_bd_port -dir O tmds_clk_n_0
create_bd_port -dir O -from 2 -to 0 tmds_data_p_0
create_bd_port -dir O -from 2 -to 0 tmds_data_n_0
connect_bd_net [get_bd_pins $dvi/tmds_clk_p]  [get_bd_ports tmds_clk_p_0]
connect_bd_net [get_bd_pins $dvi/tmds_clk_n]  [get_bd_ports tmds_clk_n_0]
connect_bd_net [get_bd_pins $dvi/tmds_data_p] [get_bd_ports tmds_data_p_0]
connect_bd_net [get_bd_pins $dvi/tmds_data_n] [get_bd_ports tmds_data_n_0]

# tmds_oen (always 1) -> HDMI +5V output enable
create_bd_port -dir O hdmi_out_en_0
connect_bd_net [get_bd_pins $dvi/tmds_oen] [get_bd_ports hdmi_out_en_0]

# ============================================================================
# Address assignment (match source: VDMA 0x43000000, GPU 0x60000000)
# ============================================================================
assign_bd_address
set_property offset 0x43000000 [get_bd_addr_segs {processing_system7_0/Data/SEG_axi_vdma_0_Reg}]
set_property range  64K       [get_bd_addr_segs {processing_system7_0/Data/SEG_axi_vdma_0_Reg}]
set_property offset 0x60000000 [get_bd_addr_segs {processing_system7_0/Data/SEG_painterengine_gpu_0_reg0}]
set_property range  512M       [get_bd_addr_segs {processing_system7_0/Data/SEG_painterengine_gpu_0_reg0}]

# ============================================================================
# Validate / save / generate
# ============================================================================
set_property -dict [list CONFIG.PCW_UART1_PERIPHERAL_ENABLE {1}] $ps7
validate_bd_design
save_bd_design
generate_target all [get_files design_1.bd]

# ============================================================================
# Top wrapper + constraints
# ============================================================================
make_wrapper -files [get_files design_1.bd] -top
add_files -norecurse [glob -nocomplain [file join $proj_dir *.gen sources_1 bd design_1 hdl design_1_wrapper.v]]
update_compile_order -fileset sources_1
set_property top design_1_wrapper [current_fileset]

add_files -fileset constrs_1 -norecurse [glob -nocomplain [file join $src_dir constraints *.xdc]]

puts "============================================================="
puts "== Block design built and validated.  Starting implementation."
puts "============================================================="

# ============================================================================
# Synthesis + implementation + bitstream
# ============================================================================
launch_runs synth_1 -jobs 8
wait_on_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1

# ============================================================================
# Export hardware platform (.xsa) for Vitis
# ============================================================================
write_hw_platform -fixed -include_bit -force -file [file join $proj_dir design_1_wrapper.xsa]

puts "============================================================="
puts "== DONE. Bitstream and .xsa generated under $proj_dir"
puts "============================================================="
