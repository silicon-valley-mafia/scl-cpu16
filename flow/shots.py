# shots.py -- render one layout picture (PNG) in KLayout batch mode
# klayout -b -r flow/shots.py -rd inp=<gds|def> -rd out=<png> [-rd lyp=] [-rd lefs=a.lef:b.lef] [-rd box=x0,y0,x1,y1]
#         [-rd hide=a/b,c/d] [-rd title=]
import pya, os
g = globals()
inp, out = g["inp"], g["out"]
lyp = g.get("lyp", "") or ""
lefs = [f for f in (g.get("lefs", "") or "").split(":") if f]
box = g.get("box", "") or ""
W = int(g.get("w", "") or 1800)

v = pya.LayoutView()
opt = pya.LoadLayoutOptions()
if inp.lower().endswith(".def"):
    c = opt.lefdef_config
    c.lef_files = lefs
    c.read_lef_with_def = False
    c.produce_cell_outlines = True
    opt.lefdef_config = c
v.load_layout(inp, opt, True)
if lyp and os.path.exists(lyp):
    v.load_layer_props(lyp)
v.max_hier()
v.set_config("background-color", "#ffffff")
v.set_config("grid-visible", "false")
v.set_config("text-visible", "false")
if box:
    x0, y0, x1, y1 = map(float, box.split(","))
    v.zoom_box(pya.DBox(x0, y0, x1, y1))
else:
    v.zoom_fit()
v.save_image(out, W, W)
print("wrote", out)
