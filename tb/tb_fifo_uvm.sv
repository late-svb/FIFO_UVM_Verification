`include "uvm_macros.svh"
import uvm_pkg::*;


// interface
interface fifo_if (input logic clk);
    logic       reset;
    logic       push;
    logic       pop;
    logic [7:0] wdata;
    logic [7:0] rdata;
    logic       full;
    logic       empty;
endinterface


// seq item
class fifo_seq_item extends uvm_sequence_item;
         logic       reset;
    rand logic       push;
    rand logic       pop;
    rand logic [7:0] wdata;
         logic [7:0] rdata;
         logic       full;
         logic       empty;

    constraint c_op { push dist{0:=2, 1:=8};
                      pop  dist{0:=5, 1:=5};
                    }

    `uvm_object_utils_begin(fifo_seq_item)
        `uvm_field_int(reset,UVM_DEFAULT)
        `uvm_field_int(push,UVM_DEFAULT)
        `uvm_field_int(pop,UVM_DEFAULT)
        `uvm_field_int(wdata,UVM_DEFAULT)
        `uvm_field_int(rdata,UVM_DEFAULT)
        `uvm_field_int(full,UVM_DEFAULT)
        `uvm_field_int(empty,UVM_DEFAULT)
    `uvm_object_utils_end


    function new(string name = "fifo_seq_item");
        super.new(name);
    endfunction

    function string c2string(string name);
        return $sformatf("[%s] reset = %d, push = %d, pop = %d, wdata = %d, rdata = %d", 
                        name, reset, push, pop, wdata, rdata);
    endfunction
endclass


// sequence
class fifo_sequence extends uvm_sequence #(fifo_seq_item);
    `uvm_object_utils(fifo_sequence)

    function new(string name = "fifo_seq");
        super.new(name);
    endfunction

    virtual task body();
        fifo_seq_item f_item;

        repeat (4000) begin

            f_item = fifo_seq_item::type_id::create("fifo_seq_item");

            start_item(f_item);
                if (!f_item.randomize())
                    `uvm_fatal("fifo_seq", "randomize fail");
            finish_item(f_item);
        end

            //`uvm_info("fifo_seq", f_item.c2string("SEQ"), UVM_HIGH);

    endtask

endclass


// driver
class fifo_driver extends uvm_driver #(fifo_seq_item);
    `uvm_component_utils(fifo_driver)

    virtual fifo_if f_if;
    fifo_seq_item f_item;

    function new(string name = "fifo_drv", uvm_component c = null);
        super.new(name, c);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if( !uvm_config_db #(virtual fifo_if)::get(this, "","f_if", f_if))
            `uvm_fatal("fifo_drv", "build phase : can't access virtual interface")
    endfunction

    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);

        @(posedge f_if.reset);
        forever begin
            seq_item_port.get_next_item(f_item);

            // drive
            @(negedge f_if.clk);
            //f_if.reset <= f_item.reset;
            f_if.push  <= f_item.push;
            f_if.pop   <= f_item.pop;
            f_if.wdata <= f_item.wdata;

            seq_item_port.item_done();
        end
    endtask
endclass


// monitor
class fifo_monitor extends uvm_monitor;
    `uvm_component_utils(fifo_monitor)
    uvm_analysis_port #(fifo_seq_item) send;

    virtual fifo_if  f_if;
    fifo_seq_item    f_item;

    function new(string name = "fifo_mon", uvm_component c = null);
        super.new(name, c);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if( !uvm_config_db #(virtual fifo_if)::get(this, "","f_if", f_if))
            `uvm_fatal("fifo_mon","build_phase : can't access virtual interface");
        
        send = new("WRITE", this);
    endfunction

    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);

        forever begin
            f_item = fifo_seq_item::type_id::create("fifo_seq_item");

            @(negedge f_if.clk);
            #1;
            f_item.reset = f_if.reset;
            f_item.push  = f_if.push;
            f_item.pop   = f_if.pop;
            f_item.wdata = f_if.wdata;
            f_item.rdata = f_if.rdata;
            f_item.full  = f_if.full;
            f_item.empty = f_if.empty;

            @(posedge f_if.clk);
            send.write(f_item);
        end
    endtask
