#ifndef PE_MODEL_HPP
#define PE_MODEL_HPP

#include <cstdint>

// Cycle-exact golden model for ProtoEmu engine.
// Must match src/engine.v behavior precisely for lockstep verification.
class PEModel {
public:
    PEModel();
    void reset();
    void load_program(const uint16_t* program, int size_in_words);

    // Advance one cycle. Returns the executed instruction (or 0 if stalled/stopped).
    void step();

    // Output getters for lockstep comparison
    uint8_t  get_uo_out() const { return uo_out_; }  // Current value, not delayed
    uint8_t  get_uio_out() const { return x_reg_ & 0xF; }
    uint8_t  get_uio_oe() const { return 0xF; }

    // Debug
    uint8_t  get_pc() const { return pc_; }
    uint16_t get_ir() const { return ir_; }

    // Host interface simulation
    void host_write_imem(uint8_t addr, uint16_t data);
    void host_write_rx(uint8_t data);
    bool host_read_tx(uint8_t& data);

private:
    void execute_instruction();
    void handle_stall();

    // Instruction memory
    uint16_t imem_[64];

    // State
    uint16_t ir_;
    uint8_t  pc_;
    uint8_t  x_reg_;
    uint8_t  p_reg_;
    uint8_t  m_reg_;
    uint8_t  uo_out_;

    // Stall state
    bool     stalled_;
    uint8_t  stall_reason_;  // 0=DLY, 1=WAIT, 2=PULL, 3=MATCH, 4=HALT, 5=GLITCH
    uint16_t wait_cnt_;
    uint8_t  wait_mode_;
    uint8_t  wait_pin_;
    uint8_t  glitch_pin_;
    uint8_t  glitch_cnt_;

    // Input edge detection
    uint8_t  ui_in_;
    uint8_t  ui_prev_;

    // Mailboxes
    uint8_t  rx_data_;
    bool     rx_valid_;
    uint8_t  tx_data_;
    bool     tx_valid_;
};

#endif // PE_MODEL_HPP
