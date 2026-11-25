import * as THREE from '../../vendor/three.module.js';
import { wheelAssembly, updateCockpitDisplay, mergeMeshes, getArtDetailBoost } from '../carart.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { region, facets, drawTexture, material, box, link, chamfered } from './mesh-parts.js';
import { buildSideMirror } from './side-mirror.js';
import { buildInteriorMirror } from './interior-mirror.js';
import { buildSteeringWheel } from './steering-wheel.js';

const NOSE = 2.16;
const TAIL = -2.15;
const SILL = .305;
const ARCH = .456;
const { lerp } = THREE.MathUtils;
// Sections specify the outer shoulder and raised bonnet/belt line. The strong
// shoulders at the axles are part of this hatch, including the tapered bumpers.
const SECTIONS = [
  [TAIL,.732,.879,.874],[-2.02,.795,.943,.936],[-1.65,.839,.983,.969],
  [-1.23,.842,1.001,.980],[-.85,.805,.994,.966],[-.42,.776,.971,.952],
  [.27,.766,.960,.940],[.85,.779,.961,.959],[1.04,.818,.975,.977],
  [1.23,.842,.974,.958],[1.52,.834,.906,.911],[1.83,.800,.828,.859],
  [2.03,.752,.761,.797],[NOSE,.689,.723,.747],
];
function section(z) {
  const end = SECTIONS.findIndex(row => row[0] >= z - 1e-7);
  if (end <= 0) return SECTIONS[end === 0 ? 0 : SECTIONS.length - 1].slice(1);
  const a = SECTIONS[end-1], b = SECTIONS[end], t = (z-a[0])/(b[0]-a[0]);
  return [lerp(a[1],b[1],t),lerp(a[2],b[2],t),lerp(a[3],b[3],t)];
}
const mirror = (points, side) => points.map(([x,y,z]) => [x*side,y,z]);

function doorPrint(number, side, accent) {
  const lime = '#'+accent.toString(16).padStart(6,'0');
  return drawTexture(1024, 256, (ctx,w,h) => {
    const X = z => (NOSE-z)/(NOSE-TAIL)*w;
    const Y = y => (1.2-y)/1.2*h;
    const stripe=(color,points)=>{
      ctx.beginPath();
      points.forEach(([z,y],i)=>i?ctx.lineTo(X(z),Y(y)):ctx.moveTo(X(z),Y(y)));
      ctx.closePath();ctx.fillStyle=color;ctx.fill();
    };
    stripe('#374151',[[.96,.60],[.69,.48],[-.90,.48],[-1.87,.64],[-1.74,.88],[-.92,.78],[.97,.69]]);
    stripe(lime,[[.98,.686],[.82,.758],[-.69,.848],[-1.31,.944],[-1.67,.947],[-1.13,.817],[.90,.688]]);
    stripe(lime,[[.96,.612],[.71,.671],[-.98,.748],[-1.57,.851],[-1.74,.799],[-1.04,.682],[.86,.580]]);
    stripe(lime,[[.72,.43],[-.81,.47],[-1.13,.515],[-1.30,.478],[-.83,.423],[.72,.389]]);
    ctx.strokeStyle='#351e54';ctx.lineWidth=1.3;ctx.beginPath();
    ctx.moveTo(X(.78),Y(.95));ctx.lineTo(X(.68),Y(.421));ctx.lineTo(X(-.61),Y(.39));
    ctx.lineTo(X(-.77),Y(.51));ctx.lineTo(X(-.83),Y(.96));ctx.stroke();
    ctx.save();ctx.translate(X(.22),Y(.66));ctx.scale(side,1);
    ctx.fillStyle='#0f1117';ctx.strokeStyle='#f4f5fb';ctx.lineWidth=2.6;
    ctx.beginPath();ctx.moveTo(-46,-55);ctx.lineTo(44,-58);ctx.lineTo(46,51);ctx.lineTo(-43,55);ctx.closePath();ctx.fill();ctx.stroke();
    ctx.fillStyle='#fff';ctx.font='italic 900 91px Arial';ctx.textAlign='center';ctx.fillText(String(number),-1,34);ctx.restore();
    ctx.save();ctx.translate(X(-.43),Y(.645));ctx.scale(side,1);
    ctx.fillStyle='#f2f3fa';ctx.font='italic 900 25px Arial';ctx.textAlign='center';ctx.fillText('APEX',0,0);
    ctx.fillStyle='#12161c';ctx.font='italic 800 14px Arial';ctx.fillText('KERBSIDE TURBO',0,-25);ctx.restore();
  }).texture;
}

