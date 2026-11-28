GHDL      = ghdl
SYNCE_DIR = src/SyncE
SYNCE_TB  = tests/SyncE

COMMON = $(SYNCE_DIR)/resetSync.vhd

SYNCE = $(addprefix $(SYNCE_DIR)/,\
            pfd.vhd \
            microPll.vhd \
            ddmtd.vhd \
            mainPll.vhd)

ifdef REAL
	MODE = real
	DCO  = $(SYNCE_DIR)/ringDCO.vhd
else
	MODE = fast
	DCO  = $(SYNCE_DIR)/ringDCO.vhd \
		   $(SYNCE_TB)/ringDCO_fast.vhd
endif

BUILD = build/$(MODE)
FLAGS = --std=08 --workdir=$(BUILD)

.PHONY: compile clean

compile:
	mkdir -p $(BUILD)
	$(GHDL) -a $(FLAGS) $(COMMON) $(DCO) $(SYNCE)

run-%: compile
	$(GHDL) -a $(FLAGS) $(SYNCE_TB)/$*.vhd
	$(GHDL) -e $(FLAGS) $*
	$(GHDL) -r $(FLAGS) $* --wave=$(BUILD)/$*.ghw

wave-%: run-%
	gtkwave $(BUILD)/$*.ghw &

clean:
	rm -rf build
