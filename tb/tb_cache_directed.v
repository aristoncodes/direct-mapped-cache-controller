//==============================================================================
// Testbench   : tb_cache_directed
// Owner       : Aditya Yadav
// Description : Self-checking directed tests for cache_top (docs/spec.md 5.1).
//               A golden memory model checks every read. FSM state, memory
//               traffic and the controller counters are observed through
//               hierarchical references into the DUT.
// Waveforms   : sim/cache_waves.vcd
//==============================================================================
`timescale 1ns/1ps

module tb_cache_directed;

    localparam MEM_WORDS     = 4096;
    localparam MEM_LATENCY   = 5;
    localparam HIT_CYCLES    = 1;                      // COMPARE_TAG only
    localparam CLEAN_CYCLES  = MEM_LATENCY + 3;        // compare + allocate + compare
    localparam DIRTY_CYCLES  = 2 * MEM_LATENCY + 4;    // + write-back
    localparam TIMEOUT       = 100;
    localparam ST_WRITE_BACK = 2'b10;

    reg         clk;
    reg         rst;
    reg         req;
    reg         we;
    reg  [31:0] addr;
    reg  [31:0] wdata;
    wire [31:0] rdata;
    wire        ready;

    cache_top #(.MEM_WORDS(MEM_WORDS), .MEM_LATENCY(MEM_LATENCY)) dut (
        .clk(clk), .rst(rst), .req(req), .we(we), .addr(addr),
        .wdata(wdata), .rdata(rdata), .ready(ready)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Golden reference: what the CPU should see at every word address
    reg [31:0] golden [0:MEM_WORDS-1];

    integer passed, failed;
    integer errors;                 // errors inside the current test
    integer lat;                    // latency of the last access
    integer wb_cycles;              // cycles spent in WRITE_BACK
    integer mem_cycles;             // cycles with a memory request active
    integer i;

    always @(posedge clk) begin
        if (!rst) begin
            if (dut.u_controller.state_reg == ST_WRITE_BACK) wb_cycles = wb_cycles + 1;
            if (dut.cm_mem_req) mem_cycles = mem_cycles + 1;
        end
    end

    //--------------------------------------------------------------------------
    // Helpers
    //--------------------------------------------------------------------------
    task check;
        input            cond;
        input [8*64-1:0] msg;
        begin
            if (cond !== 1'b1) begin
                errors = errors + 1;
                $display("       - failed check: %0s (t=%0t)", msg, $time);
            end
        end
    endtask

    task report;
        input [8*64-1:0] name;
        begin
            if (errors == 0) begin
                passed = passed + 1;
                $display("[PASS] %0s", name);
            end else begin
                failed = failed + 1;
                $display("[FAIL] %0s", name);
            end
            errors = 0;
        end
    endtask

    // One CPU transaction. Inputs change on negedge; ready is sampled on negedge.
    // keep_req = 1 leaves req high so the next access follows back-to-back.
    task access;
        input        is_write;
        input [31:0] a;
        input [31:0] d;
        input        keep_req;
        reg   [31:0] got;
        begin
            req = 1'b1; we = is_write; addr = a; wdata = d;
            @(posedge clk);                 // IDLE accepts the request
            lat = 0;
            @(negedge clk);
            lat = 1;
            while (ready !== 1'b1 && lat < TIMEOUT) begin
                @(negedge clk);
                lat = lat + 1;
            end
            check(ready === 1'b1, "ready timed out");
            got = rdata;
            if (is_write) begin
                golden[a[13:2]] = d;
            end else if (got !== golden[a[13:2]]) begin
                errors = errors + 1;
                $display("       - read mismatch addr=%h got=%h expected=%h",
                         a, got, golden[a[13:2]]);
            end
            @(posedge clk);                 // transaction completes
            @(negedge clk);                 // controller is back in IDLE
            if (!keep_req) req = 1'b0;
        end
    endtask

    task read;
        input [31:0] a;
        begin access(1'b0, a, 32'h0, 1'b0); end
    endtask

    task write;
        input [31:0] a;
        input [31:0] d;
        begin access(1'b1, a, d, 1'b0); end
    endtask

    //--------------------------------------------------------------------------
    // Test sequence
    //--------------------------------------------------------------------------
    initial begin
        $dumpfile("sim/cache_waves.vcd");
        $dumpvars(0, tb_cache_directed);

        for (i = 0; i < MEM_WORDS; i = i + 1) golden[i] = 32'hA000_0000 + i;
        passed = 0; failed = 0; errors = 0;
        wb_cycles = 0; mem_cycles = 0;
        req = 1'b0; we = 1'b0; addr = 32'h0; wdata = 32'h0;

        // 1. Reset and cold start
        rst = 1'b1;
        repeat (3) @(posedge clk);
        @(negedge clk) rst = 1'b0;
        @(negedge clk);
        check(ready === 1'b0, "ready low after reset");
        check(dut.u_controller.hit_count  === 32'd0, "hit_count is 0");
        check(dut.u_controller.miss_count === 32'd0, "miss_count is 0");
        for (i = 0; i < 256; i = i + 1)
            check(dut.u_array.valid_array[i] === 1'b0, "all lines invalid");
        report("T1  Reset and cold start");

        // 2. Compulsory read miss + refill
        read(32'h0000_0000);
        check(lat == CLEAN_CYCLES, "clean miss latency");
        check(dut.u_controller.miss_count === 32'd1, "miss_count is 1");
        check(dut.u_array.valid_array[0] === 1'b1, "line 0 now valid");
        report("T2  Compulsory read miss and refill");

        // 3. Hit counter after one miss: the refill retry must not count as a hit
        check(dut.u_controller.hit_count === 32'd0,
              "hit_count must stay 0 after a miss (spec note 4.1)");
        report("T3  Refill retry is not counted as a hit");

        // 4. Spatial locality: other three words hit with no memory traffic
        mem_cycles = 0;
        read(32'h0000_0004); check(lat == HIT_CYCLES, "word 1 single-cycle hit");
        read(32'h0000_0008); check(lat == HIT_CYCLES, "word 2 single-cycle hit");
        read(32'h0000_000C); check(lat == HIT_CYCLES, "word 3 single-cycle hit");
        read(32'h0000_0000); check(lat == HIT_CYCLES, "word 0 single-cycle hit");
        check(mem_cycles == 0, "no memory traffic on hits");
        check(dut.u_controller.miss_count === 32'd1, "miss_count unchanged");
        report("T4  Read hits on all four word offsets");

        // 5. Write hit marks the line dirty and does not touch memory
        mem_cycles = 0;
        write(32'h0000_0004, 32'hDEAD_BEEF);
        check(lat == HIT_CYCLES, "write hit latency");
        check(dut.u_array.dirty_array[0] === 1'b1, "dirty bit set");
        check(mem_cycles == 0, "no memory traffic on write hit");
        check(dut.u_memory.mem[1] === 32'hA000_0001, "memory still stale (write-back)");
        read(32'h0000_0004);
        check(lat == HIT_CYCLES, "read-after-write hit");
        report("T5  Write hit sets dirty bit, memory untouched");

        // 6. Dirty conflict eviction: same index, different tag
        wb_cycles = 0;
        read(32'h0000_1000);
        check(lat == DIRTY_CYCLES, "dirty miss latency");
        check(wb_cycles > 0, "WRITE_BACK visited");
        check(dut.u_memory.mem[1] === 32'hDEAD_BEEF, "evicted word written to memory");
        check(dut.u_array.dirty_array[0] === 1'b0, "new line is clean");
        report("T6  Dirty conflict eviction writes back");

        // 7. Clean conflict eviction, then evicted data persists
        wb_cycles = 0;
        read(32'h0000_0004);
        check(lat == CLEAN_CYCLES, "clean miss latency");
        check(wb_cycles == 0, "WRITE_BACK skipped");
        report("T7  Clean conflict miss skips write-back, data persists");

        // 8. Write miss on a clean line allocates, then updates one word
        write(32'h0000_0208, 32'hCAFE_F00D);
        check(lat == CLEAN_CYCLES, "write miss latency");
        check(dut.u_array.dirty_array[8'h20] === 1'b1, "allocated line is dirty");
        read(32'h0000_0200); check(lat == HIT_CYCLES, "word 0 kept from memory");
        read(32'h0000_0204); check(lat == HIT_CYCLES, "word 1 kept from memory");
        read(32'h0000_0208); check(lat == HIT_CYCLES, "word 2 updated");
        read(32'h0000_020C); check(lat == HIT_CYCLES, "word 3 kept from memory");
        report("T8  Write miss allocates then writes (write-allocate)");

        // 9. Write miss that evicts a dirty line
        wb_cycles = 0;
        write(32'h0000_1204, 32'h1234_5678);
        check(lat == DIRTY_CYCLES, "dirty write miss latency");
        check(wb_cycles > 0, "WRITE_BACK visited");
        check(dut.u_memory.mem[12'h082] === 32'hCAFE_F00D, "victim written back");
        read(32'h0000_1204);
        read(32'h0000_0208);
        check(dut.u_memory.mem[12'h481] === 32'h1234_5678, "second victim written back");
        report("T9  Dirty write miss");

        // 10. First and last index do not alias
        read(32'h0000_0000);
        write(32'h0000_0FF0, 32'h0BAD_CAFE);
        write(32'h0000_0000, 32'h5555_AAAA);
        read(32'h0000_0FF0); check(lat == HIT_CYCLES, "index 255 still cached");
        read(32'h0000_0000); check(lat == HIT_CYCLES, "index 0 still cached");
        report("T10 Index 0 and index 255 are independent");

        // 11. Back-to-back requests with req held high
        access(1'b1, 32'h0000_0300, 32'h1111_1111, 1'b1);
        access(1'b1, 32'h0000_0304, 32'h2222_2222, 1'b1);
        check(lat == HIT_CYCLES, "back-to-back write hit");
        access(1'b0, 32'h0000_0300, 32'h0, 1'b1);
        check(lat == HIT_CYCLES, "back-to-back read hit");
        access(1'b0, 32'h0000_0304, 32'h0, 1'b0);
        check(lat == HIT_CYCLES, "back-to-back read hit");
        report("T11 Back-to-back requests");

        $display("------------------------------------------------------------");
        $display("Total Passed: %0d   Total Failed: %0d", passed, failed);
        $display("Controller counters: hit_count=%0d miss_count=%0d",
                 dut.u_controller.hit_count, dut.u_controller.miss_count);
        $finish;
    end

endmodule