function buildFlanks(shell, mats, spec, reduced, number) {
  const body=facets(shell,'rally-formed-flank');
  const axles=[-spec.phys.wb/2,spec.phys.wb/2];
  const segments=reduced?8:12;
  const cuts=new Set([...SECTIONS.map(s=>s[0]),-1.785,1.785]);
  for(const axle of axles) {
    cuts.add(axle-ARCH-.025);cuts.add(axle+ARCH+.025);
    for(let i=0;i<=segments;i++) cuts.add(axle+ARCH*Math.cos(Math.PI*i/segments));
  }
  const sorted=[...cuts].sort((a,b)=>a-b);
  const archY=z=>{
    const d=Math.min(...axles.map(axle=>Math.abs(z-axle)));
    return d>ARCH+1e-8 ? SILL : .376+Math.sqrt(Math.max(0,ARCH**2-d**2));
  };
  function rail(z) {
    const [w,y]=section(z), cut=archY(z);
    const lowerBumper=Math.abs(z)>1.78;
    return [[w-.046,cut,z],[w,Math.max(cut+.018,lowerBumper?.619:y-.108),z],[w-.026,y,z]];
  }
  for(const side of [-1,1]) {
    const decal=new THREE.MeshStandardMaterial({
      name:'rally-door-print',map:doorPrint(number,side,spec.accent),roughness:.63,transparent:true,
      depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true,polygonOffset:true,polygonOffsetFactor:-2,polygonOffsetUnits:-2,
    });
    const poly=(mat,points)=>body.polygon(mat,mirror(points,side));
    for(let i=1;i<sorted.length;i++){
      const a=rail(sorted[i-1]),b=rail(sorted[i]);
      for(let level=0;level<2;level++){
        const q=[a[level],b[level],b[level+1],a[level+1]];
        const bumper=level===0 && Math.abs((a[0][2]+b[0][2])/2)>1.785;
        poly(bumper?mats.cladding:mats.paint,q);
        if(sorted[i]>-1.75 && sorted[i-1]<1.11){
          body.polygon(decal,mirror(q.map(([x,y,z])=>[x+.0016,y,z]),side),q.map(([,y,z])=>[(NOSE-z)/(NOSE-TAIL),y/1.2]));
        }
      }
      const p=a[0],q=b[0],close=Math.min(...axles.map(z=>Math.abs(z-(p[2]+q[2])/2)))<ARCH;
      const back=v=>[close?.51:.66,v[1]-.012,v[2]];
      poly(mats.black,[p,q,back(q),back(p)]);
      if(close) poly(mats.black,[back(p),back(q),[.51,.24,q[2]],[.51,.24,p[2]]]);
    }
    for(const axle of axles){
      const edges = angle => {
        const z=axle+ARCH*Math.cos(angle), y=.376+ARCH*Math.sin(angle);
        const [w]=section(z);
        const x=lerp(.86,.900,Math.sin(angle));
        return [[x-.018,y-.004,z],[x,y+.026,z],
          [w+.013,y+.081,z+.041*Math.cos(angle)],[w-.024,y+.103,z+.062*Math.cos(angle)]];
      };
      for(let i=0;i<segments;i++){
        const a=edges(Math.PI*i/segments), b=edges(Math.PI*(i+1)/segments);
        poly(mats.black,[a[0],b[0],[.525,b[0][1],b[0][2]],[.525,a[0][1],a[0][2]]]);
        for(let j=0;j<3;j++) poly(j===1?mats.cladding:mats.black,[a[j],b[j],b[j+1],a[j+1]]);
      }
      for(const angle of [0,Math.PI]){
        const q=edges(angle);
        poly(mats.cladding,[q[0],q[1],q[2],q[3],[q[3][0],SILL,q[3][2]],[q[0][0],SILL,q[0][2]]]);
      }
    }
    const a=[.800,.300,.74],b=[.811,.300,-.73],c=[.782,.424,-.74],d=[.776,.408,.73];
    poly(mats.cladding,[a,b,c,d]);
    poly(mats.black,[a,[.676,.267,.70],[.681,.267,-.70],b]);
    poly(mats.skid,[[.806,.309,.63],[.816,.309,-.62],[.801,.344,-.67],[.791,.343,.65]]);
    chamfered(shell,'door-pull',.034,.041,.124,.009,[side*.781,.887,-.65],mats.cladding);
  }
  body.finish();
}

