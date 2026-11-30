//==============================================================================
// Module      : main_memory
// Author      : Satyam Singh (GitHub: satyam19-prog)
// Description : Block-addressable multi-cycle main memory model supporting
//               128-bit (4 x 32-bit word) block reads and writes with a
//               configurable cycle latency counter and 1-cycle mem_ready pulse.
//               Initializes deterministically and supports optional $readmemh
//               override via +MEM_FILE=<path> simulation plusarg.
//==============================================================================

module main_memory #(
    parameter ADDR_WIDTH  = 32,
    parameter BLOCK_WIDTH = 128,
    parameter MEM_WORDS   = 4096,
    parameter LATENCY     = 5
) (
    input  wire         clk,
    input  wire         rst,
    input  wire         mem_req,
    input  wire         mem_we,
    input  wire [31:0]  mem_addr,
    input  wire [127:0] mem_wdata,
    output reg  [127:0] mem_rdata,
    output reg          mem_ready
);

    // 32-bit word storage array (default 4096 words = 16 KB = 1024 blocks)
    reg [31:0] mem [0:MEM_WORDS-1];

    // Internal latency cycle counter
    reg [31:0] cycle_cnt;

    // Block-aligned base word index: mem_addr[13:4] * 4
    wire [11:0] base_word_idx;
    assign base_word_idx = {mem_addr[13:4], 2'b00};

    // Deterministic memory initialization with optional $readmemh override
    integer i;
    reg [8*256-1:0] mem_file;
    initial begin
        for (i = 0; i < MEM_WORDS; i = i + 1) begin
            mem[i] = 32'hA000_0000 + i;
        end
        if ($value$plusargs("MEM_FILE=%s", mem_file)) begin
            $readmemh(mem_file, mem);
        end
    end

    // Multi-cycle latency counter and 128-bit block read/write handshake
    always @(posedge clk) begin
        if (rst) begin
            cycle_cnt <= 32'd0;
            mem_ready <= 1'b0;
            mem_rdata <= {BLOCK_WIDTH{1'b0}};
        end else if (!mem_req || mem_ready) begin
            // Reset counter and de-assert ready when idle or after 1-cycle pulse
            cycle_cnt <= 32'd0;
            mem_ready <= 1'b0;
        end else begin
            if (cycle_cnt == LATENCY - 1) begin
                mem_ready <= 1'b1;
                cycle_cnt <= 32'd0;
                if (mem_we) begin
                    mem[base_word_idx]         <= mem_wdata[31:0];
                    mem[base_word_idx + 12'd1] <= mem_wdata[63:32];
                    mem[base_word_idx + 12'd2] <= mem_wdata[95:64];
                    mem[base_word_idx + 12'd3] <= mem_wdata[127:96];
                end else begin
                    mem_rdata <= {mem[base_word_idx + 12'd3],
                                  mem[base_word_idx + 12'd2],
                                  mem[base_word_idx + 12'd1],
                                  mem[base_word_idx]};
                end
            end else begin
                cycle_cnt <= cycle_cnt + 32'd1;
                mem_ready <= 1'b0;
            end
        end
    end

endmodule
