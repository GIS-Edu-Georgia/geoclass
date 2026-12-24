#!/usr/bin/env python3
"""Draws the map pictures of the map puzzle (assets/puzzle/*.webp) from local data. Nothing is downloaded.

    python3 tool/puzzle/build_puzzle_art.py <georgia-latest-free.shp dir> <SRTMGL1 .hgt dir> [area ...]

The shapefiles are Geofabrik's extract of OpenStreetMap (ODbL), the heights NASA SRTMGL1 (public domain). No names
are drawn: the app writes the name of a piece itself. One picture for all of Georgia and one for each region of
assets/ge_units.json, each at the zoom lib/puzzle.dart gives that area, so nothing is stretched. index.json says
where a picture lies: [zoom, left, top, width, height] in world pixels. Needs GDAL, numpy and Pillow.
"""
import glob,json,math,os,sys
import numpy as np
from osgeo import gdal,ogr
from PIL import Image,ImageDraw,ImageFilter
gdal.UseExceptions(); ogr.UseExceptions()
SHP,HGT=sys.argv[1:3]
ROOT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..'); OUT=os.path.join(ROOT,'assets','puzzle')
UNITS=json.load(open(os.path.join(ROOT,'assets','ge_units.json')))['regions']
BOARD=1600  # _maxBoardPx in lib/puzzle.dart
SIDE,TOP=.12,.032  # the board's margin; hexagons reach further out to the sides. Checked by test/puzzle_art_test.dart
LAND,SEA=(232,230,222),(150,196,226)  # outside Georgia
E=20037508.342789244

def merc(p,z):
    s=math.sin(math.radians(p[1])); n=256*2**z
    return (p[0]+180)/360*n,(.5-math.log((1+s)/(1-s))/(4*math.pi))*n

def bounds(rings,z):
    p=[merc(q,z) for r in rings for q in r]
    return min(x for x,_ in p),min(y for _,y in p),max(x for x,_ in p),max(y for _,y in p)