function upperBody(shell, mats, reduced) {
  const roof=region(shell,'rally-roof');
  const glass=region(shell,'rally-glass');
  const outer=region(glass,'outer-windows'), inner=region(glass,'driver-windscreen');
  glass.userData.exteriorCanopy=outer;
  glass.userData.frontGlass=inner;
  const steel=facets(shell,'rally-bonnet-and-shoulders');
  const canopy=facets(roof,'roof-skin-and-liner');
  const windows=facets(outer,'rally-tinted-panes');
  const windshield=facets(inner,'thin-laminated-pane');
  const frontB=[.703,.963,.852],frontT=[.590,1.514,.218];
  const rearT=[.610,1.505,-1.12],rearB=[.718,.994,-1.88];
  const xBands=[-1,-.79,-.66,-.43,0,.43,.66,.79,1];
  const hood=(z,u)=>{
    const [w,y,c]=section(z),abs=Math.abs(u);
    return [(w-.026)*u,lerp(c,y,Math.max(0,(abs-.43)/.57))+.023*Math.sin(Math.PI*abs),z];
  };
  for(let i=1;i<SECTIONS.length;i++){
    const a=SECTIONS[i-1][0],b=SECTIONS[i][0];
    if(a>=.85||b<=-1.65){
      for(let j=1;j<xBands.length;j++){
        const u=xBands[j-1],v=xBands[j], stripe=Math.abs((u+v)/2)>.66&&Math.abs((u+v)/2)<.79 && a>=.85 && b<=1.52;
        steel.polygon(stripe?mats.accent:mats.paint,[hood(a,v),hood(a,u),hood(b,u),hood(b,v)]);
      }
    } else {
      const belt=(z,side)=>[side*lerp(.718,.703,(z+1.65)/2.50),lerp(.994,.963,(z+1.65)/2.50),z];
      for(const side of [-1,1]) steel.polygon(mats.paint,[hood(a,side),belt(a,side),belt(b,side),hood(b,side)]);
    }
  }
  steel.polygon(mats.paint,[hood(.85,-1),hood(.85,1),frontB,[-frontB[0],frontB[1],frontB[2]]]);
  steel.polygon(mats.paint,[hood(-1.65,1),hood(-1.65,-1),[-rearB[0],rearB[1],rearB[2]],rearB]);
  const windshieldFace=[...mirror([frontB],-1),frontB,frontT,...mirror([frontT],-1)];
  windows.polygon(mats.glass,windshieldFace);
  windshield.polygon(mats.innerGlass,windshieldFace);
  windows.polygon(mats.glass,[rearT,...mirror([rearT,rearB],-1),rearB]);
  const rows=[[.218,.590,1.514,1.539],[.07,.612,1.533,1.56],[-.51,.634,1.528,1.556],[-1.02,.623,1.517,1.548],[-1.12,.610,1.505,1.535]];
  for(let i=1;i<rows.length;i++){
    const a=rows[i-1],b=rows[i],pt=([z,x,edge,top],u)=>[x*u,lerp(top,edge,Math.abs(u)**2),z];
    for(const [u,v] of [[-1,-.64],[-.64,0],[0,.64],[.64,1]])canopy.polygon(mats.paint,[pt(a,u),pt(a,v),pt(b,v),pt(b,u)]);
    canopy.polygon(mats.fabric,[[-a[1],a[2]-.020,a[0]],[a[1],a[2]-.020,a[0]],[b[1],b[2]-.020,b[0]],[-b[1],b[2]-.020,b[0]]]);
    for(const side of [-1,1]){
      const l=pt(a,side),r=pt(b,side);
      canopy.polygon(mats.paint,[l,r,[r[0]*.99,r[1]-.025,r[2]],[l[0]*.99,l[1]-.025,l[2]]]);
    }
  }
  for(const side of [-1,1]){
    const q=points=>mirror(points,side);
    const b0=[.713,.977,-.54],b1=[.629,1.517,-.54],c0=[.720,.992,-1.58],c1=[.620,1.512,-1.06];
    windows.polygon(mats.glass,q([frontB,frontT,b1,b0]));
    windows.polygon(mats.glass,q([b0,b1,c1,c0]));
    steel.polygon(mats.paint,q([c0,c1,rearT,rearB]));
    steel.polygon(mats.accent,q([[.719,1.005,-1.575],[.692,1.141,-1.454],[.681,1.216,-1.518],[.718,1.066,-1.751]]));
    link(shell,'rally-a-pillar',...q([frontB,frontT]),.043,mats.black,.054);
    link(shell,'rally-b-pillar',...q([b0,b1]),.040,mats.black,.052);
    link(shell,'rally-window-seal',...q([frontB,rearB]),.018,mats.black);
    if(!reduced) {
      link(roof,'roof-rack-rail',...q([[.48,1.605,.12],[.48,1.600,-1.02]]),.036,mats.black,.045);
      for(const z of [-1.01,-.48,.08])box(roof,'rack-mount',[.053,.057,.10],[side*.48,1.567,z],mats.cladding);
    }
  }
  // Intake faces forward. Its dark throat sits between physically raised side cheeks.
  const scoop=facets(shell,'bonnet-scoop');
  scoop.polygon(mats.black,[[-.245,.935,1.423],[.245,.935,1.423],[.206,1.007,1.403],[-.206,1.007,1.403]]);
  scoop.polygon(mats.paint,[[-.206,1.007,1.403],[.206,1.007,1.403],[.225,.992,.962],[-.225,.992,.962]]);
  for(const side of [-1,1]) scoop.polygon(mats.cladding,mirror([[.245,.935,1.423],[.206,1.007,1.403],[.225,.992,.962],[.278,.954,.988]],side));
  scoop.finish();steel.finish();canopy.finish();windows.finish();windshield.finish();
  return {roof,glass};
}