endclass


// agent
class fifo_agent extends uvm_agent;
    `uvm_component_utils(fifo_agent);

    fifo_driver                      fifo_drv;
    fifo_monitor                     fifo_mon;
    uvm_sequencer#(fifo_seq_item)    fifo_sqr;

    function new(string name = "fifo_agt", uvm_component c = null);
        super.new(name, c);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        fifo_drv = fifo_driver::type_id::create("drv", this);
        fifo_mon = fifo_monitor::type_id::create("mon", this);
        fifo_sqr = uvm_sequencer#(fifo_seq_item)::type_id::create("sqr", this);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        fifo_drv.seq_item_port.connect(fifo_sqr.seq_item_export);

    endfunction
endclass


// scoreboard
class fifo_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(fifo_scoreboard)
    uvm_analysis_imp#(fifo_seq_item, fifo_scoreboard) recv;

    int pass_cnt = 0, fail_cnt = 0;

    logic [7:0] fifo_buffer[$];
    logic [7:0] expected_data;

    function new(string name = "fifo_scb", uvm_component p = null);
        super.new(name, p);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        recv = new("READ", this);
    endfunction

    virtual function void write(fifo_seq_item f_item);
        if(!f_item.reset) begin
            fifo_buffer.delete();
        end
        else begin
            if(f_item.push && !f_item.full) begin
                fifo_buffer.push_back(f_item.wdata);
            end
            if(f_item.pop && !f_item.empty) begin
                expected_data = fifo_buffer.pop_front();
                if(f_item.rdata === expected_data) begin
                    `uvm_info("SCB", $sformatf( "Pass !! r_data = %d, w_data = %d ",f_item.rdata, expected_data), UVM_HIGH);
                    pass_cnt++;
                end else begin
                    `uvm_error("SCB", "Fail !!");
                    `uvm_info("SCB", $sformatf( "Fail !! r_data = %d, w_data = %d ",f_item.rdata, expected_data), UVM_HIGH);
                    fail_cnt++;
                end
            end
        end
    endfunction

    virtual function void report_phase(uvm_phase phase);
        super.report_phase(phase);

        `uvm_info("SCB", $sformatf("\n******************************"),UVM_NONE);
        `uvm_info("SCB", $sformatf("** pass count = %2d   **", pass_cnt), UVM_NONE);
        `uvm_info("SCB", $sformatf("** fail count = %2d   **", fail_cnt), UVM_NONE);
        `uvm_info("SCB", $sformatf("\n******************************"),UVM_NONE);
    endfunction
endclass


