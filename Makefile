GHDL      = ghdl
SYNCE_DIR = src/SyncE
SYNCE_TB  = tests/SyncE

COMMON = $(SYNCE_DIR)/resetSync.vhd

SYNCE = $(addprefix $(SYNCE_DIR)/,\
            freqCount.vhd \
            pfd.vhd \
            microPll.vhd \
            ddmtd.vhd \
            mainPll.vhd \
            syncE.vhd)

ifdef REAL
	MODE = real
	DCO  = $(SYNCE_DIR)/ringDCO.vhd
else
	MODE = fast
	DCO  = $(SYNCE_DIR)/ringDCO.vhd \
		   $(SYNCE_TB)/ringDCO_fast.vhd
endif

BUILD = build/$(MODE)

QUARTUS_STA ?= /mnt/c/altera_lite/25.1std/quartus/bin64/quartus_sta.exe
QUARTUS_SH  ?= /mnt/c/altera_lite/25.1std/quartus/bin64/quartus_sh.exe
QUARTUS_PRJ  = $(SYNCE_DIR)
PROBE_PRJ    = src/Probe
FLAGS = --std=08 --workdir=$(BUILD)

.PHONY: compile clean tune range_test ring_delay carry_probe carry_delay carry_ring

compile:
	mkdir -p $(BUILD)
	$(GHDL) -a $(FLAGS) $(COMMON) $(DCO) $(SYNCE)

run-%: compile
	$(GHDL) -a $(FLAGS) $(SYNCE_TB)/$*.vhd
	$(GHDL) -e $(FLAGS) $*
	$(GHDL) -r $(FLAGS) $* --wave=$(BUILD)/$*.ghw

tune:
	$(MAKE) --no-print-directory compile
	$(MAKE) --no-print-directory REAL=1 compile
	$(GHDL) -a --std=08 --workdir=build/fast $(SYNCE_TB)/tune_tb.vhd
	$(GHDL) -e --std=08 --workdir=build/fast tune_tb
	$(GHDL) -a --std=08 --workdir=build/real $(SYNCE_TB)/tune_tb.vhd
	$(GHDL) -e --std=08 --workdir=build/real tune_tb
	python3 -B $(SYNCE_TB)/tune.py --workdir build/fast --confirm-workdir build/real $(ARGS)

range_test: compile
	$(GHDL) -a $(FLAGS) $(SYNCE_TB)/tune_tb.vhd
	$(GHDL) -e $(FLAGS) tune_tb
	python3 -B $(SYNCE_TB)/range_test.py --workdir $(BUILD) $(ARGS)

ring_delay:
	python3 -B $(SYNCE_TB)/ring_delay.py --sta $(QUARTUS_STA) --project $(QUARTUS_PRJ) $(ARGS)

carry_probe:
	python3 -B $(SYNCE_TB)/carry_delay.py --sh $(QUARTUS_SH) --sta $(QUARTUS_STA) --project $(PROBE_PRJ) --build $(ARGS)

carry_delay:
	python3 -B $(SYNCE_TB)/carry_delay.py --sh $(QUARTUS_SH) --sta $(QUARTUS_STA) --project $(PROBE_PRJ) $(ARGS)

carry_ring:
	python3 -B $(SYNCE_TB)/carry_ring.py --sh $(QUARTUS_SH) --sta $(QUARTUS_STA) --project $(PROBE_PRJ) --build $(ARGS)

wave-%: run-%
	gtkwave $(BUILD)/$*.ghw &

clean:
	rm -rf build
