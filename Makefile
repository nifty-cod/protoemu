CXX = g++
CXXFLAGS = -std=c++17 -O2 -Wall -Wextra
IVERILOG = iverilog
VVP = vvp
VERILATOR = verilator

SRC_DIR = src
MODEL_DIR = model
TEST_DIR = test
OBJ_DIR = obj_dir
FIRMWARE_DIR = firmware

# Verilog sources
CORE_SRCS = $(SRC_DIR)/engine.v $(SRC_DIR)/crc_unit.v
TB_SRCS = $(TEST_DIR)/tb_engine.v

# C++ sources for lockstep
LOCKSTEP_CPP_SRCS = $(TEST_DIR)/lockstep.cpp $(MODEL_DIR)/pe_model.cpp

all: pe_demo tb_engine lockstep

pe_demo: $(MODEL_DIR)/main.cpp $(MODEL_DIR)/pe_model.cpp $(MODEL_DIR)/pe_model.hpp
	$(CXX) $(CXXFLAGS) -o $@ $(MODEL_DIR)/main.cpp $(MODEL_DIR)/pe_model.cpp

tb_engine: $(CORE_SRCS) $(TB_SRCS)
	$(IVERILOG) -g2005 -o $@ $(CORE_SRCS) $(TB_SRCS)
	$(VVP) $@

lockstep: $(CORE_SRCS) $(LOCKSTEP_CPP_SRCS)
	$(VERILATOR) --cc --exe --build --top-module engine -Wall -Wno-fatal \
	  -CFLAGS "-std=c++17 -I$(MODEL_DIR)" \
	  $(CORE_SRCS) $(LOCKSTEP_CPP_SRCS) \
	  -o lockstep -Mdir $(OBJ_DIR)

firmware_bins:
	@for f in $(FIRMWARE_DIR)/*.pe; do \
		echo "Assembling $$f..."; \
		python3 asm/assembler.py "$$f" -o "$${f%.pe}.bin"; \
	done

clean:
	rm -rf $(OBJ_DIR) pe_demo tb_engine *.vcd lockstep

.PHONY: all clean firmware_bins
