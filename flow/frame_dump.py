# frame_dump.py -- KLayout batch: list pad instances of an SCL frame GDS (cell, transform, bbox)
# usage: klayout -b -r frame_dump.py -rd gds=<frame.gds>
import pya
ly = pya.Layout()
ly.read(gds)
top = ly.top_cell()
print("TOP", top.name, "bbox", top.bbox().to_dtype(ly.dbu))
for inst in top.each_inst():
    c = ly.cell(inst.cell_index)
    print("INST", c.name, inst.dcplx_trans, inst.dbbox())
for li in ly.layer_indexes():
    info = ly.get_info(li)
    n = top.shapes(li).size()
    if n:
        print("SHAPES", info, n)
        for i, s in enumerate(top.shapes(li).each()):
            if i < 40:
                print("   ", info, s.dbbox(), s.text_string if s.is_text() else "")
for cname in ("ASPAD00", "SPAD00", "PVDD01", "PVSS01", "IPSH00", "OTPD02", "BPT101"):
    c = ly.cell(cname)
    if c is not None:
        print("CELL", cname, c.dbbox())