function bumpers(shell, mats, reduced) {
  const front=facets(shell,'rally-front-bumper'), rear=facets(shell,'rally-rear-bumper');
  front.polygon(mats.black,[[-.545,.427,2.088],[.545,.427,2.088],[.486,.690,2.103],[-.486,.690,2.103]]);
  front.polygon(mats.black,[[-.36,.704,2.147],[.36,.704,2.147],[.36,.756,2.137],[-.36,.756,2.137]]);
  front.polygon(mats.cladding,[[-.547,.460,2.111],[.547,.460,2.111],[.525,.511,2.113],[-.525,.511,2.113]]);
  front.polygon(mats.cladding,[[-.61,.376,2.12],[.61,.376,2.12],[.545,.450,2.096],[-.545,.450,2.096]]);
  front.polygon(mats.skid,[[-.478,.339,2.148],[.478,.339,2.148],[.368,.447,2.149],[-.368,.447,2.149]]);
  front.polygon(mats.skid,[[-.478,.339,2.148],[-.388,.265,1.96],[.388,.265,1.96],[.478,.339,2.148]]);
  rear.polygon(mats.black,[[-.744,.660,-2.141],[.744,.660,-2.141],[.713,.893,-2.151],[-.713,.893,-2.151]]);
  rear.polygon(mats.cladding,[[-.756,.464,-2.138],[.756,.464,-2.138],[.784,.652,-2.148],[-.784,.652,-2.148]]);
  rear.polygon(mats.black,[[-.578,.373,-2.122],[.578,.373,-2.122],[.507,.507,-2.147],[-.507,.507,-2.147]]);
  rear.polygon(mats.skid,[[-.323,.304,-2.099],[.323,.304,-2.099],[.258,.460,-2.153],[-.258,.460,-2.153]]);
  for(const x of [-.133,0,.133]){
    rear.polygon(mats.black,[[x-.026,.334,-2.115],[x+.020,.334,-2.115],[x+.023,.389,-2.134],[x-.021,.389,-2.134]]);
  }
  for(const side of [-1,1]){
    const frontPanel=(mat,points)=>front.polygon(mat,mirror(points,side));
    const rearPanel=(mat,points)=>rear.polygon(mat,mirror(points,side));
    frontPanel(mats.cladding,[[.488,.687,2.105],[.741,.652,2.118],[.826,.561,1.948],[.756,.402,1.985],[.610,.376,2.12],[.545,.427,2.088]]);
    frontPanel(mats.cladding,[[.741,.652,2.118],[.826,.561,1.948],[.805,.758,1.991],[.685,.723,2.16]]);
    frontPanel(mats.paint,[[.353,.704,2.149],[.741,.652,2.118],[.685,.723,2.16],[.353,.746,2.16]]);
    frontPanel(mats.black,[[.575,.49,2.129],[.727,.481,2.112],[.748,.534,2.111],[.606,.548,2.130]]);
    frontPanel(mats.black,[[.267,.748,2.166],[.662,.719,2.162],[.749,.797,2.047],[.302,.831,2.087]]);
    frontPanel(mats.skid,[[.289,.765,2.169],[.655,.740,2.166],[.716,.787,2.074],[.317,.815,2.106]]);
    frontPanel(mats.head,[[.316,.775,2.171],[.652,.753,2.163],[.692,.781,2.112],[.331,.803,2.131]]);
    rearPanel(mats.cladding,[[.744,.660,-2.141],[.784,.652,-2.148],[.845,.601,-1.996],[.788,.404,-1.979],[.578,.373,-2.122],[.756,.464,-2.138]]);
    rearPanel(mats.paint,[[.713,.893,-2.151],[.744,.660,-2.141],[.831,.721,-1.997],[.795,.939,-2.02]]);
    rearPanel(mats.lens,[[.408,.711,-2.154],[.703,.687,-2.155],[.749,.771,-2.124],[.705,.862,-2.147],[.433,.863,-2.155]]);
    for(const y of [.739,.808]){
      rearPanel(mats.tail,[[.433,y,-2.158],[.711,y-.015,-2.158],[.728,y+.012,-2.15],[.444,y+.025,-2.158]]);
    }
    rearPanel(mats.reverse,[[.717,.643,-2.153],[.760,.639,-2.152],[.770,.654,-2.148],[.725,.660,-2.154]]);
    const tow=region(shell,'forged-tow-eye');
    const loop=new THREE.Mesh(new THREE.TorusGeometry(.043,.013,6,reduced?8:12),mats.accent);
    loop.scale.y=1.32;
    loop.position.set(side*.448,.400,2.156);
    tow.add(loop);
    box(tow,'tow-eye-anchor',[.037,.085,.068],[side*.448,.447,2.116],mats.black);
  }
  for(const x of [-.23,0,.23]){
    front.polygon(mats.black,[[x-.037,.354,2.151],[x+.031,.354,2.151],[x+.050,.404,2.153],[x-.024,.404,2.153]]);
  }
  front.finish();rear.finish();
  const badge=drawTexture(192,64,(ctx,w,h)=>{
    ctx.fillStyle='#f4f5fb';ctx.font='italic 900 49px Arial';ctx.textAlign='center';ctx.fillText('APEX',w/2,h*.78);
  }).texture;
  const emblem=new THREE.Mesh(new THREE.PlaneGeometry(.39,.098),new THREE.MeshBasicMaterial({map:badge,transparent:true,depthWrite:false}));
  emblem.name='tailgate-wordmark';emblem.rotation.y=Math.PI;emblem.position.set(0,.781,-2.158);shell.add(emblem);
  const pipe=new THREE.Mesh(new THREE.CylinderGeometry(.041,.045,.127,reduced?8:14,1,true),mats.skid);
  pipe.rotation.x=Math.PI/2;pipe.position.set(-.45,.350,-2.037);shell.add(pipe);
  const bore=new THREE.Mesh(new THREE.CircleGeometry(.039,reduced?8:14),mats.black);
  bore.rotation.y=Math.PI;bore.position.set(-.45,.350,-2.096);shell.add(bore);
  box(shell,'armoured-underbody',[1.26,.044,3.78],[0,.287,-.028],mats.black);
}

