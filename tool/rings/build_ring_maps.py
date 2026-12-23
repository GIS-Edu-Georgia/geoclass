#!/usr/bin/env python3
"""Draws the round maps of the Map rings game (assets/rings/*.webp) from local data. Nothing is downloaded.

    python3 tool/rings/build_ring_maps.py <georgia-latest-free.shp dir> <SRTMGL1 .hgt dir> [preview.png]

The shapefiles are Geofabrik's extract of OpenStreetMap (ODbL), the heights NASA SRTMGL1 (public domain).
No names are drawn: they would tell how a ring stands and which place it is. The places are named in
assets/turning.json. Needs GDAL, numpy, pycairo and Pillow.
"""
import cairo,numpy as np,sys,os
from math import cos,radians,pi
from osgeo import ogr,gdal,osr
from PIL import Image,ImageFilter
ogr.UseExceptions();gdal.UseExceptions()
O=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','assets','rings'); B=os.path.join(sys.argv[1],'gis_osm_%s_free_1.shp'); H=os.path.join(sys.argv[2],'')
# id, latitude, longitude, radius in metres
P=[('tbilisi',41.700,44.795,6000),('mtskheta',41.843,44.715,5500),('kutaisi',42.262,42.700,5500),('batumi',41.632,41.635,5500),('zhinvali',42.150,44.755,7000),('gori',41.982,44.110,5500),('poti',42.140,41.690,6500),('ritsa',43.480,40.545,6000)]
SEA={'batumi','poti'}
N=1000
vrt=gdal.BuildVRT('/vsimem/h.vrt',[H+f for f in os.listdir(H) if f.endswith('.hgt')])
def hexc(h): return [int(h[i:i+2],16)/255 for i in (1,3,5)]
for name,lat,lon,R in P:
    sr=osr.SpatialReference();sr.ImportFromProj4(f'+proj=aeqd +lat_0={lat} +lon_0={lon} +datum=WGS84 +units=m')
    z=gdal.Warp('',vrt,format='MEM',dstSRS=sr.ExportToWkt(),outputBounds=(-R,-R,R,R),width=N,height=N,resampleAlg='cubicspline').ReadAsArray().astype(float)
    gy,gx=np.gradient(z,2*R/N); sl=np.arctan(1.6*np.hypot(gx,gy)); asp=np.arctan2(gy,-gx)
    # light from the zenith-ish north-west
    az,al=radians(315),radians(50); a=pi/2-az
    sh=np.sin(al)*np.cos(sl)+np.cos(al)*np.sin(sl)*np.cos(a-asp)
    sh=np.clip(sh/np.sin(al),.35,1.25)
    base=np.array([0xee,0xea,0xdd])/255.
    img=np.clip(base*sh[...,None],0,1)
    if name in SEA:
        m=Image.fromarray(((z<=0.5)*255).astype('uint8')).filter(ImageFilter.MedianFilter(9))
        # Marshes and docks at sea level are no sea: only water wider than 300 m or so.
        m=m.filter(ImageFilter.MinFilter(25)).filter(ImageFilter.MaxFilter(25)); m=np.asarray(m.filter(ImageFilter.GaussianBlur(2)))/255.
        # only the sea to the west, not low land
        from collections import deque
        s=m>.5; seen=np.zeros_like(s); q=deque((y,0) for y in range(N) if s[y,0])
        for p in q: seen[p]=1
        while q:
            y,x=q.popleft()
            for dy,dx in((1,0),(-1,0),(0,1),(0,-1)):
                u,v=y+dy,x+dx
                if 0<=u<N and 0<=v<N and s[u,v] and not seen[u,v]: seen[u,v]=1;q.append((u,v))
        w=(seen*m)[...,None]; img=img*(1-w)+np.array([0x7f,0xb8,0xda])/255.*w
    buf=np.zeros((N,N,4),'uint8');buf[...,:3]=(img[...,::-1]*255).astype('uint8');buf[...,3]=255
    sf=cairo.ImageSurface.create_for_data(buf,cairo.FORMAT_RGB24,N,N);c=cairo.Context(sf);c.set_line_join(1);c.set_line_cap(1)
    wg=osr.SpatialReference();wg.ImportFromEPSG(4326);wg.SetAxisMappingStrategy(0);sr.SetAxisMappingStrategy(0)
    T=osr.CoordinateTransformation(wg,sr); dl=R/111000*1.1; dn=dl/cos(radians(lat))
    def geoms(layer,flt=None):
        ds=ogr.Open(B%layer);l=ds.GetLayer(0);l.SetSpatialFilterRect(lon-dn,lat-dl,lon+dn,lat+dl)
        if flt:l.SetAttributeFilter(flt)
        for f in l:
            g=f.GetGeometryRef().Clone();g.Transform(T);yield f.GetField('fclass'),g
    def path(g):
        if g.GetGeometryCount() and g.GetGeometryName()!='POLYGON':
            for i in range(g.GetGeometryCount()):path(g.GetGeometryRef(i));
            return
        rs=[g.GetGeometryRef(i) for i in range(g.GetGeometryCount())] or [g]
        for r in rs:
            for i,(x,y,*_) in enumerate(r.GetPoints()):(c.line_to if i else c.move_to)((x+R)*N/2/R,(R-y)*N/2/R)
            if g.GetGeometryName()=='POLYGON':c.close_path()
    def fill(col,a=1):c.set_source_rgba(*hexc(col),a);c.set_fill_rule(1);c.fill()
    def stroke(col,w,a=1):c.set_source_rgba(*hexc(col),a);c.set_line_width(w);c.stroke()
    for k,g in geoms('landuse_a',"fclass IN ('forest','park','residential','nature_reserve')"):
        path(g);fill({'residential':'#d9c9b8'}.get(k,'#9cc58a'),.5)
    for k,g in geoms('water_a'):path(g);fill('#5aa2cf')
    for k,g in geoms('waterways',"fclass IN ('river','canal')"):path(g);stroke('#5aa2cf',4 if k=='river' else 2)
    M={'motorway':('#d9552b',7),'trunk':('#d9552b',7),'primary':('#e58a2e',6),'secondary':('#f0b93a',5),'tertiary':('#ffffff',3.5),'residential':('#ffffff',1.6),'unclassified':('#ffffff',2)}
    rd=[(k.replace('_link',''),g) for k,g in geoms('roads') if k.replace('_link','') in M]
    for want in ['residential','unclassified','tertiary','secondary','primary','trunk','motorway']:
        cc,w=M[want]
        for col,ww in (('#6b5b4d',w+1.6),(cc,w)):
            if want in('residential','unclassified') and ww!=w: continue
            for k,g in rd:
                if k==want:path(g)
            stroke(col,ww)
    for k,g in geoms('railways',"fclass='rail'"):path(g)
    stroke('#444444',2.5)
    sf.flush();Image.fromarray(buf[...,2::-1].copy()).save(f'{O}/{name}.webp',quality=78);print(name,os.path.getsize(f'{O}/{name}.webp'))
if len(sys.argv)>3:
    sheet=Image.new('RGB',(1600,800))
    for i,p in enumerate(P):sheet.paste(Image.open(f'{O}/{p[0]}.webp').resize((400,400)),(i%4*400,i//4*400))
    sheet.save(sys.argv[3])
