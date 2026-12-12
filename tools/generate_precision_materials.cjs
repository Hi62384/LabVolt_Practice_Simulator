// Deterministic seamless indexed PNG tiles. No third-party dependencies.
// The tile coordinates wrap in every noise octave; each material has its own
// grain profile, amplitude, tint, and seed. Original wood SVGs are untouched.
const configs = {
steel:['87949e','brushed',.12], stainless_steel:['bec8cc','brushed',.075],
aluminum:['aabec7','satin',.09], iron:['757e84','oxidized',.20],
cast_iron:['535e63','pitted',.28], copper:['b87349','patina',.15],
brass:['c6a253','satin',.10], bronze:['a9814e','patina',.21],
titanium:['9b9fae','satin',.085], zinc:['b0b7b7','crystal',.20],
tin:['c4cdce','soft',.07], nickel:['a7ada5','satin',.06],
lead:['777e90','soft',.16], abs:['4b8d9f','pebble',.14],
pvc:['d1d5cd','matte',.08], acrylic:['76b6c3','smooth',.035],
polycarbonate:['94a9bd','smooth',.045], nylon:['d8c6a2','matte',.12],
polyethylene:['98ad9b','soft',.085], polypropylene:['a6c2c3','pebble',.10],
ptfe:['e6e8e2','matte',.045], silicone:['e1b9a4','soft',.06],
rubber:['354049','pebble',.22], glass:['8db9c8','smooth',.025],
ceramic:['ddd2b8','glaze',.12], concrete:['8d9292','aggregate',.42],
carbon_fiber:['354451','fiber',.27], fiberglass:['98a7a5','fiber',.20],
foam:['d1b8a2','pore',.35], cork:['b48b5c','aggregate',.39],
ferrite:['55566b','pitted',.18], permanent_magnet:['847d89','satin',.11]
};
const N=256, clamp=(v,a,b)=>Math.max(a,Math.min(b,v)), mod=(v,n)=>((v%n)+n)%n;
function hash(x,y,s){let h=Math.imul(x+17,374761393)^Math.imul(y+31,668265263)^Math.imul(s+1,1442695041);h=Math.imul(h^(h>>>13),1274126177);return ((h^(h>>>16))>>>0)/4294967296;}
function noise(x,y,fx,fy,s){let u=x*fx/N,v=y*fy/N,i=Math.floor(u),j=Math.floor(v),a=u-i,b=v-j;a=a*a*(3-2*a);b=b*b*(3-2*b);let f=(dx,dy)=>hash(mod(i+dx,fx),mod(j+dy,fy),s);return (f(0,0)*(1-a)+f(1,0)*a)*(1-b)+(f(0,1)*(1-a)+f(1,1)*a)*b;}
function cell(x,y,f,s){let u=x*f/N,v=y*f/N,i=Math.floor(u),j=Math.floor(v),a=10,b=10,c=.5;for(let dy=-2;dy<=2;dy++)for(let dx=-2;dx<=2;dx++){let ix=i+dx,iy=j+dy,k=mod(ix,f),l=mod(iy,f),d=Math.hypot(u-ix-hash(k,l,s),v-iy-hash(k,l,s+11));if(d<a){b=a;a=d;c=hash(k,l,s+42);}else if(d<b)b=d;}return [a,b-a,c];}
function generate(id){const [hex,kind,amp]=configs[id],s=Object.keys(configs).indexOf(id)*43+17;let pixels=new Uint8Array(N*N);for(let y=0;y<N;y++)for(let x=0;x<N;x++){let n=(f,g,k)=>noise(x,y,f,g,s+k),coarse=n(4,4,1),medium=n(14,14,2),fine=n(52,52,3),micro=hash(x,y,s+4),v=.48*coarse+.30*medium+.16*fine+.06*micro;
switch(kind){
case 'brushed': v=.24*coarse+.15*medium+.45*n(7,128,5)+.12*n(18,89,6)+.04*micro;break;
case 'satin': v=.24*coarse+.31*medium+.25*fine+.16*n(19,101,6)+.04*micro;break;
case 'oxidized':case 'patina': v=.52*coarse+.30*medium+.13*fine+.05*micro;break;
case 'pitted':case 'pore':{let [d,e,c]=cell(x,y,54,s+8);v=.28*medium+.30*fine+.22*c+.20*clamp(d*2,0,1);if(d<.19)v*=.42;break;}
case 'crystal':{let [d,e,c]=cell(x,y,21,s+8);v=.58*c+.22*medium+.16*fine+.04*micro;if(e<.055)v-=.16;break;}
case 'aggregate':{let [d,e,c]=cell(x,y,id==='cork'?31:26,s+8);v=.39*c+.25*medium+.24*fine+.12*micro;if(e<.065)v-=.12;break;}
case 'pebble':{let [d,e,c]=cell(x,y,80,s+8);v=.32*medium+.24*c+.30*clamp(d*1.5,0,1)+.14*micro;break;}
case 'fiber':v=.24*coarse+.17*medium+.27*n(7,105,5)+.23*n(103,9,7)+.09*micro;break;
case 'glaze':v=.65*coarse+.2*medium+.11*fine+.04*micro;break;
case 'smooth':v=.68*coarse+.24*medium+.06*fine+.02*micro;break;
case 'matte':v=.22*coarse+.23*medium+.40*fine+.15*micro;break;
case 'soft':v=.55*coarse+.29*medium+.13*fine+.03*micro;break;
}pixels[y*N+x]=Math.round(clamp(v*1.4-.2,0,1)*255);}
let base=[0,2,4].map(i=>parseInt(hex.slice(i,i+2),16));let palette=[];for(let i=0;i<256;i++){let d=(i/255-.5)*2*amp;for(let k=0;k<3;k++)palette.push(Math.round(clamp(base[k]*(1+d)+(kind==='patina'?d*[8,-12,-7][k]:0),0,255)));}
return png(pixels,palette);}
function crc(a){let c=~0;for(let v of a){c^=v;for(let i=0;i<8;i++)c=(c>>>1)^((c&1)?0xedb88320:0);}return (~c)>>>0;}
const u32=n=>[(n>>>24)&255,(n>>>16)&255,(n>>>8)&255,n&255];
function chunk(t,d){let b=Array.from(t,c=>c.charCodeAt(0)).concat(Array.from(d));return u32(d.length).concat(b,u32(crc(b)));}
function png(p,pl){let raw=[];for(let y=0;y<N;y++)raw.push(0,...p.slice(y*N,(y+1)*N));let z=[0x78,1],a=1,b=0;for(let o=0;o<raw.length;){let n=Math.min(65535,raw.length-o),v=(~n)&65535;z.push(o+n===raw.length?1:0,n&255,n>>8,v&255,v>>8);for(let j=o;j<o+n;j++){let c=raw[j];z.push(c);a=(a+c)%65521;b=(b+a)%65521;}o+=n;}z.push(...u32(((b<<16)|a)>>>0));return [137,80,78,71,13,10,26,10].concat(chunk('IHDR',u32(N).concat(u32(N),[8,3,0,0,0])),chunk('PLTE',pl),chunk('IDAT',z),chunk('IEND',[]));}
function base64(a){let abc='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/',out='';for(let i=0;i<a.length;i+=3){let v=(a[i]<<16)|((a[i+1]||0)<<8)|(a[i+2]||0);out+=abc[(v>>>18)&63]+abc[(v>>>12)&63]+(i+1<a.length?abc[(v>>>6)&63]:'=')+(i+2<a.length?abc[v&63]:'=');}return out;}
if(typeof require!=='undefined'&&typeof module!=='undefined'&&require.main===module){const fs=require('node:fs'),path=require('node:path');let root=process.argv[2]||'scripts/campus/facilities/circuit_studio/material_textures';fs.mkdirSync(root,{recursive:true});for(let id of Object.keys(configs))fs.writeFileSync(path.join(root,id+'.png'),Buffer.from(generate(id)));}
