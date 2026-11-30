//==============================================================================
// Testbench   : tb_cache_perf
// Owner       : Aditya Yadav
// Description : Workload benchmarks for cache_top (docs/spec.md 5.2).
//               Hits and misses are classified from the latency seen at the CPU
//               port (1 cycle = hit), independently of the RTL counters.
//
//               Hit Time     = 1 cycle (COMPARE_TAG)
//               Miss Penalty = measured average miss latency - Hit Time
//               AMAT         = Hit Time + Miss Rate * Miss Penalty
//               Total_Cycles also includes the IDLE cycle between requests.
// Output      : results/amat_summary.csv
//==============================================================================
`timescale 1ns/1ps

module tb_cache_perf;

    localparam MEM_WORDS   = 4096;
    localparam MEM_LATENCY = 5;
    localparam HIT_TIME    = 1;
    localparam N           = 256;     // accesses per workload
    localparam TIMEOUT     = 100;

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

    reg [31:0] golden [0:MEM_WORDS-1];

    integer cycle;                    // free-running cycle counter
    integer hits, misses, miss_cycles, start_cycle, data_errors, total_errors;
    integer csv, i, seed;
    reg [31:0] r;

    initial cycle = 0;
    always @(posedge clk) cycle = cycle + 1;

    // Reset the cache and counters. Reset drops dirty lines, so the golden
    // model is reloaded from main memory.
    task start_workload;
        integer k;
        begin
            @(negedge clk);
            rst = 1'b1; req = 1'b0;
            repeat (3) @(posedge clk);
            @(negedge clk) rst = 1'b0;
            for (k = 0; k < MEM_WORDS; k = k + 1) golden[k] = dut.u_memory.mem[k];
            hits = 0; misses = 0; miss_cycles = 0; data_errors = 0;
            start_cycle = cycle;
        end
    endtask

    task access;
        input        is_write;
        input [31:0] a;
        input [31:0] d;
        integer      lat;
        begin
            req = 1'b1; we = is_write; addr = a; wdata = d;
            @(posedge clk);
            @(negedge clk);
            lat = 1;
            while (ready !== 1'b1 && lat < TIMEOUT) begin
                @(negedge clk);
                lat = lat + 1;
            end
            if (ready !== 1'b1) begin
                $display("ERROR: ready timed out at addr %h", a);
                $finish;
            end
            if (is_write)
                golden[a[13:2]] = d;
            else if (rdata !== golden[a[13:2]])
                data_errors = data_errors + 1;
            if (lat == HIT_TIME) begin
                hits = hits + 1;
            end else begin
                misses = misses + 1;
                miss_cycles = miss_cycles + lat;
            end
            @(posedge clk);
            @(negedge clk);
            req = 1'b0;
        end
    endtask

    task finish_workload;
        input [8*24-1:0] name;
        integer total, cycles;
        real hit_rate, miss_rate, penalty, amat;
        begin
            total     = hits + misses;
            cycles    = cycle - start_cycle;
            hit_rate  = 100.0 * hits / total;
            miss_rate = 100.0 * misses / total;
            penalty   = (misses == 0) ? 0.0 : (1.0 * miss_cycles / misses) - HIT_TIME;
            amat      = HIT_TIME + (miss_rate / 100.0) * penalty;
            $fdisplay(csv, "%0s,%0d,%0d,%0d,%0.2f,%0.2f,%0.2f,%0.2f,%0d",
                      name, total, hits, misses, hit_rate, miss_rate,
                      penalty, amat, cycles);
            $display("%-18s %8d %5d %6d %8.2f %9.2f %8.2f %6.2f %7d",
                     name, total, hits, misses, hit_rate, miss_rate,
                     penalty, amat, cycles);
            if (data_errors != 0)
                $display("ERROR: %0d data mismatches in %0s", data_errors, name);
            if (dut.u_controller.miss_count !== misses)
                $display("WARNING: %0s miss_count=%0d, testbench saw %0d",
                         name, dut.u_controller.miss_count, misses);
            if (dut.u_controller.hit_count !== hits)
                $display("WARNING: %0s hit_count=%0d, testbench saw %0d",
                         name, dut.u_controller.hit_count, hits);
            total_errors = total_errors + data_errors;
        end
    endtask

    initial begin
        csv = $fopen("results/amat_summary.csv", "w");
        if (csv == 0) begin
            $display("ERROR: cannot open results/amat_summary.csv (run from repo root)");
            $finish;
        end
        $fdisplay(csv, "Workload,Accesses,Hits,Misses,Hit_Rate_Pct,Miss_Rate_Pct,Avg_Miss_Penalty_Cycles,AMAT_Cycles,Total_Cycles");
        $display("Workload           Accesses  Hits Misses  Hit_Pct  Miss_Pct  Penalty   AMAT  Cycles");

        rst = 1'b1; req = 1'b0; we = 1'b0; addr = 32'h0; wdata = 32'h0;
        total_errors = 0;

        // 1. Sequential streaming: write a 128-word buffer, then read it back
        start_workload;
        for (i = 0; i < N/2; i = i + 1) access(1'b1, i * 4, 32'hB000_0000 + i);
        for (i = 0; i < N/2; i = i + 1) access(1'b0, i * 4, 32'h0);
        finish_workload("Sequential_RW");

        // 2. Stride 16 bytes: one word per line, two passes over all 256 lines
        //    (N accesses per pass)
        start_workload;
        for (i = 0; i < 2*N; i = i + 1) access(1'b0, (i % N) * 16, 32'h0);
        finish_workload("Stride16_TwoPass");

        // 3. Stride 4096 bytes: four tags fight over index 0, every other write
        start_workload;
        for (i = 0; i < N; i = i + 1)
            access(i[0], (i % 4) * 4096, 32'hC000_0000 + i);
        finish_workload("Conflict_Stride4K");

        // 4. Pseudo-random mix: 8 KB working set, about 30% writes, fixed seed
        start_workload;
        seed = 32'h2026;
        for (i = 0; i < N; i = i + 1) begin
            r = $random(seed);
            access((r[31:16] % 10) < 3, {19'b0, r[12:2], 2'b00}, $random(seed));
        end
        finish_workload("Random_8KB");

        $fclose(csv);
        $display("Data mismatches: %0d", total_errors);
        $finish;
    end

endmodule