function rallyEquipment(shell,mats,reduced) {
  const wing=region(shell,'rally-rear-wing'), foil=facets(wing,'rally-aerofoil');
  const a=[[-.793,1.485,-1.47],[-.793,1.529,-1.70],[-.793,1.511,-1.91],[-.793,1.443,-1.84]];
  const b=mirror(a,-1);
  for(let i=0;i<4;i++){
    const next=(i+1)%4;
    foil.polygon(i===0?mats.cladding:mats.black,[a[i],a[next],b[next],b[i]]);
  }
  foil.polygon(mats.cladding,a);foil.polygon(mats.cladding,b);
  for(const side of [-1,1]){
    link(wing,'reinforced-wing-mount',[side*.500,1.499,-1.046],[side*.614,1.476,-1.714],.047,mats.black,.067);
    link(wing,'lower-wing-brace',[side*.601,1.289,-1.437],[side*.645,1.493,-1.757],.039,mats.cladding,.077);
  }
  foil.finish();
  mergeMeshes(wing,{recursive:true});

  const pods=region(shell,'rally-auxiliary-lamps');
  const lens=new THREE.MeshStandardMaterial({
    name:'rally-switchable-light',color:0xe7ddbb,emissive:0xffedbb,emissiveIntensity:.25,roughness:.24,
  });
  const count=reduced?10:20;
  const ring=(r,t,mat,z,parent)=>{
    const mesh=new THREE.Mesh(new THREE.TorusGeometry(r,t,5,count),mat);
    mesh.position.z=z;parent.add(mesh);
  };
  const cylinder=(r1,r2,depth,mat,z,parent,open=false)=>{
    const mesh=new THREE.Mesh(new THREE.CylinderGeometry(r1,r2,depth,count,1,open),mat);
    mesh.rotation.x=Math.PI/2;mesh.position.z=z;parent.add(mesh);
  };
  function pod(name,x,y,z,r,rackY,rackZ){
    const lamp=region(pods,name);
    lamp.position.set(x,y,z);
    if (shell.userData.preserveEditableParts) {
      // Bent-wire stone guard crowns the lens, secured to its outer retaining ring.
      for (const xOffset of [-.48, 0, .48]) {
        const rise = Math.sqrt(.86**2-xOffset**2)*r;
        const a = [xOffset*r,-rise,r*.15], b = [xOffset*r,-rise*.65,r*.37];
        const c = [xOffset*r,rise*.65,r*.37], d = [xOffset*r,rise,r*.15];
        link(lamp,'stone-guard-lower-return',a,b,.004,mats.black);
        link(lamp,'stone-guard-wire',b,c,.004,mats.black);
        link(lamp,'stone-guard-upper-return',c,d,.004,mats.black);
      }
    }
    cylinder(r*.92,r*1.04,r*.79,mats.black,-r*.25,lamp);
    cylinder(r*.83,r*.53,r*.27,mats.skid,r*.055,lamp,true);
    cylinder(r*.75,r*.77,r*.039,lens,r*.179,lamp);
    ring(r*.89,r*.095,mats.cladding,r*.145,lamp);
    if(!reduced) {
      ring(r*.675,r*.020,mats.glint,r*.206,lamp);
      for(const delta of [-.36,0,.36]){
        const width=Math.sqrt(1-delta**2)*r*1.3;
        box(lamp,'lens-flute',[width,.003,r*.012],[0,delta*r,r*.201],mats.glint);
      }
    }
    link(pods,'lamp-bracket',[x,rackY,rackZ],[x,y-r*.79,z-r*.23],r*.29,mats.black,r*.48);
  }
  box(pods,'bumper-light-rail',[.76,.043,.082],[0,.561,2.124],mats.black);
  for(const x of [-.260,0,.260])pod('bumper-spotlight',x,.665,2.154,.110,.564,2.124);
  box(pods,'roof-light-bar',[.894,.052,.078],[0,1.602,.122],mats.black);
  for(const x of [-.302,-.101,.101,.302])pod('roof-spotlight',x,1.700,.133,.092,1.610,.124);
  for(const side of [-1,1]){
    link(pods,'triangulated-roof-light-mount',[side*.454,1.552,-.046],[side*.422,1.601,.126],.038,mats.cladding,.061);
  }
  mergeMeshes(pods,{recursive:true});
  return {wing, pods, lens};
}

