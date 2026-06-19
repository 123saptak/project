#=============================================================================
# Makefile - build automation for the FFT research project
#=============================================================================
IVERILOG = iverilog
VVP      = vvp
SIM_OPTS = -g2012

RTL_DIR = rtl
TB_DIR  = tb
SIM_DIR = sim

COMMON_SRC = $(wildcard $(RTL_DIR)/common/*.v)
ARCH1_SRC  = $(wildcard $(RTL_DIR)/arch1_fully_pipelined/*.v)
ARCH2_SRC  = $(wildcard $(RTL_DIR)/arch2_approximate/*.v)
ARCH3_SRC  = $(wildcard $(RTL_DIR)/arch3_split_radix_exact/*.v)
ARCH4_SRC  = $(wildcard $(RTL_DIR)/arch4_split_radix_karatsuba/*.v)
ARCH5_SRC  = $(wildcard $(RTL_DIR)/arch5_radix4/*.v)
MASTER_SRC = $(wildcard $(RTL_DIR)/master/*.v)

ALL_SRC = $(COMMON_SRC) $(ARCH1_SRC) $(ARCH2_SRC) $(ARCH3_SRC) $(ARCH4_SRC) $(ARCH5_SRC) $(MASTER_SRC)

.PHONY: all sim_arch5 sim_master clean

all: sim_master

$(SIM_DIR):
	mkdir -p $(SIM_DIR)

sim_arch5: $(SIM_DIR)
	@echo "Simulating Architecture 5: Radix-4"
	$(IVERILOG) $(SIM_OPTS) -o $(SIM_DIR)/tb_arch5.vvp $(COMMON_SRC) $(ARCH5_SRC) $(TB_DIR)/tb_fft_arch5.v
	cd $(SIM_DIR) && $(VVP) tb_arch5.vvp

sim_master: $(SIM_DIR)
	@echo "Simulating master wrapper (all architectures)"
	$(IVERILOG) $(SIM_OPTS) -o $(SIM_DIR)/tb_master.vvp $(ALL_SRC) $(TB_DIR)/tb_fft_master.v
	cd $(SIM_DIR) && $(VVP) tb_master.vvp

clean:
	rm -rf $(SIM_DIR)/*.vvp $(SIM_DIR)/*.vcd
