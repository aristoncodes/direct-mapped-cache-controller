//==============================================================================
// Module      : cache_top
// Author      : Manya Verma (implementation)
// Description : Top-level integration of cache_controller, cache_array, and main_memory.
//==============================================================================

module cache_top #(
    parameter ADDR_WIDTH       = 32,
    parameter DATA_WIDTH       = 32,
    parameter CACHE_SIZE_BYTES = 4096,
    parameter BLOCK_SIZE_BYTES = 16,
    parameter MEM_WORDS        = 4096,
    parameter MEM_LATENCY      = 5
) (
    input  wire        clk,
    input  wire        rst,
    // CPU interface as per spec
    input  wire        req,
    input  wire        we,
    input  wire [31:0] addr,
    input  wire [31:0] wdata,
    output wire [31:0] rdata,
    output wire        ready
);

    //==========================================================================
    // Signals between modules
    //==========================================================================
    // cache_controller <-> cache_array
    wire [7:0]   ca_index;
    wire [1:0]   ca_word_offset;
    wire [19:0]  ca_tag_in;
    wire [31:0]  ca_wdata_word;
    wire [127:0] ca_wdata_block;
    wire         ca_write_word_en;
    wire         ca_write_block_en;
    wire         ca_set_dirty;
    wire         ca_clear_dirty;
    wire         ca_hit;
    wire         ca_valid_out;
    wire         ca_dirty_out;
    wire [19:0]  ca_tag_out;
    wire [31:0]  ca_rdata_word;
    wire [127:0] ca_rdata_block;

    // cache_controller <-> main_memory
    wire         cm_mem_req;
    wire         cm_mem_we;
    wire [31:0]  cm_mem_addr;
    wire [127:0] cm_mem_wdata;
    wire [127:0] cm_mem_rdata;
    wire         cm_mem_ready;

    //==========================================================================
    // Instantiate cache_controller (using spec’s CPU‑side port names)
    //==========================================================================
    cache_controller #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_controller (
        .clk(clk),
        .rst(rst),
        // CPU side (renamed to match spec)
        .cpu_req(req),
        .cpu_we(we),
        .cpu_addr(addr),
        .cpu_wdata(wdata),
        .cpu_rdata(rdata),
        .cpu_ready(ready),
        // cache_array interface
        .index(ca_index),
        .word_offset(ca_word_offset),
        .tag_in(ca_tag_in),
        .wdata_word(ca_wdata_word),
        .wdata_block(ca_wdata_block),
        .write_word_en(ca_write_word_en),
        .write_block_en(ca_write_block_en),
        .set_dirty(ca_set_dirty),
        .clear_dirty(ca_clear_dirty),
        .hit(ca_hit),
        .valid_out(ca_valid_out),
        .dirty_out(ca_dirty_out),
        .tag_out(ca_tag_out),
        .rdata_word(ca_rdata_word),
        .rdata_block(ca_rdata_block),
        // main_memory interface
        .mem_req(cm_mem_req),
        .mem_we(cm_mem_we),
        .mem_addr(cm_mem_addr),
        .mem_wdata(cm_mem_wdata),
        .mem_rdata(cm_mem_rdata),
        .mem_ready(cm_mem_ready),
        // performance counters (optional, left unconnected)
        .hit_count(),
        .miss_count()
    );

    //==========================================================================
    // Instantiate cache_array (ports must match cache_array.v definition)
    //==========================================================================
    cache_array #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .CACHE_SIZE_BYTES(CACHE_SIZE_BYTES),
        .BLOCK_SIZE_BYTES(BLOCK_SIZE_BYTES)
    ) u_array (
        .clk(clk),
        .rst(rst),
        .index(ca_index),
        .word_offset(ca_word_offset),
        .tag_in(ca_tag_in),
        .wdata_word(ca_wdata_word),
        .wdata_block(ca_wdata_block),
        .write_word_en(ca_write_word_en),
        .write_block_en(ca_write_block_en),
        .set_dirty(ca_set_dirty),
        .clear_dirty(ca_clear_dirty),
        .hit(ca_hit),
        .valid_out(ca_valid_out),
        .dirty_out(ca_dirty_out),
        .tag_out(ca_tag_out),
        .rdata_word(ca_rdata_word),
        .rdata_block(ca_rdata_block)
    );

    //==========================================================================
    // Instantiate main_memory (ports must match main_memory.v definition)
    //==========================================================================
    main_memory #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .BLOCK_WIDTH(128),
        .MEM_WORDS(MEM_WORDS),
        .LATENCY(MEM_LATENCY)
    ) u_memory (
        .clk(clk),
        .rst(rst),
        .mem_req(cm_mem_req),
        .mem_we(cm_mem_we),
        .mem_addr(cm_mem_addr),
        .mem_wdata(cm_mem_wdata),
        .mem_rdata(cm_mem_rdata),
        .mem_ready(cm_mem_ready)
    );

endmodule
