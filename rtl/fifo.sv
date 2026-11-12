module fifo #(
    parameter WIDTH = 2
)(
    input   logic       clk,
    input   logic       reset,
    input   logic       push,
    input   logic       pop,
    input   logic [7:0] wdata,
    output  logic [7:0] rdata,
    output  logic       full,
    output  logic       empty
);
    wire logic [WIDTH-1:0] w_wptr, w_rptr;

register_file #(
    .WIDTH(WIDTH)
    ) U_REG_FILE(
    .clk    (clk),
    .waddr  (w_wptr),
    .raddr  (w_rptr),
    .wdata  (wdata),
    .we     ((~full & push)),
    .rdata  (rdata)
    );

control_unit #(
    .WIDTH(WIDTH)
    ) U_CONTROL_UNIT(
    .clk    (clk),
    .rst_n  (reset),
    .push   (push),
    .pop    (pop),
    .wptr   (w_wptr),
    .rptr   (w_rptr),
    .full   (full),
    .empty  (empty)
    );
endmodule

module register_file #(
    parameter WIDTH = 2
    ) (
    input   logic   clk,
    input   logic   [WIDTH-1:0] waddr,
    input   logic   [WIDTH-1:0] raddr,
    input   logic   [7:0]       wdata,
    input   logic               we,
    output  logic   [7:0]       rdata
    );
    localparam DEPTH = 2**WIDTH;
    logic [7:0] register_file[0:DEPTH-1];

    always_ff @(posedge clk) begin
        if(we) begin
            register_file[waddr] <= wdata;
        end
    end

    // rdata : CL output
    assign rdata = register_file[raddr];
endmodule



module control_unit #(
    parameter WIDTH = 2
    ) (
    input   logic             clk,
    input   logic             rst_n,
    input   logic             push,
    input   logic             pop,
    output  logic [WIDTH-1:0] wptr,
    output  logic [WIDTH-1:0] rptr,
    output  logic             full,
    output  logic             empty
    );

    logic [WIDTH-1:0] wptr_reg, wptr_next;
    logic [WIDTH-1:0] rptr_reg, rptr_next;
    logic full_reg, full_next;
    logic empty_reg, empty_next;

    assign wptr     = wptr_reg;
    assign rptr     = rptr_reg;
    assign full     = full_reg;
    assign empty    = empty_reg;

    always_ff @(posedge clk) begin
        if(!rst_n) begin
            wptr_reg    <= 0;
            rptr_reg    <= 0;
            full_reg    <= 0;
            empty_reg   <= 1;
        end else begin
            wptr_reg    <= wptr_next;
            rptr_reg    <= rptr_next;
            full_reg    <= full_next;
            empty_reg   <= empty_next;
        end
    end

    always_comb begin
        wptr_next   = wptr_reg;
        rptr_next   = rptr_reg;
        full_next   = full_reg;
        empty_next  = empty_reg;
        case ({
            push, pop
        })
            2'b00: begin
                // init
            end
            2'b01: begin
                // pop only
                if(!empty_reg) begin
                    rptr_next = rptr_reg + 1;
                    full_next = 1'b0;
                    if(wptr_reg == rptr_next) empty_next = 1'b1;
                end
            end
            2'b10: begin
                // push only
                if(!full_reg) begin
                    wptr_next = wptr_reg +1;
                    empty_next = 1'b0;
                    if(wptr_next == rptr_reg) full_next = 1'b1;
                end
            end
            2'b11: begin
                // push_pop
                if(full_reg) begin
                    rptr_next = rptr_reg + 1;
                    full_next = 1'b0;
                end else if(empty_reg) begin
                    wptr_next = wptr_reg + 1;
                    empty_next = 1'b0;
                end else begin
                    wptr_next = wptr_reg + 1;
                    rptr_next = rptr_reg + 1;
                end
            end
        endcase
    end
endmodule