function rallyCabin(shell,mats,layout,reduced,mirrors) {
  const cabin=region(shell,'kerbside-rally-cabin-2plus2');
  const fine=new THREE.Group();
  const lod=new THREE.LOD();
  lod.addLevel(fine,0);lod.addLevel(new THREE.Group(),17,.12);cabin.add(lod);
  box(cabin,'sealed-rally-floor',[1.385,.058,2.72],[0,.397,-.478],mats.black);
  box(cabin,'pedal-firewall',[1.39,.57,.063],[0,.703,.867],mats.black);
  box(cabin,'rear-bulkhead',[1.33,.535,.071],[0,.684,-1.818],mats.black);
  box(cabin,'hatch-inner-parcel-tray',[1.35,.047,.49],[0,.944,-1.56],mats.fabric);
  const liners=facets(cabin,'sealed-side-liners');
  for(const side of [-1,1]){
    const q=(mat,points)=>liners.polygon(mat,mirror(points,side));
    q(mats.cladding,[[.69,.418,.89],[.69,.418,-1.836],[.716,.979,-1.836],[.697,.966,.89]]);
    q(mats.fabric,[[.69,.751,.73],[.690,.755,-.72],[.622,.803,-.72],[.625,.816,.68]]);
    q(mats.accent,[[.629,.790,.65],[.625,.777,-.52],[.618,.796,-.52],[.619,.810,.65]]);
    q(mats.fabric,[[.717,.965,-.92],[.715,.965,-1.825],[.546,.847,-1.825],[.550,.847,-.92]]);
    q(mats.black,[[.550,.847,-.92],[.546,.847,-1.825],[.546,.412,-1.825],[.550,.412,-.92]]);
    chamfered(cabin,'inner-door-release',.040,.036,.102,.008,[side*.672,.885,.407],mats.skid);
    link(cabin,'upper-a-pillar-liner',[side*.680,.962,.836],[side*.571,1.488,.235],.038,mats.cladding);
    const hoop=[side*.564,1.478,-.756];
    link(cabin,'rally-cage-main-hoop',[side*.623,.440,-.801],hoop,.037,mats.accent);
    link(cabin,'rally-cage-backstay',hoop,[side*.640,.882,-1.696],.031,mats.accent);
  }
  link(cabin,'rally-cage-roof-crossbar',[-.564,1.478,-.756],[.564,1.478,-.756],.038,mats.accent);
  liners.finish();
  const seats=[];
  for(const back of [false,true])for(const side of [-1,1]){
    const group=region(cabin,(back?'rear-seat-':'rally-bucket-')+side);
    const x=side*(back?.296:.349), z=back?-1.30:-.395, y=back?.506:.482;
    const w=back?.342:.442, h=back?.39:.57;
    chamfered(group,'seat-base',w,.116,back?.36:.507,.028,[x,y+.047,z+.04],mats.fabric);
    const rest=chamfered(group,'contoured-backrest',w,h,.105,.057,[x,y+h*.53,z-.178],mats.fabric);
    rest.rotation.x=.14;
    chamfered(group,'bucket-headrest',back?.174:.241,back?.122:.149,.106,.028,[x,y+h+.051,z-.221],mats.cladding);
    for(const dir of [-1,1]){
      const endX=x+dir*w*.42;
      link(group,'side-bolster',[endX,y+.094,z+.269],[endX,y+.133,z-.138],.060,mats.black,.063);
      link(group,'back-bolster',[endX,y+.118,z-.118],[endX,y+h*.91,z-.151],.058,mats.cladding,.086);
      const beltX=x+dir*w*.23;
      link(group,'shoulder-harness',[beltX,y+h*.98,z-.107],[beltX,y+.150,z-.085],.033,mats.accent,.008);
      link(group,'lap-harness',[beltX,y+.150,z-.085],[x+dir*.045,y+.119,z+.134],.032,mats.accent,.009);
    }
    box(group,'harness-latch',[.081,.025,.059],[x,y+.133,z+.119],mats.skid);
    mergeMeshes(group,{recursive:true});seats.push(group);
  }
  const dash=facets(cabin,'rally-dashboard-skin');
  const profile=[[-.70,1.048,.617],[-.44,1.078,.536],[-.16,1.096,.507],[.19,1.111,.473],[.51,1.118,.504],[.71,1.059,.596]];
  for(let i=1;i<profile.length;i++){
    const a=profile[i-1],b=profile[i];
    const top=([x,y,z])=>[x,y+.014,z+.23], lower=([x,y,z])=>[x,y-.171,z+.05];
    dash.polygon(mats.cladding,[a,b,top(b),top(a)]);
    dash.polygon(mats.black,[lower(a),lower(b),b,a]);
  }
  dash.finish();
  chamfered(cabin,'driver-binnacle',.349,.146,.205,.032,layout.cluster.binnacle,mats.black);
  function screen(name,position,width,height,draw) {
    const display=drawTexture(384,96,draw);
    const mesh=new THREE.Mesh(new THREE.PlaneGeometry(width,height),
      new THREE.MeshBasicMaterial({map:display.texture,toneMapped:false}));
    mesh.name=name;mesh.rotation.y=Math.PI;mesh.position.fromArray(position);cabin.add(mesh);
    return {...display,lastUpdate:-Infinity,label:'KERBSIDE  /  RALLY SPEC',accent:'#83e552'};
  }
  cabin.userData.cockpitDisplay=screen('cockpit-instrument-display',layout.cluster.position,.292,.080,()=>{});
  updateCockpitDisplay(cabin.userData.cockpitDisplay,{speed:0,gear:1,rpm:0});
  chamfered(cabin,'rally-tripmeter-case',.285,.125,.094,.014,[-.091,1.108,.517],mats.black);
  const trip=screen('rally-tripmeter',[-.091,1.112,.468],.257,.091,()=>{});
  cabin.userData.cockpitDisplay.updateExtra=car=>{
    const {context:ctx,canvas,texture}=trip;
    const split=car.setup?.values.frontSplit??50, gas=Math.round((car.throttle??0)*100);
    const km=Math.floor(Math.max(0,car.progress??0)/10)/100;
    const key=`${split}/${gas}/${km}`;
    if(trip.lastKey===key)return;
    trip.lastKey=key;
    ctx.fillStyle='#111b17';ctx.fillRect(0,0,canvas.width,canvas.height);
    ctx.fillStyle='#a5da88';ctx.font='700 20px Arial';
    ctx.fillText(`AWD   F ${split}%  /  R ${100-split}%`,15,24);
    ctx.fillText(`DIST   ${km.toFixed(2)} km`,15,51);
    ctx.fillText(`THROTTLE   ${gas}%`,15,79);
    ctx.fillRect(235,68,1.25*gas,9);
    texture.needsUpdate=true;
  };
  cabin.userData.cockpitDisplay.updateExtra({gear:1});
  chamfered(cabin,'low-rally-tunnel',.224,.241,1.18,.024,[0,.541,.051],mats.cladding);
  chamfered(cabin,'manual-shift-gaiter',.115,.055,.133,.014,[0,.668,.183],mats.black);
  link(cabin,'manual-gear-lever',[0,.675,.182],[0,.837,.218],.023,mats.skid);
  chamfered(cabin,'manual-knob',.060,.060,.064,.019,[0,.847,.217],mats.black);
  const brake=chamfered(cabin,'handbrake',.044,.041,.168,.012,[-.092,.691,-.103],mats.black);
  brake.rotation.x=-.21;
  for(let i=0;i<4;i++){
    const x=-.181+i*.055;
    chamfered(cabin,'rally-switch',.037,.036,.019,.006,[x,.978,.477],mats.skid);
    if(!reduced) link(fine,'toggle-cover',[x,.908,.482],[x,.931,.465],.014,mats.accent);
  }
  for(const [i,x] of [.218,.325,.429].entries()){
    link(cabin,'pedal-arm',[x,.590,.809],[x,.467,.743],.014,mats.black);
    chamfered(cabin,'metal-pedal',i===2?.041:.053,.065,.017,.005,[x,.474,.733],mats.skid);
  }
  const steering=buildSteeringWheel(layout.wheel,{reduced});
  box(steering,'green-centering-mark',[.024,.014,.015],[0,layout.wheel.width*.5-.008,-.014],mats.accent);
  cabin.add(steering);cabin.userData.steering=steering;cabin.userData.eye={...layout.eye};
  const [wx,wy,wz]=layout.wheel.position;
  link(cabin,'steering-column',[wx,wy,wz+.033],[wx,wy-.077,.628],.053,mats.black);
  const mirrorPart=buildInteriorMirror({position:layout.mirrors.centre,mount:layout.mirrorMount});
  cabin.add(mirrorPart.group);mirrors.push({mesh:mirrorPart.surface,region:'centre'});
  mergeMeshes(cabin,{recursive:true,exclude:[...seats,lod,steering,mirrorPart.group,cabin.getObjectByName('cockpit-instrument-display')]});
  mergeMeshes(fine,{recursive:true});
  const pilot=region(cabin,'rally-driver');
  chamfered(pilot,'race-suit',.298,.32,.204,.036,[.350,.992,-.417],mats.fabric);
  const helmet=new THREE.Mesh(new THREE.IcosahedronGeometry(.108,reduced?0:1),mats.cladding);
  helmet.position.set(.344,1.327,-.40);pilot.add(helmet);
  chamfered(pilot,'helmet-visor',.149,.053,.026,.012,[.344,1.344,-.310],mats.black);
  cabin.userData.driver=pilot;cabin.userData.driverBody=pilot;
  return {cabin,lod};
}

