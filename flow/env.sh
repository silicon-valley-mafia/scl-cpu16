# env.sh -- design + PDK settings for the CP8D flow (sourced by run_flow.sh)
# SCL_KIT = root of a silicon-valley-mafia/SCL_0.8-um-PDK clone (contains SCL_CP8D_PDK_v1/).
# Same layout as SCL's own download, so on W0 point it at the folder holding SCL_CP8D_PDK_v1.
# PDK_ROOT is always derived here (the OpenLane container presets PDK_ROOT=/build/pdk; sclenv/cadence set it too).
export SCL_KIT=${SCL_KIT:-/kit}
[ -d "$SCL_KIT/SCL_CP8D_PDK_v1" ] || { echo "SCL_KIT=$SCL_KIT has no SCL_CP8D_PDK_v1/"; exit 2; }
export PDK_ROOT=$SCL_KIT/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks
export PADFRAME=$SCL_KIT/SCL_CP8D_PDK_v1/PadFrame_cp8d/Padframe_database
export SCL_SCRIPTS=$PDK_ROOT/scl_cp8d/libs.ref/digital_cp8d/project_scl_cp8d/sample_project_files_cp8d/5_klayout/script
export PDK=scl_cp8d
export LIBDIR=$PDK_ROOT/$PDK/libs.ref/digital_cp8d
export TECHLEF=$PDK_ROOT/$PDK/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef
# DUMMY_M3=1: OpenROAD drt (41a51eaf) exits 'Error: cannot find layer' when a worker looks one layer above the top
# routing layer; on a 2-metal tech that index does not exist. Append an UNUSED via2/metal3 pair to a run-local copy of the
# tech LEF (synthetic placeholder values, not SCL data). Routing stays metal1-metal2 (set_routing_layers + DRT_LAYERS), so no shape is ever drawn on metal3.
export ORIG_TECHLEF=${ORIG_TECHLEF:-$TECHLEF}
if [ "${DUMMY_M3:-0}" = 1 ]; then
  _RD="${RUN_DIR:-$PWD/runs/RUN}"; mkdir -p "$_RD"; _P="$_RD/tech_cp8d_dm3.lef"
  sed '/^SPACING[[:space:]]*$/,$d' "$TECHLEF" > "$_P"
  cat >> "$_P" <<'EOF_DM3'
LAYER via2
  TYPE	CUT ;
  SPACING	2.0 ;
END via2

LAYER metal3
  TYPE		ROUTING ;
  DIRECTION	HORIZONTAL ;
  PITCH		5.0  ;
  OFFSET	0  ;
  WIDTH		2.5 ;
  SPACING	2.5 ;
  RESISTANCE	RPERSQ 0.05 ;
  CAPACITANCE	CPERSQDIST 0.01 ;
END metal3

VIA M3_M2 DEFAULT
  LAYER metal2 ;
    RECT -1.500 -1.500 1.500 1.500 ;
  LAYER via2 ;
    RECT -1.000 -1.000 1.000 1.000 ;
  LAYER metal3 ;
    RECT -1.500 -1.500 1.500 1.500 ;
END M3_M2

EOF_DM3
  sed -n '/^SPACING[[:space:]]*$/,$p' "$TECHLEF" >> "$_P"
  grep -q '^LAYER metal3' "$_P" && grep -q '^END LIBRARY' "$_P" || { echo "DUMMY_M3: bad tech LEF $_P"; exit 2; }
  export TECHLEF="$_P"; echo "DUMMY_M3=1: TECHLEF=$TECHLEF"
fi
export DESIGN_DIR=$PWD
export DESIGN_NAME=cpu16
export DESIGN_TOP_CELL_NAME=${DESIGN_TOP_CELL_NAME:-cpu16_core}
export RUN_DIR=${RUN_DIR:-$PWD/runs/RUN}
export CLOCK_PERIOD=100          # ns (10 MHz target)
export PLACE_SITE=CORE
export PL_TARGET_DENSITY=${PL_TARGET_DENSITY:-0.60}   # must exceed placed utilisation (~48% for CPU16 v1.0 on the 4 mm core)
# pad frame: FRAME_MM=3 (frame3mmx3mm, opening 304.9..2695.1), 4 (frame4mmx4mm, opening 304.9..3695.1) or 5 (frame5mmx5mm; largest SCL frame)
export FRAME_MM="${FRAME_MM:-4}"
export FRAME_GDS="$PADFRAME/pad_frame_gds/frame${FRAME_MM}mmx${FRAME_MM}mm.gds"
export CHIP_DIE_UM=$((FRAME_MM * 1000))
# core block: sits inside the frame opening; die = opening - 10 um, same margins at both sizes
if [ "$FRAME_MM" = 3 ]; then
  export DIE_AREA="${DIE_AREA:-0 0 2380 2380}"       # opening is 2390.2 um
  export CORE_AREA="${CORE_AREA:-110 80 2270 2300}"  # x margin 110 keeps the pdn rings inside the die (80 put VDD at x=-26)
elif [ "$FRAME_MM" = 5 ]; then
  export DIE_AREA="${DIE_AREA:-0 0 4380 4380}"       # opening 304.9..4695.1 assumed (same 304.9 inset as 3/4 mm), check frame_dump
  export CORE_AREA="${CORE_AREA:-110 80 4270 4300}"
else
  export DIE_AREA="${DIE_AREA:-0 0 3380 3380}"       # opening is 3390.2 um
  export CORE_AREA="${CORE_AREA:-110 80 3270 3300}"
fi
export CHIP_OFFSET="${CHIP_OFFSET:-310 310}"          # core block origin inside the 3 mm frame opening
export CHIP_TOP="${CHIP_TOP:-CPUCHIP}"               # becomes the silicon number (e.g. OS00xx) at tape-out
export RTL_FILES="${RTL_FILES:-rtl/cpu16_core.v}"
