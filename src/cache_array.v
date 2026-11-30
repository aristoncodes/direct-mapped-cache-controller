//==============================================================================
// Module      : cache_array
// Author      : Satyam Singh (GitHub: satyam19-prog)
// Description : Parameterized direct-mapped cache storage array holding
//               256 lines of valid bit, dirty bit, 20-bit tag, and 128-bit
//               (4 x 32-bit word) data blocks. Provides combinational reads
//               for single-cycle tag comparison and synchronous updates on
//               CPU write hits and memory block allocations.
//==============================================================================

module cache_array #(
    parameter ADDR_WIDTH       = 32,
    parameter DATA_WIDTH       = 32,
    parameter CACHE_SIZE_BYTES = 4096,
    parameter BLOCK_SIZE_BYTES = 16
) (
    input  wire         clk,
    input  wire         rst,
    input  wire [7:0]   index,
    input  wire [1:0]   word_offset,
    input  wire [19:0]  tag_in,
    input  wire [31:0]  wdata_word,
    input  wire [127:0] wdata_block,
    input  wire         write_word_en,
    input  wire         write_block_en,
    input  wire         set_dirty,
    input  wire         clear_dirty,
    output wire         hit,
    output wire         valid_out,
    output wire         dirty_out,
    output wire [19:0]  tag_out,
    output wire [31:0]  rdata_word,
    output wire [127:0] rdata_block
);

    // Verilog-2001 constant log2 helper for derived array dimensions
    function integer clog2;
        input integer value;
        integer v;
        begin
            v = value - 1;
            for (clog2 = 0; v > 0; clog2 = clog2 + 1) begin
                v = v >> 1;
            end
        end
    endfunction

    localparam NUM_LINES   = CACHE_SIZE_BYTES / BLOCK_SIZE_BYTES;
    localparam BLOCK_WIDTH = BLOCK_SIZE_BYTES * 8;
    localparam TAG_WIDTH   = ADDR_WIDTH - clog2(CACHE_SIZE_BYTES);

    // Cache storage arrays
    reg                   valid_array [0:NUM_LINES-1];
    reg                   dirty_array [0:NUM_LINES-1];
    reg [TAG_WIDTH-1:0]   tag_array   [0:NUM_LINES-1];
    reg [BLOCK_WIDTH-1:0] data_array  [0:NUM_LINES-1];

    integer i;

    // Combinational read outputs for single-cycle COMPARE_TAG evaluation
    assign valid_out   = valid_array[index];
    assign dirty_out   = dirty_array[index];
    assign tag_out     = tag_array[index];
    assign rdata_block = data_array[index];
    assign hit         = valid_array[index] && (tag_array[index] == tag_in);

    assign rdata_word  = (word_offset == 2'b00) ? rdata_block[31:0]  :
                         (word_offset == 2'b01) ? rdata_block[63:32] :
                         (word_offset == 2'b10) ? rdata_block[95:64] :
                                                  rdata_block[127:96];

    // Synchronous reset and cache line updates
    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < NUM_LINES; i = i + 1) begin
                valid_array[i] <= 1'b0;
                dirty_array[i] <= 1'b0;
            end
        end else if (write_block_en) begin
            // ALLOCATE fill from main memory
            data_array[index]  <= wdata_block;
            tag_array[index]   <= tag_in;
            valid_array[index] <= 1'b1;
            if (clear_dirty) begin
                dirty_array[index] <= 1'b0;
            end
        end else if (write_word_en) begin
            // CPU write hit: overwrite targeted 32-bit word in block
            case (word_offset)
                2'b00: data_array[index][31:0]   <= wdata_word;
                2'b01: data_array[index][63:32]  <= wdata_word;
                2'b10: data_array[index][95:64]  <= wdata_word;
                2'b11: data_array[index][127:96] <= wdata_word;
            endcase
            if (set_dirty) begin
                dirty_array[index] <= 1'b1;
            end
        end else begin
            // Standalone dirty-bit maintenance if asserted independently
            if (clear_dirty) begin
                dirty_array[index] <= 1'b0;
            end else if (set_dirty) begin
                dirty_array[index] <= 1'b1;
            end
        end
    end

endmodule