// Three staggered rows of closed lugs. One mesh, attached to the wheel's
// existing spin pivot. The tyre radius used by physics is still the lug tip.
function addTread(spin,radius,width,mats,showroom) {
  const detail=new THREE.Group();
  const tread=facets(detail,'staggered-rally-tread');
  const count=showroom?30:22;
  const step=2*Math.PI/count;
  const r0=radius-.028;
  const point=(x,a,r)=>[x,Math.cos(a)*r,Math.sin(a)*r];
  for(let i=0;i<count;i++)for(const row of [-1,0,1]){
    const a=(i+(row===0?.48:row*.17))*step;
    const x=row*width*.267;
    const half=width*(row===0?.112:.107);
    const span=step*(row===0?.328:.348);
    const base=[point(x-half,a-span,r0),point(x+half,a-span*.58,r0),
      point(x+half,a+span,r0),point(x-half,a+span*.58,r0)];
    const top=base.map(([u,y,z])=>[lerp(x,u,.88),y*(radius+.001)/r0,z*(radius+.001)/r0]);
    tread.polygon(row===0?mats.tread:mats.black,top);
    for(let k=0;k<4;k++){
      const n=(k+1)%4;
      tread.polygon(mats.black,[base[k],base[n],top[n],top[k]]);
    }
  }
  tread.finish();
  const lod=new THREE.LOD();
  lod.name='rally-tread-lod';
  lod.addLevel(detail,0);lod.addLevel(new THREE.Group(),showroom?26:15,.12);
  spin.add(lod);
}