def draw(area):
    rings=[r for u in UNITS if area in('georgia',u['id']) for r in u['rings']]
    b=bounds(rings,0); z=max(4,min(13,math.floor(math.log2(BOARD/1.08/max(b[2]-b[0],b[3]-b[1])))))
    b=bounds(rings,z); m=max(b[2]-b[0],b[3]-b[1])
    x0,y0=math.floor(b[0]-m*SIDE),math.floor(b[1]-m*TOP); W,H=math.ceil(b[2]+m*SIDE)-x0,math.ceil(b[3]+m*TOP)-y0
    n=256*2**z; X=lambda x:x/n*2*E-E; Y=lambda y:E-y/n*2*E
    lon=lambda x:x/n*360-180; lat=lambda y:math.degrees(math.atan(math.sinh(math.pi*(1-2*y/n))))
    dem=gdal.Warp('',glob.glob(os.path.join(HGT,'*.hgt')),format='MEM',dstSRS='EPSG:3857',outputBounds=(X(x0),Y(y0+H),X(x0+W),Y(y0)),
        width=W,height=H,resampleAlg='average' if z<10 else 'cubicspline',srcNodata=-32768,dstNodata=0)
    e=dem.ReadAsArray().astype(float)
    gy,gx=np.gradient(e,2*E/n*.75); slope=np.arctan(1.3*np.hypot(gx,gy)); aspect=np.arctan2(gy,-gx)
    az,al=math.radians(135),math.radians(50)  # light from the north-west
    shade=np.clip(np.sin(al)*np.cos(slope)+np.cos(al)*np.sin(slope)*np.cos(az-aspect),0,1)/math.sin(al)
    tints=[(0,(226,236,205)),(500,(236,238,208)),(1200,(240,230,200)),(2000,(230,214,188)),(3000,(222,212,204)),(4500,(250,250,252))]
    im=Image.fromarray(np.stack([np.interp(e,[t[0] for t in tints],[t[1][i] for t in tints]) for i in range(3)],-1).astype('uint8'))
    k=2  # drawn at twice the size, then made smaller, for smooth edges

    def parts(layer,where):
        d=ogr.Open(os.path.join(SHP,f'gis_osm_{layer}_free_1.shp')); l=d.GetLayer(); l.SetAttributeFilter(where)
        l.SetSpatialFilterRect(lon(x0),lat(y0+H),lon(x0+W),lat(y0))
        for f in l:
            g=f.GetGeometryRef()
            if g.GetGeometryName().startswith('MULTI'):
                for i in range(g.GetGeometryCount()): yield g.GetGeometryRef(i)
            else: yield g
    px=lambda pts:[((a-x0)*k,(c-y0)*k) for a,c in (merc(p,z) for p in pts)]

    def mask(layer,where,width=0):
        """Areas filled, or lines of [width] pixels."""
        full=Image.new('L',(W*k,H*k),0); d=ImageDraw.Draw(full)
        for g in parts(layer,where):
            if width: d.line(px(g.GetPoints()),fill=255,width=round(width*k),joint='curve'); continue
            for i in range(g.GetGeometryCount()):
                p=px(g.GetGeometryRef(i).GetPoints())
                if len(p)>2: d.polygon(p,fill=0 if i else 255)
        return full.resize((W,H),Image.LANCZOS)
    def put(im,m,colour,a=1): return Image.composite(Image.new('RGB',im.size,colour),im,m.point(lambda v:int(v*a)))

    near=z>=9
    im=put(im,mask('landuse_a',"fclass='forest'"),(158,200,140),.75)
    im=put(im,mask('water_a',"fclass='glacier'"),(238,248,255))
    im=Image.fromarray(np.clip(np.asarray(im)*(.62+.39*shade)[...,None],0,255).astype('uint8'))
    if near: im=put(im,mask('landuse_a',"fclass='residential'"),(214,204,196),.8)
    im=put(im,mask('waterways',"fclass='river'",1.6 if near else 1),(96,160,214))
    im=put(im,mask('water_a',"fclass in ('water','reservoir','riverbank')"),(120,180,226))
    for where,width,colour in (("fclass='secondary'",1.2,(250,240,170)),("fclass='primary'",1.8,(250,206,130)),("fclass in ('trunk','motorway')",2.6,(236,130,110))):
        if width<1.5 and not near: continue
        im=put(im,mask('roads',where,width+1.2),(150,120,100),.6); im=put(im,mask('roads',where,width),colour)

    # Only Georgia is drawn. A few pixels past its outline, so no piece at the border gets a pale edge.
    ge=Image.new('L',(W,H),0); d=ImageDraw.Draw(ge)
    for u in UNITS:
        for r in u['rings']: d.polygon([(a-x0,c-y0) for a,c in (merc(p,z) for p in r)],fill=255)
    ge=ge.filter(ImageFilter.MaxFilter(7))
    # The Black Sea: no height, west of Batumi and Poti's shore.
    lons=np.array([lon(x0+i) for i in range(W)])[None,:]; lats=np.array([lat(y0+i) for i in range(H)])[:,None]
    # West of 40° there are no heights: the shore there runs north-west from the mouth of the Psou.
    sea=(e<=0)&(lons<41.8)&((lons>=40)|(lats<43.385+(40-lons)*.68))
    out=np.where(sea[...,None],SEA,LAND).astype('uint8')
    im=Image.composite(im,Image.fromarray(out),ge)
    path=os.path.join(OUT,area+'.webp'); im.save(path,quality=80,method=6)
    print(area,'zoom',z,W,'x',H,os.path.getsize(path)//1024,'KB',flush=True)
    return [z,x0,y0,W,H]

os.makedirs(OUT,exist_ok=True)
index=os.path.join(OUT,'index.json')
old=json.load(open(index)) if os.path.exists(index) else {}
for a in sys.argv[3:] or ['georgia',*(u['id'] for u in UNITS)]: old[a]=draw(a)
json.dump(old,open(index,'w'),separators=(',',':')); open(index,'a').write('\n')
