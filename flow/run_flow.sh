#!/bin/bash
# run_flow.sh -- RTL -> GDS on SCL CP8D inside the OpenLane v1.0.2 container (openroad/yosys/klayout)
# STAGES: space-separated subset of "sim synth fp pdn place cts route sta gds drc lvs chip chipdrc chiplvs shots tapeout"
set -o pipefail
cd "$(dirname "$0")/.."
source flow/env.sh
STAGES=${STAGES:-"sim synth fp pdn place cts route sta gds drc lvs chip chipdrc chiplvs shots tapeout"}
echo "flow options: OPT=${OPT:-0} OPT_PERIOD=${OPT_PERIOD:-25} WIRE_RC=${WIRE_RC:-off} SRC_RUN=${SRC_RUN:-}"
mkdir -p $RUN_DIR/{logs,reports} $RUN_DIR/results/{synthesis,floorplan,placement,cts,routing,gds}
export PATH=/build/bin:$PATH
G=$RUN_DIR/results/gds
TOP=$DESIGN_TOP_CELL_NAME
st() { echo; echo "==================== $1 ===================="; }
fail() { echo "FLOW FAILED at $1"; exit 1; }
has() { [[ " $STAGES " == *" $1 "* ]]; }

if has sim && ! command -v iverilog >/dev/null; then st sim; echo "iverilog not in this image: RTL sim is run on the host (workflow step / run_local.sh)"; STAGES=${STAGES/sim/}; fi
if has sim; then st sim
  iverilog -g2005 -o /tmp/tb_cpu tb/tb_cpu16.v $RTL_FILES > $RUN_DIR/logs/sim.log 2>&1 && vvp /tmp/tb_cpu >> $RUN_DIR/logs/sim.log 2>&1
  tail -5 $RUN_DIR/logs/sim.log; grep -q "ALL TESTS PASSED" $RUN_DIR/logs/sim.log || fail sim
fi
has synth && { st synth; yosys -c flow/yosys.tcl > $RUN_DIR/logs/synth.log 2>&1 || { tail -40 $RUN_DIR/logs/synth.log; fail synth; }
  tail -60 $RUN_DIR/reports/synth_stat.txt; }
