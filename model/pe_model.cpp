#include "pe_model.hpp"
#include <cstring>

PEModel::PEModel() { reset(); }

void PEModel::reset() {
    std::memset(imem_, 0, sizeof(imem_));
    ir_ = 0; pc_ = 0; x_reg_ = 0; p_reg_ = 0; m_reg_ = 0;
    uo_out_ = 0;
    stalled_ = false; stall_reason_ = 0;
    wait_cnt_ = 0; wait_mode_ = 0; wait_pin_ = 0;
    glitch_pin_ = 0; glitch_cnt_ = 0;
    ui_in_ = 0; ui_prev_ = 0;
    rx_data_ = 0; rx_valid_ = false;
    tx_data_ = 0; tx_valid_ = false;
}

void PEModel::load_program(const uint16_t* program, int size_in_words) {
    std::memset(imem_, 0, sizeof(imem_));
    int limit = size_in_words < 64 ? size_in_words : 64;
    for (int i = 0; i < limit; i++) imem_[i] = program[i];
    pc_ = 0;
}

void PEModel::host_write_imem(uint8_t addr, uint16_t data) {
    if (addr < 64) imem_[addr] = data;
}

void PEModel::host_write_rx(uint8_t data) {
    rx_data_ = data;
    rx_valid_ = true;
}

bool PEModel::host_read_tx(uint8_t& data) {
    if (tx_valid_) {
        data = tx_data_;
        tx_valid_ = false;
        return true;
    }
    return false;
}

void PEModel::step() {
    // Update edge detection
    ui_prev_ = ui_in_;

    if (stalled_) {
        handle_stall();
        return;
    }

    // Fetch
    ir_ = imem_[pc_];
    uint8_t next_pc = (pc_ + 1) & 0x3F;
    bool advance_pc = true;

    uint8_t opcode = (ir_ >> 12) & 0xF;
    uint8_t pin = (ir_ >> 7) & 0xF;

    switch (opcode) {
        case 0x0: // SET p, v
            if (pin >= 8 && pin < 16) {
                if (ir_ & 1) uo_out_ |=  (1 << (pin - 8));
                else         uo_out_ &= ~(1 << (pin - 8));
            }
            break;

        case 0x1: // OUTD p
            if (pin >= 8 && pin < 16) {
                if (x_reg_ & 1) uo_out_ |=  (1 << (pin - 8));
                else            uo_out_ &= ~(1 << (pin - 8));
            }
            x_reg_ = (x_reg_ >> 1);
            break;

        case 0x2: // IND p
            if (pin >= 16 && pin < 20) {
                uint8_t bit = (ui_in_ >> (pin - 16)) & 1;
                x_reg_ = (x_reg_ >> 1) | (bit << 7);
            } else {
                x_reg_ = (x_reg_ >> 1);
            }
            break;

        case 0x3: // WAIT p, mode
            wait_pin_ = pin - 16;
            wait_mode_ = ir_ & 0x3;
            stalled_ = true;
            stall_reason_ = 1;
            break;

        case 0x4: // DLY n
            wait_cnt_ = ir_ & 0xFFF;
            stalled_ = true;
            stall_reason_ = 0;
            break;

        case 0x5: // JMP addr
            next_pc = ir_ & 0x3F;
            break;

        case 0x6: // DJNZ addr
            {
                uint8_t old_x = x_reg_;
                x_reg_ = x_reg_ - 1;
                if (old_x != 1) next_pc = ir_ & 0x3F;
            }
            break;

        case 0x7: // JP p, v, addr
            if (pin >= 16 && pin < 20) {
                uint8_t bit = (ui_in_ >> (pin - 16)) & 1;
                if (bit == ((ir_ >> 6) & 1)) next_pc = ir_ & 0x3F;
            }
            break;

        case 0x8: // LDX imm8
            x_reg_ = ir_ & 0xFF;
            break;

        case 0x9: // LOAD P|M, imm8
            if (ir_ & 0x100) m_reg_ = ir_ & 0xFF;
            else             p_reg_ = ir_ & 0xFF;
            break;

        case 0xA: // PULL
            if (rx_valid_) {
                x_reg_ = rx_data_;
                rx_valid_ = false;
            } else {
                stalled_ = true;
                stall_reason_ = 2;
                advance_pc = false;
            }
            break;

        case 0xB: // PUSH
            tx_data_ = x_reg_;
            tx_valid_ = true;
            break;

        case 0xC: // MATCH
            if ((ui_in_ & (m_reg_ & 0xF)) == ((p_reg_ & 0xF) & (m_reg_ & 0xF))) {
                // Match found, continue
            } else {
                stalled_ = true;
                stall_reason_ = 3;
                advance_pc = false;
            }
            break;

        case 0xD: // GLITCH p, n (also CRC control)
            if ((ir_ & 0xF) == 0x0) {
                // CRC_INIT
            } else if ((ir_ & 0xF) == 0x1) {
                // CRC_UPDATE
            } else {
                if (pin >= 8 && pin < 16) {
                    glitch_pin_ = pin - 8;
                    glitch_cnt_ = (ir_ & 0xF) + 1;
                    uo_out_ |= (1 << (pin - 8));
                    stalled_ = true;
                    stall_reason_ = 5;
                }
            }
            break;

        case 0xE: // HALT
            stalled_ = true;
            stall_reason_ = 4;
            advance_pc = false;
            break;

        case 0xF: // NOP
            break;

        default:
            break;
    }

    if (advance_pc) pc_ = next_pc;
}

void PEModel::handle_stall() {
    switch (stall_reason_) {
        case 0: // DLY countdown
            if (wait_cnt_ > 0) wait_cnt_--;
            else stalled_ = false;
            break;

        case 1: // WAIT for pin condition
            {
                uint8_t bit = (ui_in_ >> wait_pin_) & 1;
                uint8_t rise = (ui_in_ & ~ui_prev_) & (1 << wait_pin_);
                uint8_t fall = (~ui_in_ & ui_prev_) & (1 << wait_pin_);
                bool condition_met = false;
                switch (wait_mode_) {
                    case 0: condition_met = !bit; break;
                    case 1: condition_met = bit; break;
                    case 2: condition_met = rise; break;
                    case 3: condition_met = fall; break;
                }
                if (condition_met) stalled_ = false;
            }
            break;

        case 2: // PULL: wait for host data
            if (rx_valid_) {
                x_reg_ = rx_data_;
                rx_valid_ = false;
                stalled_ = false;
            }
            break;

        case 3: // MATCH: wait for pattern
            if ((ui_in_ & (m_reg_ & 0xF)) == ((p_reg_ & 0xF) & (m_reg_ & 0xF))) {
                stalled_ = false;
            }
            break;

        case 4: // HALT: stay stalled
            break;

        case 5: // GLITCH countdown
            if (glitch_cnt_ > 1) {
                glitch_cnt_--;
                uo_out_ |= (1 << glitch_pin_);
            } else {
                uo_out_ &= ~(1 << glitch_pin_);
                stalled_ = false;
            }
            break;

        default:
            stalled_ = false;
            break;
    }
}