export function buildKerbsideTurbo(spec, common, {detail,authoring=false,number=1,showroom=false}={}) {
  const reduced=detail==='reduced', close=showroom||getArtDetailBoost();
  const layout=getCockpitLayout(spec);
  const root=new THREE.Group(),shell=region(root,'kerbside-independent-rally-shell');
  if(authoring) shell.userData.preserveEditableParts=true;
  const mats={
    paint:material(spec.color,'violet-body',.48,.08),
    accent:material(spec.accent,'green-rally-markings',.49,.06),
    black:material(0x0f1117,'impact-plastic',.78),
    cladding:material(0x374151,'reinforced-cladding',.65,.09),
    skid:material(0x909aa9,'brushed-skid-plate',.50,.37),
    fabric:material(0x343c48,'rally-fabric',.89),
    tread:material(0x20242c,'tread-block',.86),
    glint:material(0xe6dcca,'lamp-flutes',.39,.25),
    glass:new THREE.MeshStandardMaterial({name:'tinted-rally-glass',color:0x27364a,opacity:.59,roughness:.20,
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
    innerGlass:new THREE.MeshBasicMaterial({name:'driver-glass',color:0xb1c6de,opacity:.026,
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
    head:common.headlightEmitter,lens:common.redlight,tail:common.tailEmitter,reverse:common.reverseLens,
  };
  for(const mat of [mats.head,mats.lens,mats.tail,mats.reverse])mat.side=THREE.DoubleSide;
  mats.fabric.emissive.set(0x161c22);mats.fabric.emissiveIntensity=.30;
  common.paint=mats.paint;
  buildFlanks(shell,mats,spec,reduced,number);
  const {roof,glass}=upperBody(shell,mats,reduced);
  bumpers(shell,mats,reduced);
  const {wing,pods,lens}=rallyEquipment(shell,mats,reduced);
  const mirrors=[];
  const {cabin,lod}=rallyCabin(shell,mats,layout,reduced,mirrors);
  const cases=[];
  for(const side of [-1,1]){
    const key=side===1?'left':'right',pos=layout.mirrors[key];
    link(shell,'short-mirror-mount',[side*.735,1.001,.715],[pos[0]-side*.038,pos[1]-.028,pos[2]+.056],.031,mats.black,.048);
    const {group,surface}=buildSideMirror({side,position:pos,material:mats.cladding,frameMaterial:mats.black,yaw:.22});
    shell.add(group);cases.push(group);mirrors.push({mesh:surface,region:key});
  }
  mergeMeshes(shell,{recursive:true,exclude:[cabin,roof,glass,wing,pods,...cases]});

  const wheels=[];
  for(const front of [true,false])for(const side of [-1,1]){
    const pivot=region(root,'rally-wheel-pivot');
    const x=side*(front?spec.body.track:1.54)/2,z=spec.phys.wb*.5*(front?1:-1);
    const radius=spec.body.wheelR,width=.25;
    const assembly=wheelAssembly({r:reduced?radius:radius-.013,width,dir:side,spokes:5,caliper:0x535f6a,tyreMaterial:mats.black,rimRatio:.69,
      hubColor:spec.accent,detail:reduced?'reduced':'full',surfaceDetail:false});
    pivot.position.set(x,radius,z);pivot.add(assembly);
    const {spin,discMat}=assembly.userData;
    if(!reduced)addTread(spin,radius,width,mats,close);
    else {
      const hub=new THREE.Mesh(new THREE.CylinderGeometry(.043,.047,.014,8),mats.accent);
      hub.rotation.z=Math.PI/2;hub.position.x=side*.082;spin.add(hub);
    }
    pivot.userData={front,hx:x,hz:z,spin,discMat};wheels.push(pivot);
  }
  return {group:root,shell,cabin,greenhouse:glass,wheels,visualLOD:lod,shellY:0,mirrorSurfaces:mirrors,
    roofPanel:roof,exteriorMirrors:[],handlesNumberDecals:true,auxLights:lens};
}
