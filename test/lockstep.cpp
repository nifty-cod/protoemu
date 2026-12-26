#include <cstdio>
#include <cstdint>
#include <cstring>
#include <vector>
#include <fstream>
#include "Vengine.h"
#include "verilated.h"
#include "../model/pe_model.hpp"

#define MAX_CYCLES 100000
#define VERBOSE_FAIL true

bool run_lockstep(const char* test_name, const char* firmware_path, uint64_t max_cycles = MAX_CYCLES) {
    printf("\n=== Lockstep Test: %s ===\n", test_name);
    
    Verilated::traceEverOn(true);
    Vengine* top = new Vengine;
    PEModel model;
    
    std::vector<uint16_t> program;
    std::ifstream file(firmware_path, std::ios::binary | std::ios::ate);
    if (file.is_open()) {
        std::streamsize size = file.tellg();
        file.seekg(0, std::ios::beg);
        program.resize(size / 2);
        file.read(reinterpret_cast<char*>(program.data()), size);
        printf("  Loaded %zu instructions\n", program.size());
    } else {
        printf("  FAIL: Could not open %s\n", firmware_path);
        delete top;
        return false;
    }
    
    model.load_program(program.data(), program.size());
    
    // Reset Sequence
    top->clk = 0;
    top->rst_n = 0;
    top->ena = 0;
    top->cmd_valid = 0;
    top->cmd_is_addr = 0;
    top->cmd_data = 0;
    top->ui_in = 0;
    top->eval();
    
    top->clk = 1;
    top->eval();
    top->clk = 0;
    top->eval();
    
    top->rst_n = 1;
    top->ena = 1;
    top->eval();

    // Load Program - Two-phase protocol
    for (size_t i = 0; i < program.size(); i++) {
        // Phase 1: Set address
        top->cmd_valid = 1;
        top->cmd_is_addr = 1;
        top->cmd_data = i;
        top->clk = 0;
        top->eval();
        top->clk = 1;
        top->eval();
        top->clk = 0;
        top->eval();
        
        // Phase 2: Write data
        top->cmd_is_addr = 0;
        top->cmd_data = program[i];
        top->clk = 1;
        top->eval();
        top->clk = 0;
        top->eval();
    }
    
    // End loading
    top->cmd_valid = 0;
    top->cmd_is_addr = 0;
    
    // Multiple settling cycles to ensure imem writes propagate
    for (int i = 0; i < 20; i++) {
        top->clk = 1;
        top->eval();
        top->clk = 0;
        top->eval();
    }
    
    // Lockstep Execution
    bool pass = true;
    uint64_t cycle = 0;
    
    while (cycle < max_cycles) {
        // Clock RTL: posedge (executes instruction)
        top->clk = 1;
        top->eval();
        
        // Clock RTL: negedge (outputs propagate)
        top->clk = 0;
        top->eval();
        
        // Read RTL outputs
        uint8_t r_uo = top->uo_out;
        uint8_t r_uio_out = top->uio_out;
        uint8_t r_uio_oe = top->uio_oe;
        
        // Step model
        model.step();
        uint8_t m_uo = model.get_uo_out();
        uint8_t m_uio_out = model.get_uio_out();
        uint8_t m_uio_oe = model.get_uio_oe();
        
        // Compare
        if (m_uo != r_uo || m_uio_out != r_uio_out || m_uio_oe != r_uio_oe) {
            if (VERBOSE_FAIL) {
                printf("  FAIL at cycle %lu:\n", cycle);
                printf("    Model: uo=0x%02X, uio_out=0x%01X, uio_oe=0x%01X\n", m_uo, m_uio_out, m_uio_oe);
                printf("    RTL:   uo=0x%02X, uio_out=0x%01X, uio_oe=0x%01X\n", r_uo, r_uio_out, r_uio_oe);
                printf("    DEBUG: model pc=%d, ir=0x%04X\n", model.get_pc(), model.get_ir());
            }
            pass = false;
            break;
        }
        
        cycle++;
    }
    
    if (pass) printf("  PASS (%lu cycles)\n", cycle);
    delete top;
    return pass;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    int total = 0, passed = 0;
    
    struct Test { const char* name; const char* bin; };
    Test tests[] = {
        {"UART TX", "firmware/uart_tx.bin"},
        {"SPI Master", "firmware/spi_master.bin"},
        {"I2C Master", "firmware/i2c_master.bin"},
        {"Trigger Response", "firmware/trigger_response.bin"},
        {"Halt", "firmware/halt.bin"}
    };
    
    for (const auto& t : tests) {
        total++;
        if (run_lockstep(t.name, t.bin)) passed++;
    }
    
    printf("\n=============================\nResults: %d/%d Tests Passed\n=============================\n", passed, total);
    return (passed == total) ? 0 : 1;
}
