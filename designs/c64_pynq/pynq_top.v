// SPDX-License-Identifier: GPL-3.0-or-later
// TRX64 Ultimate on the PYNQ-Z2 (XC7Z020), stage A: the application side.
//
// Gideon's RISC-V (rvlite) with the I/O the Ultimate application needs
// (designs/c64_basic/ultimate_sys.vhd, unchanged) runs in the PL at 100 MHz
// (FCLK0 of the PS). The memory the C64U has in its DDR2 is 128 MB of the PS
// DDR3, reached through S_AXI_HP0 (ui2axi.v behind c64_basic's mig_arb, so
// every client of the C64U design keeps its port). The ARM side starts it
// through pynq_mgmt.v (M_AXI_GP0): it puts the application into the memory,
// writes the boot ROM's magic and releases the RISC-V's reset; the
// application's console is a FIFO it reads.
//
// Not here yet: the C64 itself (stage B), so the C64 side of ultimate_sys is
// answered by stubs as docs/ultimate-app-hw-spec.md 6.1 describes them;
// no flash, SD card, Ethernet, USB, keyboard.
module pynq_top (
    inout  wire [14:0] DDR_addr,
    inout  wire [2:0]  DDR_ba,
    inout  wire        DDR_cas_n,
    inout  wire        DDR_ck_n,
    inout  wire        DDR_ck_p,
    inout  wire        DDR_cke,
    inout  wire        DDR_cs_n,
    inout  wire [3:0]  DDR_dm,
    inout  wire [31:0] DDR_dq,
    inout  wire [3:0]  DDR_dqs_n,
    inout  wire [3:0]  DDR_dqs_p,
    inout  wire        DDR_odt,
    inout  wire        DDR_ras_n,
    inout  wire        DDR_reset_n,
    inout  wire        DDR_we_n,
    inout  wire        FIXED_IO_ddr_vrn,
    inout  wire        FIXED_IO_ddr_vrp,
    inout  wire [53:0] FIXED_IO_mio,
    inout  wire        FIXED_IO_ps_clk,
    inout  wire        FIXED_IO_ps_porb,
    inout  wire        FIXED_IO_ps_srstb,

    output wire        uart_txd,            // the application's console, 115200 8N1 (PMODA pin 1)
    input  wire        uart_rxd,            // PMODA pin 2
    output wire [3:0]  led
);
    // capability word (itu.h): ULTIMATE64, FPGA type 2 (the flash layout of the
    // C64 Ultimate), EEPROM, SAMPLER, COMMAND_INTF, CARTRIDGE, DRIVE_1541_1.
    // c64_basic's word without ETH_RMII (bit 24) and USB_HOST2 (bit 23).
    localparam [31:0] CAPABILITIES = 32'h24640202;

    wire        clk, rst_n;                 // FCLK0 100 MHz, the PS's reset
    wire [31:0] axil_awaddr, axil_wdata, axil_araddr, axil_rdata;
    wire [2:0]  axil_awprot, axil_arprot;
    wire [3:0]  axil_wstrb;
    wire [1:0]  axil_bresp, axil_rresp;
    wire        axil_awvalid, axil_awready, axil_wvalid, axil_wready, axil_bvalid, axil_bready;
    wire        axil_arvalid, axil_arready, axil_rvalid, axil_rready;
    wire [5:0]  hp_awid, hp_wid, hp_bid, hp_arid, hp_rid;
    wire [31:0] hp_awaddr, hp_araddr;
    wire [3:0]  hp_awlen, hp_arlen, hp_awcache, hp_arcache, hp_awqos, hp_arqos;
    wire [2:0]  hp_awsize, hp_arsize, hp_awprot, hp_arprot;
    wire [1:0]  hp_awburst, hp_arburst, hp_awlock, hp_arlock, hp_bresp, hp_rresp;
    wire        hp_awvalid, hp_awready, hp_wlast, hp_wvalid, hp_wready, hp_bvalid, hp_bready;
    wire        hp_arvalid, hp_arready, hp_rlast, hp_rvalid, hp_rready;
    wire [63:0] hp_wdata, hp_rdata;
    wire [7:0]  hp_wstrb;

    ps_wrapper ps (
        .DDR_addr(DDR_addr), .DDR_ba(DDR_ba), .DDR_cas_n(DDR_cas_n), .DDR_ck_n(DDR_ck_n),
        .DDR_ck_p(DDR_ck_p), .DDR_cke(DDR_cke), .DDR_cs_n(DDR_cs_n), .DDR_dm(DDR_dm),
        .DDR_dq(DDR_dq), .DDR_dqs_n(DDR_dqs_n), .DDR_dqs_p(DDR_dqs_p), .DDR_odt(DDR_odt),
        .DDR_ras_n(DDR_ras_n), .DDR_reset_n(DDR_reset_n), .DDR_we_n(DDR_we_n),
        .FIXED_IO_ddr_vrn(FIXED_IO_ddr_vrn), .FIXED_IO_ddr_vrp(FIXED_IO_ddr_vrp),
        .FIXED_IO_mio(FIXED_IO_mio), .FIXED_IO_ps_clk(FIXED_IO_ps_clk),
        .FIXED_IO_ps_porb(FIXED_IO_ps_porb), .FIXED_IO_ps_srstb(FIXED_IO_ps_srstb),

        .M_AXIL_awaddr(axil_awaddr), .M_AXIL_awprot(axil_awprot),
        .M_AXIL_awvalid(axil_awvalid), .M_AXIL_awready(axil_awready),
        .M_AXIL_wdata(axil_wdata), .M_AXIL_wstrb(axil_wstrb),
        .M_AXIL_wvalid(axil_wvalid), .M_AXIL_wready(axil_wready),
        .M_AXIL_bresp(axil_bresp), .M_AXIL_bvalid(axil_bvalid), .M_AXIL_bready(axil_bready),
        .M_AXIL_araddr(axil_araddr), .M_AXIL_arprot(axil_arprot),
        .M_AXIL_arvalid(axil_arvalid), .M_AXIL_arready(axil_arready),
        .M_AXIL_rdata(axil_rdata), .M_AXIL_rresp(axil_rresp),
        .M_AXIL_rvalid(axil_rvalid), .M_AXIL_rready(axil_rready),

        .S_HP0_awid(hp_awid), .S_HP0_awaddr(hp_awaddr), .S_HP0_awlen(hp_awlen),
        .S_HP0_awsize(hp_awsize), .S_HP0_awburst(hp_awburst), .S_HP0_awlock(hp_awlock),
        .S_HP0_awcache(hp_awcache), .S_HP0_awprot(hp_awprot), .S_HP0_awqos(hp_awqos),
        .S_HP0_awvalid(hp_awvalid), .S_HP0_awready(hp_awready),
        .S_HP0_wid(hp_wid), .S_HP0_wdata(hp_wdata), .S_HP0_wstrb(hp_wstrb),
        .S_HP0_wlast(hp_wlast), .S_HP0_wvalid(hp_wvalid), .S_HP0_wready(hp_wready),
        .S_HP0_bid(hp_bid), .S_HP0_bresp(hp_bresp), .S_HP0_bvalid(hp_bvalid), .S_HP0_bready(hp_bready),
        .S_HP0_arid(hp_arid), .S_HP0_araddr(hp_araddr), .S_HP0_arlen(hp_arlen),
        .S_HP0_arsize(hp_arsize), .S_HP0_arburst(hp_arburst), .S_HP0_arlock(hp_arlock),
        .S_HP0_arcache(hp_arcache), .S_HP0_arprot(hp_arprot), .S_HP0_arqos(hp_arqos),
        .S_HP0_arvalid(hp_arvalid), .S_HP0_arready(hp_arready),
        .S_HP0_rid(hp_rid), .S_HP0_rdata(hp_rdata), .S_HP0_rresp(hp_rresp),
        .S_HP0_rlast(hp_rlast), .S_HP0_rvalid(hp_rvalid), .S_HP0_rready(hp_rready),

        .clk(clk), .rst_n(rst_n)
    );

    // ---- resets ---------------------------------------------------------------
    // sys_rst: everything, while the PS holds its reset. cpu_rst: the RISC-V
    // and its I/O, also while the ARM side holds it (CTRL bit 0).
    wire        cpu_hold;
    reg  [2:0]  sys_rst_s = 3'b111, cpu_rst_s = 3'b111;
    wire        sys_rst = sys_rst_s[2];
    wire        cpu_rst = cpu_rst_s[2];
    always @(posedge clk) begin
        sys_rst_s <= {sys_rst_s[1:0], ~rst_n};
        cpu_rst_s <= {cpu_rst_s[1:0], ~rst_n | cpu_hold};
    end

    // ---- memory: mig_arb's clients onto the PS DDR ----------------------------
    wire [31:0]  ram_base;
    wire         mem_err;
    wire [26:0]  app_addr;
    wire [2:0]   app_cmd;
    wire         app_en, app_rdy, app_wdf_wren, app_wdf_rdy, app_rd_data_valid;
    wire [127:0] app_wdf_data, app_rd_data;
    wire [15:0]  app_wdf_mask;

    ui2axi mem (
        .clk(clk), .rst(sys_rst), .base(ram_base), .err(mem_err),
        .app_addr(app_addr), .app_cmd(app_cmd), .app_en(app_en), .app_rdy(app_rdy),
        .app_wdf_data(app_wdf_data), .app_wdf_mask(app_wdf_mask), .app_wdf_wren(app_wdf_wren),
        .app_wdf_rdy(app_wdf_rdy), .app_rd_data(app_rd_data), .app_rd_data_valid(app_rd_data_valid),
        .axi_awid(hp_awid), .axi_awaddr(hp_awaddr), .axi_awlen(hp_awlen), .axi_awsize(hp_awsize),
        .axi_awburst(hp_awburst), .axi_awlock(hp_awlock), .axi_awcache(hp_awcache),
        .axi_awprot(hp_awprot), .axi_awqos(hp_awqos), .axi_awvalid(hp_awvalid), .axi_awready(hp_awready),
        .axi_wid(hp_wid), .axi_wdata(hp_wdata), .axi_wstrb(hp_wstrb), .axi_wlast(hp_wlast),
        .axi_wvalid(hp_wvalid), .axi_wready(hp_wready),
        .axi_bid(hp_bid), .axi_bresp(hp_bresp), .axi_bvalid(hp_bvalid), .axi_bready(hp_bready),
        .axi_arid(hp_arid), .axi_araddr(hp_araddr), .axi_arlen(hp_arlen), .axi_arsize(hp_arsize),
        .axi_arburst(hp_arburst), .axi_arlock(hp_arlock), .axi_arcache(hp_arcache),
        .axi_arprot(hp_arprot), .axi_arqos(hp_arqos), .axi_arvalid(hp_arvalid), .axi_arready(hp_arready),
        .axi_rid(hp_rid), .axi_rdata(hp_rdata), .axi_rresp(hp_rresp), .axi_rlast(hp_rlast),
        .axi_rvalid(hp_rvalid), .axi_rready(hp_rready)
    );

    // the RISC-V's bus (client 0) and drive A (client 2); client 1 (REU, debug
    // window) and the cartridge, video and engine ports come with stage B
    wire        m_request, m_rwn, m_rack;
    wire [7:0]  m_tag, m_rack_tag, m_dack_tag;
    wire [25:0] m_address;
    wire [3:0]  m_byte_en;
    wire [31:0] m_wdata, m_rdata;
    wire        cpu_tgl, cpu_done_tgl, cpu_we;
    wire [25:0] cpu_addr;
    wire [31:0] cpu_wdata, cpu_done_rdata;
    wire [3:0]  cpu_be;
    wire        dc_ext_tgl;
    wire [127:0] cpu_done_rline, dc_line;
    wire [21:0] dc_line_adr;
    wire        drv_tgl, drv_done_tgl, drv_we;
    wire [25:0] drv_addr;
    wire [31:0] drv_wdata;
    wire [3:0]  drv_be;
    wire [127:0] drv_done_rdata;
    wire [31:0] port_done_rdata;
    wire        port_done_tgl;

    cpu_mem_bridge bridge (
        .clk(clk), .rst(cpu_rst),
        .request(m_request), .tag(m_tag), .read_writen(m_rwn), .address(m_address),
        .byte_en(m_byte_en), .wdata(m_wdata), .rdata(m_rdata), .rack(m_rack),
        .rack_tag(m_rack_tag), .dack_tag(m_dack_tag),
        .req_tgl(cpu_tgl), .a_addr(cpu_addr), .a_we(cpu_we), .a_wdata(cpu_wdata), .a_be(cpu_be),
        .done_tgl(cpu_done_tgl), .done_rdata(cpu_done_rdata),
        .done_rline(cpu_done_rline), .line(dc_line), .line_adr(dc_line_adr)
    );

    mig_arb arb (
        .ui_clk(clk), .ui_rst(sys_rst), .calib_done(1'b1),
        .req_tgl({drv_tgl, 1'b0, cpu_tgl}), .addr({drv_addr, 26'd0, cpu_addr}),
        .we({drv_we, 1'b0, cpu_we}), .wdata({drv_wdata, 32'd0, cpu_wdata}),
        .be({drv_be, 4'd0, cpu_be}),
        .done_tgl({drv_done_tgl, port_done_tgl, cpu_done_tgl}), .rdata({port_done_rdata, cpu_done_rdata}),
        .rdata_line(drv_done_rdata), .rline0(cpu_done_rline), .ext_wr_tgl(dc_ext_tgl),
        .c_addr(27'd0), .c_cmd(3'd0), .c_en(1'b0), .c_rdy(), .c_wdf_data(128'd0),
        .c_wdf_mask(16'd0), .c_wdf_wren(1'b0), .c_wdf_rdy(), .c_rd_data(), .c_rd_data_valid(),
        .v_addr(27'd0), .v_cmd(3'd0), .v_en(1'b0), .v_rdy(), .v_wdf_data(128'd0),
        .v_wdf_mask(16'd0), .v_wdf_wren(1'b0), .v_wdf_rdy(), .v_rd_data_valid(), .v_urgent(1'b0),
        .e_addr(27'd0), .e_cmd(3'd0), .e_en(1'b0), .e_rdy(), .e_wdf_data(128'd0),
        .e_wdf_mask(16'd0), .e_wdf_wren(1'b0), .e_rd_data_valid(),
        .app_addr(app_addr), .app_cmd(app_cmd), .app_en(app_en), .app_rdy(app_rdy),
        .app_wdf_data(app_wdf_data), .app_wdf_mask(app_wdf_mask), .app_wdf_wren(app_wdf_wren),
        .app_wdf_rdy(app_wdf_rdy), .app_rd_data(app_rd_data), .app_rd_data_valid(app_rd_data_valid)
    );

    // ---- stubs for what stage A does not have ---------------------------------
    // The C64 (spec 6.1): every DMA byte is answered at once and reads 0xFF.
    wire        dma_req_tgl;
    reg  [1:0]  dma_s = 2'b00;
    always @(posedge clk) dma_s <= {dma_s[0], dma_req_tgl};

    // our IO block (trx_io) and the EEPROM window: acked two clocks after the
    // request, reads 0
    wire        cw_we, cw_re;
    reg  [1:0]  cw_s = 2'b00;
    always @(posedge clk) cw_s <= {cw_s[0], (cw_we | cw_re) & ~cw_s[0] & ~cw_s[1]};

    // the overlay's registers, screen and colour RAM: the menu reads its
    // screen back, so this is memory (read data one clock after the address)
    wire        ovl_we;
    wire [14:0] ovl_addr;
    wire [7:0]  ovl_wdata;
    reg  [7:0]  ovl_rdata;
    reg  [7:0]  ovl_ram [0:16383];
    always @(posedge clk) begin
        if (ovl_we && !ovl_addr[14]) ovl_ram[ovl_addr[13:0]] <= ovl_wdata;
        ovl_rdata <= ovl_ram[ovl_addr[13:0]];
    end

    // ---- the Ultimate application's system ---------------------------------------
    wire        con_valid;
    wire [7:0]  con_data;
    wire [127:0] rv_tap;
    wire [2:0]  drive_leds_n;
    wire        drv_clk_o, drv_data_o;

    ultimate_sys #(.g_capabilities(CAPABILITIES)) ult (
        .clock(clk), .reset(cpu_rst),
        .mem_request(m_request), .mem_tag(m_tag), .mem_read_writen(m_rwn),
        .mem_address(m_address), .mem_byte_en(m_byte_en), .mem_wdata(m_wdata),
        .mem_rdata(m_rdata), .mem_rack(m_rack), .mem_rack_tag(m_rack_tag),
        .mem_dack_tag(m_dack_tag),
        .ddr_ready(1'b1),
        .uart_txd(uart_txd), .uart_rxd(uart_rxd),
        .con_valid(con_valid), .con_data(con_data),
        // no Ethernet: the MAC idles in the system clock, no PHY answers on MDIO
        .eth_clock(clk), .eth_reset(cpu_rst),
        .eth_tx_data(), .eth_tx_eof(), .eth_tx_valid(), .eth_tx_ready(1'b1),
        .eth_rx_data(8'd0), .eth_rx_sof(1'b0), .eth_rx_eof(1'b0), .eth_rx_valid(1'b0),
        .mdc(), .mdio_i(1'b1), .mdio_o(),
        .wifi_txd(), .wifi_rxd(1'b1), .wifi_rts(), .wifi_cts(1'b0),
        .sd_ssn(), .sd_clk(), .sd_mosi(), .sd_miso(1'b1), .sd_detectn(1'b1),
        .flash_csn(), .flash_sck(), .flash_mosi(), .flash_miso(1'b1),
        .keys(64'd0), .joys(10'd0),
        .restore_pin(1'b0), .scanlines(), .c64_dbg_tgl(1'b0), .c64_dbg_data(8'd0),
        .iec_reset_n(1'b1),
        .app_keys(), .app_reset(), .app_restore(), .app_freeze(),
        .app_joy1(), .app_joy2(), .c64_reset_sense(1'b0), .ui_btn(3'b000), .tick_1kHz_o(),
        .hdmi_hpd(1'b0), .hdmi_ddc_en(),
        .c64_reset_req(), .c64_pause_req(), .c64_ultimax_req(),
        .slot_pins(3'b011), .c64_bus_int(), .c64_bus_ext(),
        .video_fmt(),
        .turbo_en(), .turbo_prefer(), .turbo_upd_tgl(),
        .speaker_en(), .speaker_vol(),
        .mix_l(), .mix_r(), .mix_spk(),
        .sid_base(), .sid_mask(), .sid_split(), .sid_waves(),
        .sock_base(), .sock_mask(), .sock_en(), .stereo_sel(), .sock_gains(),
        .sid_res(), .sid_digi(), .sidcv_we(), .sidcv_addr(), .sidcv_wdata(),
        .sid_lv_addr(), .sid_lv_data(8'd0),
        .sid_gains(), .sid_gains2(), .smp_en(),
        .cart_type(), .cart_kill_tgl(), .reu_enable(), .reu_size(),
        .cart_force_tgl(), .cart_active(1'b0),
        .dma_req_tgl(dma_req_tgl), .dma_addr(), .dma_we(), .dma_wdata(),
        .dma_bus(), .dma_rom(),
        .dma_done_tgl(dma_s[1]), .dma_rdata(8'hFF), .dbg_stop(1'b0),
        .stream_ena(), .udp_we(), .udp_addr(), .udp_wdata(),
        .i2c_we(), .i2c_re(), .i2c_addr(), .i2c_wdata(), .i2c_rdata(8'd0),
        .ovl_we(ovl_we), .ovl_addr(ovl_addr), .ovl_wdata(ovl_wdata), .ovl_rdata(ovl_rdata),
        .pal_we(), .pal_addr(), .pal_wdata(),
        .bl_we(), .bl_addr(), .bl_wdata(), .bl_rdata(8'd0), .bl_irq(1'b0),
        .cw_we(cw_we), .cw_re(cw_re), .cw_addr(), .cw_wdata(), .cw_rdata(8'd0),
        .cw_ack(cw_s[1]), .cw_irq(1'b0),
        .c64_clock(clk), .uci_bus_addr(16'd0), .uci_ev(1'b0), .uci_ev_addr(16'd0),
        .uci_ev_data(8'd0), .uci_ev_we(1'b0), .uci_ev_io(1'b0), .uci_dout(),
        .uci_oe(), .uci_c64_irq(), .uci_freeze(),
        .caseled_sel(), .caseled_set(), .busy_any(), .busy_usb(),
        // no USB: the host's PHY side idles in the system clock
        .ulpi_clock(clk), .ulpi_nxt(1'b0), .ulpi_dir(1'b0), .ulpi_stp(),
        .ulpi_data_i(8'd0), .ulpi_data_o(), .ulpi_data_t(),
        .ulpi_reset_req(), .hub_reset_n(),
        // the serial bus: nobody but drive A on it
        .iec_atn_i(1'b1), .iec_clk_i(drv_clk_o), .iec_data_i(drv_data_o),
        .iec_clk_o(drv_clk_o), .iec_data_o(drv_data_o), .drive_leds_n(drive_leds_n), .drive_audio(),
        .drive_dbg(), .drive_halt(1'b0),
        .drive_trace(), .drive_trace_valid(),
        .rv_tap(rv_tap),
        .drv_mem_tgl(drv_tgl), .drv_mem_addr(drv_addr), .drv_mem_we(drv_we), .drv_mem_wdata(drv_wdata),
        .drv_mem_be(drv_be), .drv_mem_done(drv_done_tgl), .drv_mem_rdata(drv_done_rdata),
        .dc_ext_tgl(dc_ext_tgl), .dc_line(dc_line), .dc_line_adr(dc_line_adr),
        .icap_we(), .icap_data()
    );

    // ---- the ARM side ---------------------------------------------------------
    pynq_mgmt mgmt (
        .clk(clk), .rst_n(rst_n),
        .s_awaddr(axil_awaddr[11:0]), .s_awvalid(axil_awvalid), .s_awready(axil_awready),
        .s_wdata(axil_wdata), .s_wvalid(axil_wvalid), .s_wready(axil_wready),
        .s_bresp(axil_bresp), .s_bvalid(axil_bvalid), .s_bready(axil_bready),
        .s_araddr(axil_araddr[11:0]), .s_arvalid(axil_arvalid), .s_arready(axil_arready),
        .s_rdata(axil_rdata), .s_rresp(axil_rresp), .s_rvalid(axil_rvalid), .s_rready(axil_rready),
        .cpu_hold(cpu_hold), .ram_base(ram_base), .mem_err(mem_err), .cpu_in_reset(cpu_rst),
        .con_valid(con_valid), .con_data(con_data), .rv_tap(rv_tap),
        .mem_rd_ev(app_en & app_rdy & (app_cmd == 3'b001)),
        .mem_wr_ev(app_en & app_rdy & (app_cmd == 3'b000))
    );

    // LD0 blinks with FCLK0, LD1 the RISC-V runs, LD2 console activity,
    // LD3 memory port error
    reg [26:0] beat = 27'd0;
    reg [22:0] con_led = 23'd0;
    always @(posedge clk) begin
        beat <= beat + 1'b1;
        if (con_valid) con_led <= {23{1'b1}};
        else if (con_led != 23'd0) con_led <= con_led - 1'b1;
    end
    assign led = {mem_err, con_led != 23'd0, ~cpu_rst, beat[26]};
endmodule