// coverage
class fifo_coverage extends uvm_subscriber#(fifo_seq_item);
    `uvm_component_utils(fifo_coverage)

    fifo_seq_item f_item;

    covergroup fifo_cg;
        option.per_instance = 1;

        cp_push: coverpoint f_item.push {
            bins write[] = {1};
            bins read[]  = {[0:1]};
        }
        cp_pop: coverpoint f_item.pop {
            bins write[] = {1};
            bins read[]  = {[0:1]};
        }
        cp_full: coverpoint f_item.full {
            bins range[] = {[0:1]};
        }
        cp_empty: coverpoint f_item.empty {
            bins range[] = {[0:1]};
        }
        cp_wdata: coverpoint f_item.wdata iff(f_item.push == 1) {
            bins range_0_to_255[] = {[0:255]};
        }
        cp_rdata: coverpoint f_item.rdata {
            bins range_0_to_255[] = {[0:255]};
        }
        cx_push_pop: cross cp_push, cp_pop;
        //cx_rdata_wdata: cross cp_rdata, cp_wdata;
    endgroup

    function new(string name = "fifo_cov", uvm_component c = null);
        super.new(name, c);
        fifo_cg = new();
    endfunction

    virtual function void write(fifo_seq_item t);
        f_item = t;
        fifo_cg.sample();    // sample, bins one time hit
    endfunction

    virtual function void report_phase(uvm_phase phase);
        `uvm_info("COV", $sformatf("**** Coverage Report ****"),UVM_NONE);
        `uvm_info("COV", $sformatf("** Overall      = %.1f%%   **", fifo_cg.get_coverage()), UVM_NONE);
        `uvm_info("COV", $sformatf("** push         = %.1f%%   **", fifo_cg.cp_push.get_coverage()), UVM_NONE);
        `uvm_info("COV", $sformatf("** pop          = %.1f%%   **", fifo_cg.cp_pop.get_coverage()), UVM_NONE);
        `uvm_info("COV", $sformatf("** full         = %.1f%%   **", fifo_cg.cp_full.get_coverage()), UVM_NONE);
        `uvm_info("COV", $sformatf("** empty        = %.1f%%   **", fifo_cg.cp_empty.get_coverage()), UVM_NONE);
        `uvm_info("COV", $sformatf("** wdata        = %.1f%%   **", fifo_cg.cp_wdata.get_coverage()), UVM_NONE);
        `uvm_info("COV", $sformatf("** rdata        = %.1f%%   **", fifo_cg.cp_rdata.get_coverage()), UVM_NONE);
        `uvm_info("COV", $sformatf("** push/pop     = %.2f%%   **", fifo_cg.cx_push_pop.get_coverage()), UVM_NONE);
        `uvm_info("COV", $sformatf("*************************"),UVM_NONE);
    endfunction

endclass


// environment
class fifo_environment extends uvm_env;
    `uvm_component_utils(fifo_environment)
    fifo_agent fifo_agt;
    fifo_scoreboard fifo_scb;
    fifo_coverage    fifo_cov;
    function new(string name = "fifo_env", uvm_component p = null);
        super.new(name, p);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        fifo_agt = fifo_agent::type_id::create("agt", this);
        fifo_scb = fifo_scoreboard::type_id::create("scb", this);
        fifo_cov = fifo_coverage::type_id::create("cov", this);
    endfunction 

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        fifo_agt.fifo_mon.send.connect(fifo_scb.recv);
        fifo_agt.fifo_mon.send.connect(fifo_cov.analysis_export); // monitor : caller, scoreboard, coverage : callee
    endfunction

endclass


// test
class fifo_test extends uvm_test;
    `uvm_component_utils(fifo_test);

    fifo_sequence    fifo_seq;
    fifo_environment fifo_env;

    function new(string name = "fifo_test", uvm_component c = null);
        super.new(name, c);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        fifo_seq = fifo_sequence::type_id::create("seq",this);
        fifo_env = fifo_environment::type_id::create("env",this);
    endfunction

    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);

        phase.raise_objection(this);
            fifo_seq.start(fifo_env.fifo_agt.fifo_sqr);
        phase.drop_objection(this);
    endtask
endclass


module tb_fifo_uvm();

    parameter WIDTH = 2;

    logic clk = 0;
    always #5 clk = ~clk;

    fifo_if f_if(clk);


fifo #(
    .WIDTH(WIDTH)
) dut(
    .clk    (clk),
    .reset  (f_if.reset),
    .push   (f_if.push),
    .pop    (f_if.pop),
    .wdata  (f_if.wdata),
    .rdata  (f_if.rdata),
    .full   (f_if.full),
    .empty  (f_if.empty)
);
    initial begin
        f_if.reset = 0;
        #25;
        f_if.reset = 1;
    end

    initial begin
        $fsdbDumpfile("wave.fsdb");
        $fsdbDumpvars(0, tb_fifo_uvm);
    end

    initial begin

        uvm_config_db #(virtual fifo_if)::set(null,"*","f_if",f_if);
        // run uvm for fifo_test
        run_test("fifo_test");
    end

endmodule