for s in fp:floorplan pdn:pdn place:place cts:cts route:route sta:sta; do
  k=${s%%:*}; f=${s##*:}
  has $k || continue
  st $k
  openroad -exit flow/$f.tcl > $RUN_DIR/logs/$f.log 2>&1 || { tail -60 $RUN_DIR/logs/$f.log; fail $k; }
  grep -E "rows kept|Total wire|violations|DRC|WNS|wns|tns|Placement Analysis|utilization|Error|ERROR" $RUN_DIR/logs/$f.log | tail -25
  if [ "$k" = route ] && [ "${DUMMY_M3:-0}" = 1 ]; then
    D=$RUN_DIR/results/routing/${DESIGN_NAME}_rt
    grep -vE '^TRACKS .* LAYER metal3 ;' $D.def > ${D}_clean.def
    if grep -qE 'metal3|via2|M3_M2' ${D}_clean.def; then grep -nE 'metal3|via2|M3_M2' ${D}_clean.def | head; fail rt_clean_metal3_shapes; fi
    export TECHLEF=$ORIG_TECHLEF
    openroad -exit flow/rt_clean.tcl > $RUN_DIR/logs/rt_clean.log 2>&1 || { tail -40 $RUN_DIR/logs/rt_clean.log; fail rt_clean; }
    tail -2 $RUN_DIR/logs/rt_clean.log
  fi
done
[ "${DUMMY_M3:-0}" = 1 ] && export TECHLEF=$ORIG_TECHLEF
if has sta; then cat $RUN_DIR/reports/sta_wns.rpt $RUN_DIR/reports/area.rpt; head -70 $RUN_DIR/reports/sta_setup.rpt; fi

if has gds; then st gds
  python3 $SCL_SCRIPTS/verilog2spice.py -spice $LIBDIR/cdl/core_iolib_cp8d.cdl \
     -verilog $RUN_DIR/results/routing/${DESIGN_NAME}_rt_pwr.v -output $G/$TOP.cdl \
     -pos_pwr VDD -neg_pwr GROUND -delimiter > $RUN_DIR/logs/cdl.log 2>&1 || { cat $RUN_DIR/logs/cdl.log; fail cdl; }
  klayout -b -zz -rd in_def=$RUN_DIR/results/routing/${DESIGN_NAME}_rt.def -rd out_gds=$G/$TOP.gds \
     -r $SCL_SCRIPTS/def2gds.py > $RUN_DIR/logs/gds.log 2>&1 || { cat $RUN_DIR/logs/gds.log; fail gds; }
  tail -3 $RUN_DIR/logs/gds.log; ls -l $G
fi
GDSIN=${GDSIN:-$G/$TOP.gds}
CDLIN=${CDLIN:-$G/$TOP.cdl}
if has drc; then st drc
  klayout -b -r $PDK_ROOT/$PDK/libs.tech/klayout/tech/drc/cp8d_drc.drc -rd input=$GDSIN -rd top_cell=$TOP \
     -rd report1=$RUN_DIR/reports/klayout_drc.lyrdb > $RUN_DIR/logs/drc.log 2>&1 || { tail -30 $RUN_DIR/logs/drc.log; fail drc; }
  python3 flow/drc_summary.py $RUN_DIR/reports/klayout_drc.lyrdb | tee $RUN_DIR/reports/klayout_drc_summary.txt
fi
if has lvs; then st lvs
  # the generated CDL does `.include core_iolib_cp8d.cdl` relative to itself: provide it, then remove the kit copy
  # (temp copy minus the parameterised R/C model subckts W='W' L='L' that KLayout's CDL reader rejects; unused by digital cells)
  awk 'BEGIN{IGNORECASE=1} /^\.subckt .* [WL]=/{s=1} !s{print} s&&/^\.ends/{s=0}' \
      $LIBDIR/cdl/core_iolib_cp8d.cdl > $(dirname $CDLIN)/core_iolib_cp8d.cdl
  ( cd $G && klayout -b -r $PDK_ROOT/$PDK/libs.tech/klayout/tech/lvs/lvs_os_scl_cp8d.lvs -rd input=$GDSIN -rd top_cell=$TOP \
     -rd schematic1=$CDLIN -rd target_netlist1=$G/${TOP}_extracted.cir -rd report=$RUN_DIR/reports/lvs.lvsdb ) > $RUN_DIR/logs/lvs.log 2>&1
  echo "lvs exit $?"; rm -f $(dirname $CDLIN)/core_iolib_cp8d.cdl; grep -iE "match|mismatch|congrat|error|don.t" $RUN_DIR/logs/lvs.log | tail -15
fi
if has frame; then st frame
  klayout -b -r flow/frame_dump.py -rd gds=$FRAME_GDS > $RUN_DIR/reports/frame_dump.txt 2>&1
  head -150 $RUN_DIR/reports/frame_dump.txt
fi
CH=$RUN_DIR/results/chip
CTOP=$CHIP_TOP
read OXX OYY <<< "$CHIP_OFFSET"
if has chip; then st chip
  mkdir -p $CH
  cp $PADFRAME/klayout/lvs_cdl/io_pad_cp8d.cdl $CH/ && cp $G/$TOP.cdl $CH/
  klayout -b -r flow/chip.py -rd frame_mm=$FRAME_MM -rd frame_gds=$FRAME_GDS \
     -rd pad_gds=$PADFRAME/klayout/gds/io_pad_cp8d.gds -rd pad_lef=$LIBDIR/lef/pads_cp8d.lef \
     -rd pad_cdl=$CH/io_pad_cp8d.cdl -rd core_gds=$G/$TOP.gds -rd core_def=$RUN_DIR/results/routing/${DESIGN_NAME}_rt.def \
     -rd core_cdl=$CH/$TOP.cdl -rd out_gds=$CH/$CTOP.gds -rd out_cdl=$CH/$CTOP.cdl -rd top=$CTOP -rd ox=$OXX -rd oy=$OYY \
     > $RUN_DIR/logs/chip.log 2>&1 || { tail -40 $RUN_DIR/logs/chip.log; fail chip; }
  cat $RUN_DIR/logs/chip.log | tee $RUN_DIR/reports/chip_assembly.txt; ls -l $CH
fi
if has chipdrc; then st chipdrc
  klayout -b -r $PDK_ROOT/$PDK/libs.tech/klayout/tech/drc/cp8d_drc.drc -rd input=$CH/$CTOP.gds -rd top_cell=$CTOP \
     -rd report1=$RUN_DIR/reports/chip_drc.lyrdb > $RUN_DIR/logs/chip_drc.log 2>&1 || { tail -30 $RUN_DIR/logs/chip_drc.log; fail chipdrc; }
  python3 flow/drc_summary.py $RUN_DIR/reports/chip_drc.lyrdb | tee $RUN_DIR/reports/chip_drc_summary.txt
fi
# chip_lvs <gds> <top> <cdl> <tag>: KLayout LVS of a full chip (pads + core) run inside $CH
chip_lvs() {
  # pad netlist with its W='W' resistor subckts turned into RNW/RPP.. resistor devices the deck extracts
  python3 flow/cdl_fix.py $PADFRAME/klayout/lvs_cdl/io_pad_cp8d.cdl > $CH/io_pad_cp8d.cdl 2> $RUN_DIR/logs/cdl_fix.log; cat $RUN_DIR/logs/cdl_fix.log
  # stdcell views only: drop W/L-parameterised subckts and every pad subckt that io_pad_cp8d.cdl defines (no redefinition)
  awk 'BEGIN{IGNORECASE=1} FNR==NR{ if (tolower($1)==".subckt") pad[toupper($2)]=1; next }
       tolower($1)==".subckt" && ((toupper($2) in pad) || / [WL]=/){s=1} !s{print} s&&tolower($1)==".ends"{s=0}' \
      $CH/io_pad_cp8d.cdl $LIBDIR/cdl/core_iolib_cp8d.cdl > $CH/core_iolib_cp8d.cdl
  # LVS_BLANK: pad cells compared as black boxes (pins only). IPSH00's own layout carries devices its kit CDL lacks
  # (kit defect, seen in run c5), so its internals can't match; its pin connections are still checked.
  sed "/^#=== COMPARE/i $(for c in ${LVS_BLANK-IPSH00}; do printf 'blank_circuit(\"%s\")\\n' $c; done)" \
      $PDK_ROOT/$PDK/libs.tech/klayout/tech/lvs/lvs_os_scl_cp8d.lvs > /tmp/chip_lvs.lvs
  grep -n "blank_circuit" /tmp/chip_lvs.lvs
  ( cd $CH && klayout -b -r /tmp/chip_lvs.lvs -rd input=$1 -rd top_cell=$2 \
     -rd schematic1=$3 -rd target_netlist1=$CH/${2}_extracted.cir -rd report=$RUN_DIR/reports/$4.lvsdb ) > $RUN_DIR/logs/$4.log 2>&1
  echo "$4 exit $?"; grep -iE "match|mismatch|congrat|error|don.t" $RUN_DIR/logs/$4.log | tail -20
  rm -f $CH/io_pad_cp8d.cdl $CH/core_iolib_cp8d.cdl      # kit files are never kept in run outputs
}
has chiplvs && { st chiplvs; chip_lvs $CH/$CTOP.gds $CTOP $CH/$CTOP.cdl chip_lvs; }

if has shots; then st shots
  IM=$RUN_DIR/images; mkdir -p $IM
  LYP=$(ls $PDK_ROOT/$PDK/libs.tech/klayout/tech/*.lyp 2>/dev/null | head -1)
  LEFS=$(ls $TECHLEF $LIBDIR/lef/*.lef 2>/dev/null | grep -v pads | tr '\n' ':')
  R=$RUN_DIR/results
  # DEF stages are first streamed to GDS with SCL def2gds.py (real cell layouts), then rendered like any GDS
  shot() { local in=$1
    case $in in *.def) klayout -b -zz -rd in_def=$in -rd out_gds=/tmp/shot_$2.gds -r $SCL_SCRIPTS/def2gds.py >> $RUN_DIR/logs/shots.log 2>&1; in=/tmp/shot_$2.gds;; esac
    klayout -b -r flow/shots.py -rd inp=$in -rd out=$IM/$2.png -rd lyp=$LYP -rd lefs=$LEFS -rd box=$3 >> $RUN_DIR/logs/shots.log 2>&1 && echo "image $2" || echo "image $2 FAILED"; }
  shot $R/floorplan/${DESIGN_NAME}_pdn.def 01_floorplan_pdn ""
  shot $R/placement/${DESIGN_NAME}_pl.def  02_placement ""
  shot $R/cts/${DESIGN_NAME}_cts.def       03_cts ""
  shot $R/routing/${DESIGN_NAME}_rt.def    04_routed ""
  shot $G/$TOP.gds                         05_core_gds ""
  shot $G/$TOP.gds                         06_core_gds_corner "0,0,400,400"
  if [ -f $CH/$CTOP.gds ]; then
    shot $CH/$CTOP.gds 07_chip ""
    shot $CH/$CTOP.gds 08_chip_corner_bl "0,0,900,900"
    # close-up windows follow the frame: GND strap bands from chip.py's log (5 mm: left y 3206, right y 1787)
    case $FRAME_MM in
      3) WGL="200,1700,500,1980"; WGR="2500,1000,2800,1220"; WTX=1350 ;;
      4) WGL="200,2370,500,2650"; WGR="3500,1320,3800,1600"; WTX=2050 ;;
      *) WGL="200,3070,500,3350"; WGR="4500,1650,4800,1930"; WTX=2550 ;;
    esac
    shot $CH/$CTOP.gds 09_chip_sda_pad "1350,150,1750,450"
    shot $CH/$CTOP.gds 10_chip_gnd_left "$WGL"
    shot $CH/$CTOP.gds 11_chip_gnd_right "$WGR"
    shot $CH/$CTOP.gds 12_chip_top_outputs "300,$((CHIP_DIE_UM - 450)),$WTX,$CHIP_DIE_UM"
  fi
  ls -l $IM
fi
# ---------------------------------------------------------------- tape-out package (eChipHub procedure, section 3)
# SILICON_NO=OSxxxx SN_GDS=echip-portal/<block>.gds [SN_XY=x,y] DESIGN_TAG= DESIGN_VER= TAPEOUT_DATE=ddmmyyyy
if has tapeout; then st tapeout
  SN=${SILICON_NO:-OSXXXX}; BASE=${SN}_${DESIGN_TAG:-CPU16}_${TAPEOUT_DATE:-$(date +%d%m%Y)}_${DESIGN_VER:-v1}
  TO=$RUN_DIR/tapeout; mkdir -p $TO
  klayout -b -r flow/tapeout.py -rd die_um=$CHIP_DIE_UM -rd chip_gds=$CH/$CTOP.gds -rd sn=$SN -rd sn_gds=${SN_GDS:-} -rd sn_xy=${SN_XY:-} \
     -rd kit_gds=$FRAME_GDS:$PADFRAME/klayout/gds/io_pad_cp8d.gds \
     -rd out_gds=$TO/$BASE.gds > $TO/${BASE}_assembly.txt 2>&1; rc=$?
  cat $TO/${BASE}_assembly.txt; [ $rc = 0 ] || [ "${TAPEOUT_FORCE:-0}" = 1 ] || fail tapeout
  DECK=$PDK_ROOT/$PDK/libs.tech/klayout/tech/drc/cp8d_drc.drc
  klayout -b -r $DECK -rd input=$TO/$BASE.gds -rd top_cell=$SN -rd report1=$TO/${BASE}_drc.lyrdb > $RUN_DIR/logs/tapeout_drc.log 2>&1 || fail tapeout_drc
  {
    echo "DRC REPORT -- $BASE.gds"
    echo "top cell     : $SN"
    echo "rule deck    : SCL CP8D KLayout DRC deck cp8d_drc.drc (SCL_0.8-um-PDK, digital_cp8d open_pdks)"
    echo "deck md5     : $(md5sum $DECK | cut -d' ' -f1)"
    echo "tool         : $(klayout -v 2>/dev/null)"
    echo "run (UTC)    : $(date -u '+%Y-%m-%d %H:%M')"
    echo "gds md5      : $(md5sum $TO/$BASE.gds | cut -d' ' -f1)"
    echo; echo "---- layout checks (flow/tapeout.py) ----"
    grep -E "final bbox|grid check|SCL-supplied|created by|BBOX_OK|SILICON_NO_BLOCK" $TO/${BASE}_assembly.txt
    echo
    python3 flow/drc_summary.py $TO/${BASE}_drc.lyrdb
    echo
    echo "---- DRC run log ----"
    cat $RUN_DIR/logs/tapeout_drc.log
  } > $TO/${BASE}_drc.txt
  sed -n 1,12p $TO/${BASE}_drc.txt
  sed "s/^\.SUBCKT $CTOP /.SUBCKT $SN /;s/^\.ENDS $CTOP/.ENDS $SN/" $CH/$CTOP.cdl > $CH/$SN.cdl
  chip_lvs $TO/$BASE.gds $SN $CH/$SN.cdl tapeout_lvs
  grep -q "Netlists match" $RUN_DIR/logs/tapeout_lvs.log && cp $RUN_DIR/logs/tapeout_lvs.log $TO/${BASE}_lvs.log
  ( cd $TO && md5sum $BASE.gds > ${BASE}_md5.txt && cat ${BASE}_md5.txt )
  LYP=$(ls $PDK_ROOT/$PDK/libs.tech/klayout/tech/*.lyp 2>/dev/null | head -1); mkdir -p $RUN_DIR/images
  klayout -b -r flow/shots.py -rd inp=$TO/$BASE.gds -rd out=$RUN_DIR/images/13_tapeout_full.png -rd lyp=$LYP -rd lefs= -rd box= >> $RUN_DIR/logs/shots.log 2>&1 && echo "image 13" || echo "image 13 FAILED"
  BB=$(grep -o "SNBOX [-0-9.,]*" $TO/${BASE}_assembly.txt | cut -d" " -f2)
  [ -n "$BB" ] && { klayout -b -r flow/shots.py -rd inp=$TO/$BASE.gds -rd out=$RUN_DIR/images/14_silicon_no_block.png -rd lyp=$LYP -rd lefs= -rd box=$BB >> $RUN_DIR/logs/shots.log 2>&1 && echo "image 14" || echo "image 14 FAILED"; }
  cp $RUN_DIR/images/13_tapeout_full.png $TO/${BASE}_layout.png 2>/dev/null
  python3 flow/pack.py "$TO/${BASE}_design_files.zip" "$RUN_DIR"
  ls -l $TO
fi
# ---------------------------------------------------------------- extra signoff checks (2026-12-22)
# equiv: RTL <-> routed netlist (yosys) | stacorners: min/typ/max liberty STA | power: power + PDNSim IR drop
# antenna: ratio-ladder estimate (no SCL limits exist) | maxwidth: CP8D rule 10.5.1 (25 um), not in SCL's deck
# gls (gate-level simulation) needs iverilog -> it is a workflow host step, not a stage here.
FINAL_GDS=$(ls $RUN_DIR/tapeout/*.gds 2>/dev/null | head -1); FINAL_TOP=${SILICON_NO:-OSXXXX}
[ -n "$FINAL_GDS" ] || { FINAL_GDS=$CH/$CTOP.gds; FINAL_TOP=$CTOP; }
if has equiv; then st equiv
  yosys -c flow/equiv.tcl > $RUN_DIR/logs/equiv.log 2>&1; echo "equiv exit $?"
  tail -4 $RUN_DIR/reports/equiv_status.txt 2>/dev/null; grep -E "BMC RESULT|INDUCTION RESULT|ERROR" $RUN_DIR/logs/equiv.log | tail -6
fi
if has stacorners; then st stacorners
  openroad -exit flow/sta_corners.tcl > $RUN_DIR/logs/sta_corners.log 2>&1 || { tail -40 $RUN_DIR/logs/sta_corners.log; fail stacorners; }
  cat $RUN_DIR/reports/sta_corners.txt
  for c in min typ max; do echo "-- $c setup: $(grep -m1 -E 'slack' $RUN_DIR/reports/sta_setup_$c.rpt)  hold: $(grep -m1 -E 'slack' $RUN_DIR/reports/sta_hold_$c.rpt)"; done
  grep -iE "violat|slew|cap" $RUN_DIR/reports/sta_corners_drv.rpt | head -10; grep -iE "error|sdf \(" $RUN_DIR/logs/sta_corners.log | head
fi
if has stawire; then st stawire
  openroad -exit flow/sta_wire.tcl > $RUN_DIR/logs/sta_wire.log 2>&1 || { tail -40 $RUN_DIR/logs/sta_wire.log; fail stawire; }
  cat $RUN_DIR/reports/sta_wire.txt
fi
if has power; then st power
  openroad -exit flow/power.tcl > $RUN_DIR/logs/power.log 2>&1; echo "power exit $?"
  cat $RUN_DIR/reports/power.rpt
  grep -iE "IR drop|worst|average|PSM|PDNSIM|error" $RUN_DIR/logs/power.log | tail -25
fi
if has antenna; then st antenna
  klayout -b -r flow/antenna.drc -rd input=$FINAL_GDS -rd top_cell=$FINAL_TOP -rd report=$RUN_DIR/reports/antenna.lyrdb \
     > $RUN_DIR/logs/antenna.log 2>&1 || { tail -30 $RUN_DIR/logs/antenna.log; fail antenna; }
  python3 flow/drc_summary.py $RUN_DIR/reports/antenna.lyrdb | tee $RUN_DIR/reports/antenna_summary.txt
fi
if has maxwidth; then st maxwidth
  klayout -b -r flow/maxwidth.py -rd gds=$FINAL_GDS -rd top=$FINAL_TOP -rd out=$RUN_DIR/reports/maxwidth.txt \
     -rd kit_gds=$FRAME_GDS:$PADFRAME/klayout/gds/io_pad_cp8d.gds:${SN_GDS:-} \
     > $RUN_DIR/logs/maxwidth.log 2>&1 || { tail -30 $RUN_DIR/logs/maxwidth.log; fail maxwidth; }
  cat $RUN_DIR/reports/maxwidth.txt
fi
if has gdscmp; then st gdscmp
  for s in submission/*/*.gds; do
    klayout -b -r flow/gdscmp.py -rd a=$FINAL_GDS -rd b=$s > $RUN_DIR/reports/gdscmp.txt 2>&1; echo "gdscmp exit $?"; tail -3 $RUN_DIR/reports/gdscmp.txt
  done
fi
echo "FLOW DONE"
