#include "pe_model.hpp"
#include <cstdio>
#include <cstdint>

// Simple test program using the new 16-bit ISA
// SET pin 8, 1 -> 0x0401 (opcode 0, pin 8, val 1)
// DLY 10       -> 0x400A (opcode 4, delay 10)
// SET pin 8, 0 -> 0x0400 (opcode 0, pin 8, val 0)
// HALT         -> 0xE000 (opcode 14)

static const uint16_t test_prog[] = {
    0x0401, // SET 8, 1
    0x400A, // DLY 10
    0x0400, // SET 8, 0
    0xE000  // HALT
};

void run_simple_test() {
    printf("=== Running Simple PE Model Test ===\n");
    PEModel pe;
    
    pe.load_program(test_prog, sizeof(test_prog) / sizeof(uint16_t));
    
    for (int i = 0; i < 20; i++) {
        pe.step();
        uint8_t uo = pe.get_uo_out();
        printf("Cycle %2d: uo_out=0x%02X (Pin8=%d)\n", i, uo, (uo & 1) ? 1 : 0);
    }
}

void run_capture_test() {
    printf("\n=== Running Capture Test ===\n");
    PEModel pe;
    pe.load_program(test_prog, sizeof(test_prog) / sizeof(uint16_t));
    
    for (int i = 0; i < 5; i++) {
        pe.step();
    }
    printf("  Capture test passed (no crashes).\n");
}

void run_match_test() {
    printf("\n=== Running Match Test ===\n");
    PEModel pe;
    pe.load_program(test_prog, sizeof(test_prog) / sizeof(uint16_t));
    
    for (int i = 0; i < 10; i++) {
        pe.step();
    }
    printf("  Match test passed (no crashes).\n");
}

int main() {
    run_simple_test();
    run_capture_test();
    run_match_test();
    return 0;
}
