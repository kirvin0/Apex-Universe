import * as THREE from '../../vendor/three.module.js';
import { wheelAssembly, updateCockpitDisplay, mergeMeshes } from '../carart.js';
import { region, facets, drawTexture, material, box, link, chamfered } from './mesh-parts.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { buildSideMirror } from './side-mirror.js';
import { buildInteriorMirror } from './interior-mirror.js';
import { buildVeloceRunningGear } from './veloce-running-gear.js';

// Metres, +Z nose, +X driver's side. These sections describe the outer shoulder,
// hood crown, and bodyside, independently of the generic body and the physics collider.
const SECTIONS = [
  // z      half-width  shoulder  crown
  [-2.33,   .768,       .672,     .690],
  [-2.21,   .846,       .744,     .772],
  [-1.95,   .892,       .794,     .812],
  [-1.62,   .922,       .825,     .848],
  [-1.35,   .930,       .846,     .869],
  [-1.02,   .897,       .835,     .852],
  [-.55,    .849,       .805,     .840],
  [ .18,    .831,       .803,     .840],
  [ .89,    .866,       .818,     .830],
  [ 1.08,   .906,       .852,     .825],
  [ 1.35,   .930,       .864,     .790],
  [ 1.60,   .914,       .806,     .730],
  [ 1.88,   .876,       .705,     .648],
  [ 2.12,   .818,       .600,     .575],
  [ 2.31,   .734,       .523,     .535],
];

const lerp = THREE.MathUtils.lerp;
const front = 2.31, rear = -2.33;
const ARCH = .416;
const SILL = .175;

function sampleSection(z) {
  const n = SECTIONS.findIndex(row => row[0] >= z - 1e-7);
  if (n <= 0) return SECTIONS[n === 0 ? 0 : SECTIONS.length - 1].slice(1);
  const a = SECTIONS[n - 1], b = SECTIONS[n];
  const u = (z - a[0]) / (b[0] - a[0]);
  // Monotone slopes keep the measured maximum width and the shoulder above the tyre.
  const slope = (i,k) => {
    const lo=SECTIONS[Math.max(i-1,0)], mid=SECTIONS[i], hi=SECTIONS[Math.min(i+1,SECTIONS.length-1)];
    const incoming=(mid[k]-lo[k])/(mid[0]-lo[0]), outgoing=(hi[k]-mid[k])/(hi[0]-mid[0]);
    if(i===0)return outgoing;
    if(i===SECTIONS.length-1)return incoming;
    return incoming*outgoing>0 ? 2*incoming*outgoing/(incoming+outgoing) : 0;
  };
  const h=b[0]-a[0],v=1-u;
  return [1,2,3].map(k=>v*v*(1+2*u)*a[k]+u*u*(3-2*u)*b[k]
    +h*u*v*(v*slope(n-1,k)-u*slope(n,k)));
}

// Shared sampling keeps bonnet and quarter skins welded to the sill and fender rails.
function panelStations(reduced) {
  const stations=[SECTIONS[0][0]];
  for(let i=1;i<SECTIONS.length;i++) {
    const a=SECTIONS[i-1][0], b=SECTIONS[i][0];
    const count=Math.ceil((b-a)/(reduced?.20:.085));
    for(let j=1;j<=count;j++)stations.push(j===count?b:lerp(a,b,j/count));
  }
  return stations;
}

function badgeMap(num, side) {
  // UV axes point forward-to-rear and ground-to-roof on both sides. Draw text
  // in the physical reading direction of each door and map it to each panel.
  return drawTexture(1024, 256, (ctx, w, h) => {
    const X = z => (front - z) / (front - rear) * w;
    const Y = y => (1 - y) * h;
    const shape = (points, color) => {
      ctx.beginPath();
      for (const [i, [z, y]] of points.entries()) {
        if (!i) ctx.moveTo(X(z), Y(y));
        else ctx.lineTo(X(z), Y(y));
      }
      ctx.closePath();
      ctx.fillStyle = color;
      ctx.fill();
    };
    shape([[.92,.40],[.60,.54],[-.96,.65],[-1.64,.61],[-1.88,.55],[-1.51,.48],[.51,.34]], '#edf0f3');
    shape([[.87,.34],[.50,.44],[-1.11,.56],[-1.78,.52],[-1.57,.37],[.51,.29]], '#aeb9c8');
    shape([[.78,.285],[.40,.38],[-1.06,.46],[-1.73,.455],[-1.58,.295],[.55,.24]], '#242d3b');
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.lineWidth = 1.7;
    ctx.strokeStyle = '#450a18';
    ctx.beginPath();
    for (const [i,[z,y]] of [[.77,.794],[.72,.36],[.60,.264],[-.75,.264],[-.93,.37],[-.94,.804]].entries()) {
      if (!i) ctx.moveTo(X(z),Y(y)); else ctx.lineTo(X(z),Y(y));
    }
    ctx.stroke();
    const number = String(num);
    const at = X(.03);
    ctx.save();
    ctx.translate(at, Y(.53));
    ctx.scale(side, 1);
    ctx.fillStyle = '#111821';
    ctx.strokeStyle = '#f6f7f8';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(-44,-59);ctx.lineTo(40,-59);ctx.lineTo(45,55);ctx.lineTo(-42,55);ctx.closePath();
    ctx.fill();ctx.stroke();
    ctx.fillStyle = '#fff';
    ctx.textAlign = 'center';
    ctx.font = '700 11px Arial';ctx.fillText('GRAND PRIX',0,-44);
    ctx.font = 'italic 800 71px Arial';ctx.fillText(number,-1,30);
    ctx.font = '700 9px Arial';ctx.fillText('FACTORY STUDIO',0,46);
    ctx.restore();
    ctx.save();
    ctx.translate(X(-.60), Y(.375));ctx.scale(side,1);
    ctx.fillStyle='#f4f5f9';ctx.textAlign='center';ctx.font='italic 800 25px Arial';ctx.fillText('APEX',0,0);
    ctx.restore();
  }).texture;
}

// Average only adjoining painted vertices. Keeping each construction region
// separate retains the shut lines and sharp returns at the sill and wheel lips.
function finishPressedSkin(parent,faceter,name,materials) {
  faceter.finish();
  const meshes=parent.children.filter(node=>node.isMesh&&node.name.startsWith(name+'-')&&materials.includes(node.material));
  const sums=new Map();
  const positionKey=(attribute,i)=>[attribute.getX(i),attribute.getY(i),attribute.getZ(i)].map(v=>Math.round(v*1e5)).join(',');
  for(const mesh of meshes){
    const {position,normal}=mesh.geometry.attributes;
    for(let i=0;i<position.count;i++){
      const key=positionKey(position,i);
      const sum=sums.get(key)||new THREE.Vector3();
      sum.x+=normal.getX(i);sum.y+=normal.getY(i);sum.z+=normal.getZ(i);sums.set(key,sum);
    }
  }
  for(const sum of sums.values())sum.normalize();
  for(const mesh of meshes){
    const {position,normal}=mesh.geometry.attributes;
    for(let i=0;i<position.count;i++){
      const n=sums.get(positionKey(position,i));normal.setXYZ(i,n.x,n.y,n.z);
    }
  }
}

function buildBodyside(shell, spec, mats, reduced, number) {
  const skin = facets(shell, 'formed-flank');
  const well = facets(shell, 'wheelhouse');
  const axle = spec.phys.wb / 2;
  const stations = new Set(panelStations(reduced));
  const steps = reduced ? 10 : 18;
  for (const at of [-axle, axle]) {
    stations.add(at - ARCH - .009);
    stations.add(at + ARCH + .009);
    for (let i = 0; i <= steps; i++) stations.add(at + ARCH * Math.cos(i * Math.PI / steps));
  }
  const zs = [...stations].sort((a, b) => a-b);
  const datum = spec.body.wheelR - .019;
  const bottom = z => {
    const d = Math.abs(Math.abs(z) - axle);
    return d <= ARCH + 1e-8 ? datum + Math.sqrt(Math.max(0, ARCH ** 2 - d ** 2)) : SILL;
  };
  for (const side of [1, -1]) {
    const graphic = new THREE.MeshStandardMaterial({
      name: side === 1 ? 'driver-door-print' : 'passenger-door-print',
      map: badgeMap(number, side), roughness: .62, transparent: true,
      side: THREE.DoubleSide, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2,
      polygonOffsetUnits: -2, forceSinglePass: true,
    });
    const rails = z => {
      const [w, y] = sampleSection(z), cut = bottom(z);
      const arch = cut > SILL;
      const flank = Math.min(.92, w - (arch ? .005 : .065));
      const upper = Math.max(cut + .027, y - .072);
      const rocker=arch?0:.017, belly=arch?0:.013;
      return [[side*flank,cut,z],
        [side*(lerp(flank,w,.14)-rocker),lerp(cut,upper,.16),z],
        [side*(lerp(flank,w,.47)-belly),lerp(cut,upper,.53),z],
        [side*(w-.003),lerp(cut,upper,.89),z],[side*w,upper,z],
        [side*(w-.006),lerp(upper,y,.62),z],[side*(w-.023),y,z]];
    };
    for (let j = 1; j < zs.length; j++) {
      const za=zs[j-1], zb=zs[j], a=rails(za), b=rails(zb);
      for (let i = 0; i < a.length-1; i++) {
        const q = side === 1 ? [a[i],a[i+1],b[i+1],b[i]] : [a[i],b[i],b[i+1],a[i+1]];
        skin.polygon(mats.paint,q);
        if (zb > -1.94 && za < 1.02) {
          skin.polygon(graphic,q.map(p=>[p[0]+side*.0011,p[1],p[2]]),
            q.map(p=>[(front-p[2])/(front-rear),p[1]]));
        }
      }
      const midpoint = (za + zb)/2;
      const inArch = Math.abs(Math.abs(midpoint)-axle) < ARCH;
      const ax = a[0], bx = b[0];
      well.polygon(inArch ? mats.well : mats.trim,
        [ax,bx,[side*(inArch?.55:.72),bx[1]-.008,zb],[side*(inArch?.55:.72),ax[1]-.008,za]]);
      if (inArch) {
        // A thin formed fender edge follows the actual cutout, including its concave upper arc.
        const lip = p => [p[0]-side*.006,p[1]+.017,p[2]];
        well.polygon(mats.fender,[ax,bx,lip(bx),lip(ax)]);
        well.polygon(mats.well,[[side*.55,ax[1]-.008,za],[side*.55,bx[1]-.008,zb],
          [side*.55,.138,zb],[side*.55,.138,za]]);
      }
    }
    const sill=facets(shell,'side-aero-sill');
    const a=[side*.886,.166,.91],b=[side*.888,.166,-.93],c=[side*.86,.247,-.90],d=[side*.848,.224,.88];
    sill.polygon(mats.trim,[a,b,c,d]);
    sill.polygon(mats.well,[a,[side*.74,.143,.91],[side*.74,.143,-.93],b]);
    sill.finish();
    // Seat both the recessed escutcheon and the pull on the sloping door skin.
    const handleRail=rails(-.70);
    const middle=handleRail.findLast(p=>p[1]<=.764),belt=handleRail[handleRail.indexOf(middle)+1];
    const handleX=lerp(middle[0],belt[0],(.764-middle[1])/(belt[1]-middle[1]));
    const pocket=chamfered(shell,'recessed-handle-pocket',.166,.038,.009,.009,[handleX,.764,-.70],mats.well);
    pocket.rotation.y=side*Math.PI/2;
    const pull=chamfered(shell,'flush-door-handle',.134,.024,.012,.006,[handleX+side*.005,.764,-.70],mats.fender);
    pull.rotation.y=pocket.rotation.y;
  }
  finishPressedSkin(shell,skin,'formed-flank',[mats.paint]);
  well.finish();
}

function buildUpperBody(shell, mats, reduced) {
  const roof = region(shell,'coupe-roof');
  const glazing = region(shell,'veloce-glazing');
  const outer = region(glazing,'exterior-coupe-glass');
  const inner = region(glazing,'faint-inner-windscreen');
  glazing.userData.exteriorCanopy=outer;
  glazing.userData.frontGlass=inner;
  const steel=facets(shell,'hood-and-quarters');
  const canopy=facets(roof,'painted-roof');
  const glass=facets(outer,'window');
  const frontLip = [.742,.833,.89], windTop=[.591,1.264,.215];
  const roofRear=[.598,1.241,-.965], rearLip=[.766,.867,-1.67];
  const reflect = (v, side) => [v[0]*side,v[1],v[2]];
  const sections = panelStations(reduced);
  const topPoint = (z,u) => {
    const [width,shoulder,crown]=sampleSection(z);
    const x = Math.abs(u);
    // Crown and fender rise meet tangentially at the bonnet valley.
    const t=Math.min(x/.56,1), f=THREE.MathUtils.clamp((x-.56)/.44,0,1);
    const y=crown-.022*t*t*(3-2*t)+(shoulder-crown+.022)*f*f*(3-2*f);
    return [u*(width-.023),y,z];
  };
  const bands = [-1,-.93,-.85,-.78,-.68,-.56,-.42,-.29,-.275,-.258,-.12,-.018,.018,.12,.258,.275,.29,.42,.56,.68,.78,.85,.93,1];
  const striped = (faceter, from, to, point, reverse = false) => {
    for(let i=1;i<bands.length;i++) {
      const a=bands[i-1],b=bands[i],u=Math.abs((a+b)/2);
      const mat=u>.018&&u<.258 || u>.275&&u<.29 ? mats.white : mats.paint;
      const q=[point(from,a),point(from,b),point(to,b),point(to,a)];
      faceter.polygon(mat,reverse?q.reverse():q);
    }
  };
  for(let i=1;i<sections.length;i++) {
    const a=sections[i-1],b=sections[i];
    if(a>=.89 || b<=-1.62) {
      if(b<=-2.21) steel.polygon(mats.paint,[topPoint(a,1),topPoint(a,-1),topPoint(b,-1),topPoint(b,1)]);
      else striped(steel,a,b,topPoint,true);
    } else {
      for(const side of [-1,1]) {
        const belt=z=>{
          const t=(z+1.62)/2.51, width=lerp(rearLip[0],frontLip[0],t);
          return [side*width,lerp(rearLip[1],frontLip[1],t),z];
        };
        steel.polygon(mats.paint,[topPoint(a,side),belt(a),belt(b),topPoint(b,side)]);
      }
    }
  }
  // Blades follow the underlying hood planes so they read as formed vents.
  for(const side of [-1,1]) {
    for(const [a,b] of [[1.51,1.60],[1.60,1.77]]) {
      const point=(z,u)=>{const p=topPoint(z,side*u);p[1]+=.003;return p;};
      steel.polygon(mats.well,[point(a,.76),point(b,.75),point(b,.80),point(a,.817)]);
    }
  }
  if(!reduced)for(const side of [-1,1]){
    // Each louvre foot ends on the bonnet, with a lifted trailing edge catching grazing light.
    for(const z of [1.545,1.605,1.665,1.725]){
      const blade=(depth,u,lift)=>{const p=topPoint(z+depth,side*u);p[1]+=lift;return p;};
      steel.polygon(mats.satin,[blade(0,.758,.004),blade(0,.799,.004),blade(-.021,.801,.013),blade(-.021,.759,.013)]);
      steel.polygon(mats.trim,[blade(-.021,.759,.013),blade(-.021,.801,.013),blade(-.021,.801,.003),blade(-.021,.759,.003)]);
    }
  }
  // Blend the windscreen and rear window seats into the actual upper body edge.
  steel.polygon(mats.paint,[topPoint(.89,-1),topPoint(.89,1),frontLip,reflect(frontLip,-1)]);
  steel.polygon(mats.paint,[topPoint(-1.62,1),topPoint(-1.62,-1),reflect(rearLip,-1),rearLip]);

  const roofSections=[[.215,.591,1.264,1.293],[.035,.608,1.294,1.320],[-.36,.616,1.291,1.318],[-.73,.608,1.270,1.297],[-.965,.598,1.241,1.269]];
  const roofPoint = (s,u)=>[s[1]*u,lerp(s[3],s[2],Math.abs(u)**2),s[0]];
  for(let i=1;i<roofSections.length;i++) striped(canopy,roofSections[i-1],roofSections[i],roofPoint);
  // Headers close the crescent between the crowned metal roof and flat glass
  // top edges, including the central area seen from the driver's seat.
  for(const s of [roofSections[0],roofSections[roofSections.length-1]]) {
    for(let i=1;i<bands.length;i++){
      const a=roofPoint(s,bands[i-1]), b=roofPoint(s,bands[i]);
      const lower=p=>[p[0],s[2]-.003,p[2]+(s[0]>0?.003:-.003)];
      canopy.polygon(mats.trim,[a,b,lower(b),lower(a)]);
    }
  }
  const liner = facets(roof,'closed-headlining');
  for(let i=1;i<roofSections.length;i++){
    const a=roofSections[i-1],b=roofSections[i];
    liner.polygon(mats.leather, [[-a[1],a[2]-.017,a[0]],[a[1],a[2]-.017,a[0]],[b[1],b[2]-.017,b[0]],[-b[1],b[2]-.017,b[0]]]);
  }
  const windscreen=[reflect(frontLip,-1),frontLip,windTop,reflect(windTop,-1)];
  glass.polygon(mats.glass,windscreen);
  glass.polygon(mats.glass,[roofRear,reflect(roofRear,-1),reflect(rearLip,-1),rearLip]);
  const inside=facets(inner,'clear-windshield');
  inside.polygon(mats.innerGlass,windscreen);
  for(const side of [-1,1]) {
    const bottomB=[.753,.854,-.76], topB=[.606,1.261,-.755];
    const quarter=[.763,.861,-1.39], quarterTop=[.609,1.248,-.892];
    const q=points=>points.map(p=>reflect(p,side));
    glass.polygon(mats.glass,q([frontLip,windTop,topB,bottomB]));
    glass.polygon(mats.glass,q([bottomB,topB,quarterTop,quarter]));
    // The sail is continuous painted sheet down to the shoulder. Leave the
    // quarter-light clear forward of its dedicated channel.
    steel.polygon(mats.paint,q([topB,roofRear,quarterTop]));
    steel.polygon(mats.paint,q([quarterTop,roofRear,rearLip,quarter]));
    link(shell,'quarter-light-rear-seal',...q([quarterTop,quarter]),.019,mats.trim,.018);
    link(shell,'quarter-light-top-run',...q([topB,quarterTop]),.017,mats.trim,.018);
    link(shell,'rear-screen-bonding',...q([rearLip,roofRear]),.025,mats.trim,.026);
    link(shell,'windscreen-a-pillar',...q([frontLip,windTop]),.041,mats.trim,.046);
    link(shell,'slim-b-pillar',...q([bottomB,topB]),.037,mats.trim,.052);
    link(shell,'lower-glass-seal',...q([frontLip,rearLip]),.019,mats.trim);
    if(!reduced){
      link(shell,'window-belt-satin-trim',...q([[.745,.824,.87],[.764,.858,-1.65]]),.007,mats.satin);
    }
    for(let i=1;i<roofSections.length;i++) {
      const a=roofSections[i-1],b=roofSections[i];
      const left=[side*a[1],a[2],a[0]],right=[side*b[1],b[2],b[0]];
      canopy.polygon(mats.paint,[left,right,[right[0]*.98,right[1]-.027,right[2]],[left[0]*.98,left[1]-.027,left[2]]]);
    }
  }
  finishPressedSkin(shell,steel,'hood-and-quarters',[mats.paint,mats.white]);
  finishPressedSkin(roof,canopy,'painted-roof',[mats.paint,mats.white]);
  glass.finish();liner.finish();inside.finish();
  return { roof, glazing };
}

function forgedAlloy(mats,r,width,side,reduced) {
  const wheel=new THREE.Group(),spokes=facets(wheel,'forged-five-spoke');
  const slices=reduced?36:64;
  // A turned drop-centre barrel, outer bead and machined rim in one revolved section.
  const barrel=new THREE.Mesh(new THREE.LatheGeometry([
    [.98,-.45],[.96,-.40],[.91,-.32],[.89,.14],[.92,.26],[.94,.39],
    [.99,.45],[1.01,.41],[1.00,.34],[.97,.20],[1.00,-.44],[.98,-.45]
  ].map(([radial,axial])=>new THREE.Vector2(radial*r,axial*width)),slices),mats.satin);
  barrel.rotation.z=-side*Math.PI/2;wheel.add(barrel);
  const turn=(angle,axial,radial,tangent)=>[side*axial,radial*Math.cos(angle)-tangent*Math.sin(angle),radial*Math.sin(angle)+tangent*Math.cos(angle)];
  for(let i=0;i<5;i++){
    const angle=i*2*Math.PI/5;
    for(const hand of [-1,1]){
      // Split the forged rib above the bolt circle. The sloping bright facet and
      // shaded flank are surfaces of one casting, rather than stacked decals.
      const rows=[[.19,0,.095,.22],[.37,.047,.074,.18],[.64,.108,.052,.25],[.95,.182,.060,.40]].map(([d,t,h,ax])=>{
        const center=t*r*hand,half=h*r,depth=ax*width;
        return [[center-half,depth-.018],[center-half*.70,depth],[center+half*.66,depth+.001],
          [center+half,depth-.012],[center+half*.78,depth-.033],[center-half*.85,depth-.035]]
          .map(([shift,x])=>turn(angle,x,d*r,shift));
      });
      for(let j=1;j<rows.length;j++)for(let k=0;k<6;k++){
        const next=(k+1)%6;
        const q=[rows[j-1][k],rows[j][k],rows[j][next],rows[j-1][next]];
        spokes.polygon(k===1?mats.silver:mats.satin,side>0?q:q.reverse());
      }
    }
  }
  const hub=(name,x,rad,depth,mat,count,cy=0,cz=0)=>{
    const mesh=new THREE.Mesh(new THREE.CylinderGeometry(rad,rad,depth,count),mat);
    mesh.name=name;mesh.rotation.z=Math.PI/2;mesh.position.set(side*x,cy,cz);wheel.add(mesh);
  };
  hub('machined-bolt-flange',width*.16,r*.285,.035,mats.satin,30);
  hub('centre-cap',width*.25,r*.126,.012,mats.trim,24);
  if(!reduced)for(let i=0;i<5;i++){
    const a=(i+.5)*2*Math.PI/5,y=Math.cos(a)*r*.20,z=Math.sin(a)*r*.20;
    hub('bolt-seat',width*.225,r*.051,.012,mats.well,12,y,z);
    hub('wheel-nut',width*.265,r*.035,.014,mats.silver,6,y,z);
  }
  spokes.finish();mergeMeshes(wheel,{recursive:true});
  return wheel;
}

function buildWipers(shell,mats) {
  const slope=(1.264-.833)/(.89-.215);
  const unit=Math.hypot(1,slope);
  const normal=[0,1/unit,slope/unit];
  const point=(x,z,clearance)=>[x,.833+(.89-z)*slope+normal[1]*clearance,z+normal[2]*clearance];
  return [-.66,.012].map((x,i)=>{
    const anchor=point(x,.875,.009),pivot=region(shell,i?'driver-screen-wiper':'passenger-screen-wiper');
    pivot.position.fromArray(anchor);
    pivot.userData.native_cockpit_role=i?'wiper_left':'wiper_right';
    pivot.userData.cockpit_axis=normal;
    const local=(dx,z,clearance)=>point(x+dx,z,clearance).map((v,k)=>v-anchor[k]);
    link(shell,'wiper-spindle',point(x,.875,-.013),anchor,.021,mats.trim);
    link(pivot,'articulated-wiper-arm',[0,0,0],local(.30,.811,.011),.012,mats.trim);
    link(pivot,'blade-carrier',local(.16,.817,.010),local(.465,.803,.010),.012,mats.satin);
    link(pivot,'windscreen-squeegee',local(.062,.821,.004),local(.56,.798,.004),.008,mats.well);
    return pivot;
  });
}

function buildFascias(shell, mats, reduced) {
  const nose=region(shell,'veloce-front-fascia'), tail=region(shell,'veloce-rear-fascia');
  const nf=facets(nose,'front-panel'), tf=facets(tail,'rear-panel');
  const face=(faceter,mat,points)=>faceter.polygon(mat,points);
  const mirror=(q, side)=>q.map(([x,y,z])=>[side*x,y,z]);
  const wordmark=(text,y,z,width,height)=>{
    const {texture}=drawTexture(256,64,(ctx,w,h)=>{
      ctx.fillStyle='#f4f6fa';ctx.font='italic 800 42px Arial';ctx.textAlign='center';ctx.fillText(text,w/2,h*.75);
    });
    const mesh=new THREE.Mesh(new THREE.PlaneGeometry(width,height),
      new THREE.MeshBasicMaterial({map:texture,transparent:true,depthWrite:false}));
    mesh.name='rear-apex-emblem';mesh.rotation.y=Math.PI;mesh.position.set(0,y,z);tail.add(mesh);
  };
  const intake=[[-.53,.215,2.28],[.53,.215,2.28],[.427,.401,2.296],[-.427,.401,2.296]];
  face(nf,mats.well,intake);
  if(!reduced) {
    const {texture}=drawTexture(256,96,(ctx,w,h)=>{
      ctx.fillStyle='#13171d';ctx.fillRect(0,0,w,h);
      ctx.strokeStyle='#424852';ctx.lineWidth=1.3;
      for(let y=0;y<h+10;y+=9)for(let x=-8;x<w+12;x+=13) {
        const cx=x+((y/9)%2)*6.5;
        ctx.beginPath();
        for(let i=0;i<6;i++) {
          const a=(i+.5)*Math.PI/3,px=cx+Math.cos(a)*5.7,py=y+Math.sin(a)*4.5;
          if(!i)ctx.moveTo(px,py);else ctx.lineTo(px,py);
        }
        ctx.closePath();ctx.stroke();
      }
    });
    const grille=new THREE.MeshStandardMaterial({name:'honeycomb-grille',map:texture,
      side:THREE.DoubleSide,roughness:.9,polygonOffset:true,polygonOffsetFactor:-1});
    nf.polygon(grille,intake.map(([x,y,z])=>[x,y,z+.002]),[[0,0],[1,0],[.92,1],[.08,1]]);
  }
  face(nf,mats.trim,[[-.582,.19,2.307],[.582,.19,2.307],[.53,.215,2.28],[-.53,.215,2.28]]);
  face(nf,mats.paint,[[-.427,.401,2.296],[.427,.401,2.296],[.472,.464,2.302],[-.472,.464,2.302]]);
  face(nf,mats.paint,[[-.472,.464,2.302],[.472,.464,2.302],[.51,.531,2.31],[-.51,.531,2.31]]);
  const frontEdge=[[-.74,.156,2.263],[-.63,.149,2.31],[.63,.149,2.31],[.74,.156,2.263]];
  const splitterBack=[[-.83,.162,2.11],[.83,.162,2.11]];
  face(nf,mats.trim,[...frontEdge,...splitterBack.reverse()]);
  for(let i=1;i<frontEdge.length;i++){
    const a=frontEdge[i-1],b=frontEdge[i];
    face(nf,mats.well,[a,b,[b[0],b[1]-.026,b[2]],[a[0],a[1]-.026,a[2]]]);
  }
  face(nf,mats.trim,[[-.61,.146,2.31],[.61,.146,2.31],[.582,.19,2.307],[-.582,.19,2.307]]);

  const rearEdge=[[-.765,.164,-2.29],[.765,.164,-2.29],[.79,.266,-2.20],[-.79,.266,-2.20]];
  face(tf,mats.trim,rearEdge);
  face(tf,mats.well,[[-.67,.174,-2.318],[.67,.174,-2.318],[.62,.395,-2.31],[-.62,.395,-2.31]]);
  face(tf,mats.paint,[[-.64,.384,-2.305],[.64,.384,-2.305],[.807,.510,-2.301],[-.807,.510,-2.301]]);
  face(tf,mats.paint,[[-.807,.510,-2.301],[.807,.510,-2.301],[.792,.585,-2.329],[-.792,.585,-2.329]]);
  face(tf,mats.trim,[[-.788,.585,-2.329],[.788,.585,-2.329],[.755,.708,-2.312],[-.755,.708,-2.312]]);
  face(tf,mats.paint,[[-.755,.708,-2.312],[.755,.708,-2.312],[.820,.752,-2.205],[-.820,.752,-2.205]]);
  for(const side of [-1,1]) {
    const part=(faceter, mat, points)=>face(faceter,mat,mirror(points,side));
    part(nf,mats.trim,[[.53,.215,2.28],[.582,.19,2.307],[.472,.464,2.302],[.427,.401,2.296]]);
    part(nf,mats.paint,[[.582,.19,2.307],[.752,.185,2.246],[.832,.355,2.125],[.702,.455,2.28],[.472,.464,2.302]]);
    part(nf,mats.fender,[[.702,.455,2.28],[.832,.355,2.125],[.820,.591,2.12],[.718,.527,2.31]]);
    part(nf,mats.trim,[[.609,.22,2.296],[.748,.23,2.248],[.774,.338,2.202],[.66,.334,2.281]]);
    // Slim tapered lamp recess, bevelled silver liner and distinct phosphor guide.
    const lamp=(mat,q)=>part(nf,mat,q.map(([x,y,z])=>[x,y,z+.009]));
    lamp(mats.well,[[.398,.466,2.304],[.718,.452,2.297],[.774,.520,2.267],[.443,.536,2.306]]);
    lamp(mats.satin,[[.425,.479,2.308],[.707,.470,2.302],[.746,.507,2.281],[.447,.519,2.31]]);
    lamp(mats.head,[[.436,.486,2.310],[.705,.478,2.306],[.726,.499,2.294],[.451,.511,2.312]]);
    lamp(mats.indicator,[[.714,.478,2.305],[.730,.480,2.298],[.742,.502,2.283],[.729,.503,2.291]]);
    part(nf,mats.paint,[[.718,.527,2.31],[.711,.523,2.31],[.794,.599,2.12],[.820,.591,2.12]]);
    part(nf,mats.trim,[[.752,.185,2.246],[.832,.355,2.125],[.820,.162,2.111],[.736,.155,2.263]]);

    part(tf,mats.paint,[[.64,.384,-2.305],[.807,.510,-2.301],[.845,.484,-2.212],[.835,.30,-2.211],[.738,.208,-2.271]]);
    part(tf,mats.fender,[[.788,.585,-2.329],[.807,.510,-2.301],[.845,.484,-2.212],[.846,.744,-2.21],[.755,.708,-2.312]]);
    part(tf,mats.redLens,[[.275,.612,-2.331],[.755,.596,-2.331],[.771,.668,-2.323],[.277,.677,-2.324]]);
    part(tf,mats.tail,[[.297,.631,-2.333],[.743,.615,-2.333],[.752,.645,-2.328],[.300,.655,-2.328]]);
    if(!reduced){
      // Optical dividers sit inside each light guide, following its taper.
      for(let n=1;n<=6;n++){
        const t=n/7, x=lerp(.297,.743,t), y=lerp(.631,.615,t);
        const topX=lerp(.300,.752,t), topY=lerp(.655,.645,t);
        part(tf,mats.redLens,[[x,y,-2.334],[x+.004,y,-2.334],[topX+.004,topY,-2.330],[topX,topY,-2.330]]);
      }
      for(const t of [.24,.49,.74]){
        const left=[lerp(.609,.66,t),lerp(.22,.334,t),lerp(2.296,2.281,t)+.003];
        const right=[lerp(.748,.774,t),lerp(.23,.338,t),lerp(2.248,2.202,t)+.003];
        part(nf,mats.satin,[left,right,[right[0],right[1]+.006,right[2]+.001],[left[0],left[1]+.006,left[2]+.001]]);
      }
    }
    part(tf,mats.indicator,[[.503,.616,-2.334],[.698,.608,-2.334],[.700,.613,-2.334],[.504,.621,-2.334]]);
    part(tf,mats.reverse,[[.715,.565,-2.331],[.758,.562,-2.33],[.764,.573,-2.33],[.720,.579,-2.331]]);
  }
  nf.finish();tf.finish();
  // Physical diffuser fins and one inset central rectangular exhaust.
  for (const x of [-.54,-.31,.31,.54]) {
    const vane=box(tail,'diffuser-vane',[.028,.15,.27],[x,.232,-2.19],mats.trim);
    vane.rotation.x=-.18;
  }
  chamfered(tail,'exhaust-brushed-surround',.248,.114,.056,.016,[0,.309,-2.302],mats.silver);
  chamfered(tail,'exhaust-dark-outlet',.187,.062,.057,.009,[0,.309,-2.316],mats.well);
  wordmark('APEX',.645,-2.336,.237,.057);
}

function buildWing(shell, mats) {
  const wing=region(shell,'swept-gt-wing');
  const blade=facets(wing,'closed-wing-blade');
  // A closed aerofoil with tapered end profiles, in metre coordinates.
  const foil=[
    [[-.855,1.221,-1.80],[-.855,1.242,-1.99],[-.855,1.221,-2.112],[-.855,1.202,-1.99]],
    [[-.57,1.234,-1.775],[-.57,1.264,-2.00],[-.57,1.239,-2.136],[-.57,1.211,-1.98]],
    [[ .57,1.234,-1.775],[ .57,1.264,-2.00],[ .57,1.239,-2.136],[ .57,1.211,-1.98]],
    [[ .855,1.221,-1.80],[ .855,1.242,-1.99],[ .855,1.221,-2.112],[ .855,1.202,-1.99]],
  ].map(row=>row.map(([x,y,z])=>[x,y-.067,z]));
  for(let i=1;i<foil.length;i++)for(let j=0;j<4;j++) {
    const k=(j+1)%4;
    blade.polygon(j<2?mats.satin:mats.trim,[foil[i-1][k],foil[i-1][j],foil[i][j],foil[i][k]]);
  }
  blade.polygon(mats.trim,foil[0]);blade.polygon(mats.trim,foil[3]);
  for (const side of [-1,1]) {
    chamfered(wing,'wing-pedestal-shoe',.103,.023,.166,.009,[side*.58,.803,-1.91],mats.trim);
    for(const dz of [-.055,.055]){
      const fastener=new THREE.Mesh(new THREE.CylinderGeometry(.009,.009,.005,6),mats.silver);
      fastener.position.set(side*.58,.816,-1.91+dz);wing.add(fastener);
    }
    const upright=[[-1.968,.802],[-1.857,.802],[-1.983,1.151],[-2.080,1.151]];
    const web=(u,offset)=>[side*(lerp(.58,.61,(u[1]-.802)/.349)+offset),u[1],u[0]];
    const inner=upright.map(u=>web(u,-.011)),outer=upright.map(u=>web(u,.011));
    blade.polygon(mats.satin,outer);blade.polygon(mats.trim,inner.slice().reverse());
    for(let i=0;i<4;i++){const j=(i+1)%4;blade.polygon(mats.satin,[outer[i],inner[i],inner[j],outer[j]]);}
    const end=chamfered(wing,'wing-tip-cap',.035,.071,.279,.013,[side*.855,1.159,-1.966],mats.trim);
    end.rotation.x=-.06;
  }
  blade.finish();
  mergeMeshes(wing,{recursive:true});
  return wing;
}

// Cross sections use the same right-handed coordinates as the shell and driver eye.
function cabinTube(parent, name, points, radius, mat, closed = false, segments = 16) {
  const curve = new THREE.CatmullRomCurve3(points.map(p => new THREE.Vector3(...p)), closed);
  const mesh = new THREE.Mesh(new THREE.TubeGeometry(curve, segments, radius, 8, closed), mat);
  mesh.name = name;
  mesh.castShadow = true;
  parent.add(mesh);
  return mesh;
}

// Straight lengths with tangent bends. Every bend stays within the convex hull
// of its surveyed joints, including the two knees directly below the roof.
function buildCageRail(parent, points, mat) {
  const knots=points.map(p=>new THREE.Vector3(...p)), path=new THREE.CurvePath();
  let from=knots[0];
  for(let i=1;i<knots.length-1;i++){
    const p=knots[i],before=p.clone().lerp(knots[i-1],.045/p.distanceTo(knots[i-1]));
    const after=p.clone().lerp(knots[i+1],.045/p.distanceTo(knots[i+1]));
    path.add(new THREE.LineCurve3(from,before));
    path.add(new THREE.QuadraticBezierCurve3(before,p,after));from=after;
  }
  path.add(new THREE.LineCurve3(from,knots.at(-1)));
  const mesh=new THREE.Mesh(new THREE.TubeGeometry(path,96,.020,10),mat);
  mesh.name='bent-roll-cage-side-rail';mesh.castShadow=true;parent.add(mesh);
}

// A closed bucket follows the width of the hips, ribs, shoulders and head.
// Each row gives height, half width, back depth, center padding and cheek depth.
function buildBucket(group,x,z,mats,reduced) {
  const rows=[
    [.424,.150,-.214,-.062,.011],[.444,.194,-.228,-.053,.054],
    [.490,.204,-.229,-.065,.068],[.545,.194,-.233,-.084,.066],
    [.630,.177,-.238,-.111,.058],[.729,.185,-.246,-.125,.060],
    [.805,.213,-.259,-.145,.066],[.844,.211,-.264,-.152,.057],
    [.874,.171,-.268,-.166,.043],[.900,.118,-.277,-.183,.032],
    [.988,.107,-.295,-.200,.022],[1.005,.089,-.295,-.202,.011]
  ];
  function loft(name,rows,surface,mat,indexAxis){
    const n=reduced?20:40,pos=[],indices=[],uv=[];
    rows.forEach((r,i)=>{
      for(let j=0;j<n;j++){const p=surface(r,2*Math.PI*j/n);pos.push(...p);uv.push(p[0]*6,(p[1]+p[2])*6);}
      if(i)for(let j=0;j<n;j++){const k=(j+1)%n,a=(i-1)*n+j,b=(i-1)*n+k;indices.push(a,b,b+n,a,b+n,a+n);}
    });
    for(const [i,reverse] of [[0,true],[rows.length-1,false]]){
      const center=[0,0,0],start=i*n;
      for(let j=0;j<n;j++)for(let c=0;c<3;c++)center[c]+=pos[3*(start+j)+c]/n;
      const cap=pos.length/3;pos.push(...center);uv.push(center[0]*6,(center[1]+center[2])*6);
      for(let j=0;j<n;j++){const a=start+j,b=start+(j+1)%n;indices.push(...(reverse?[cap,b,a]:[cap,a,b]));}
    }
    if(indexAxis==='y')for(let i=0;i<indices.length;i+=3)[indices[i],indices[i+1]]=[indices[i+1],indices[i]];
    const geo=new THREE.BufferGeometry();geo.setAttribute('position',new THREE.Float32BufferAttribute(pos,3));geo.setAttribute('uv',new THREE.Float32BufferAttribute(uv,2));geo.setIndex(indices);geo.computeVertexNormals();
    const mesh=new THREE.Mesh(geo,mat);mesh.castShadow=true;group.add(mesh);mesh.name=name;
  }
  const outline=(v,p)=>Math.sign(v)*Math.abs(v)**p;
  const backSurface=([y,w,rear,front,cheek],a)=>{
    const u=outline(Math.cos(a),.76),v=outline(Math.sin(a),.62);
    const depth=(front-rear)*.5;
    return [x+w*u,y,z+rear+depth+v*depth+(v>0?cheek*v*Math.pow(Math.abs(u),2):0)];
  };
  loft('moulded-shoulder-and-lumbar-shell',rows,backSurface,mats.leather,'y');
  const pad=facets(group,'stitched-suede-lumbar-insert');
  const sample=(row,f)=>{
    const p=backSurface(row,Math.acos(Math.sign(f)*Math.abs(f)**(1/.76)));
    p[2]+=.0025;return p;
  };
  for(let i=2;i<=7;i++)for(const [lo,hi] of [[-.58,-.28],[-.28,0],[0,.28],[.28,.58]]){
    const quad=[sample(rows[i-1],lo),sample(rows[i],lo),sample(rows[i],hi),sample(rows[i-1],hi)];
    pad.polygon(mats.fabric,quad,quad.map(p=>[p[0]*6,p[1]*6]));
  }
  pad.finish();
  const pan=[[-.158,.157,.434,.474],[-.110,.185,.431,.474],[.020,.194,.429,.472],
    [.190,.196,.435,.482],[.265,.179,.453,.493],[.288,.147,.465,.493]];
  loft('contoured-thigh-cushion',pan,([zz,w,base,top],a)=>{
    const u=outline(Math.cos(a),.75),v=outline(Math.sin(a),.60);
    return [x+w*u,base+(top-base)*(v+1)*.5+(v>0?.046*v*Math.abs(u)**2:0),z+zz];
  },mats.fabric,'z');
  for(const side of [-1,1]){
    const beltX=x+side*.091;
    const back=rows.slice(1,-1).map(row=>{const r=row.slice(),fraction=Math.min(.9,.091/r[1]);return backSurface(r,Math.acos(side*Math.pow(fraction,1/.76)));});
    // A single web crosses the headrest slot, follows the padding and turns
    // over the cushion to the latch. A stitched edge sits just above each pad.
    const points=[[beltX,.873,z-.251],...back.filter(p=>p[1]<=.874 && p[1]>=.49).reverse().map(([a,b,c])=>[a,b,c+.004]),[beltX,.489,z+.025],[x+side*.022,.496,z+.159]];
    const geo=facets(group,'four-point-shoulder-webbing');
    for(let i=1;i<points.length;i++){
      const p=points[i-1],q=points[i];
      const edge=(a,k)=>[a[0]+k*.018,a[1]+.002,a[2]+.001];
      geo.polygon(mats.web,[edge(p,-1),edge(q,-1),edge(q,1),edge(p,1)]);
    }
    geo.finish();
    const slider=points.find(p=>p[1]<.790 && p[1]>.7);
    chamfered(group,'harness-adjuster',.046,.019,.008,.003,[slider[0],slider[1],slider[2]+.003],mats.silver);
    if(!reduced){
      const seam=rows.slice(1,-1).map(r=>backSurface(r,side>0?.52:Math.PI-.52));
      cabinTube(group,'bucket-bolster-french-seam',seam,.0015,mats.stitch,false,22);
      cabinTube(group,'pan-contrast-welt',pan.slice(1,-1).map(([zz,w,base,top])=>[x+side*w*.83,top+.018,z+zz]),.0015,mats.stitch);
    }
  }
  const latch=new THREE.Mesh(new THREE.CylinderGeometry(.026,.027,.012,18),mats.silver);
  latch.position.set(x,.498,z+.159);group.add(latch);
}

function buildGTRim(layout, mats, reduced) {
  const wheel = new THREE.Group();
  wheel.name = 'veloce-sport-steering';
  wheel.position.fromArray(layout.position);
  wheel.rotation.x = layout.rake;
  const half = layout.width / 2 - layout.rimThickness;
  const outline = [[-.55,1],[.55,1],[.85,.64],[1,.14],[.98,-.35],[.63,-.92],
    [.43,-1],[-.43,-1],[-.63,-.92],[-.98,-.35],[-1,.14],[-.85,.64]]
    .map(([x,y]) => [x*half,y*half*.93,0]);
  cabinTube(wheel,'flat-bottom-suede-rim',outline,layout.rimThickness,mats.fabric,true,reduced?32:72);
  const front = new THREE.CatmullRomCurve3(outline.map(p=>new THREE.Vector3(...p)),true);
  for (const [t,width,mat] of [[.0415,.009,mats.blue],[.033,.006,mats.white],[.051,.006,mats.white]]) {
    const a=front.getPoint(t-width/2),b=front.getPoint(t+width/2);
    const band=new THREE.Mesh(new THREE.CylinderGeometry(layout.rimThickness+.0007,layout.rimThickness+.0007,a.distanceTo(b),16),mat);
    band.position.copy(a).lerp(b,.5);
    band.quaternion.setFromUnitVectors(new THREE.Vector3(0,1,0),b.sub(a).normalize());
    wheel.add(band);
  }
  for(const side of [-1,1]) {
    link(wheel,'upper-spoke',[side*.042,.015,0],[side*half*.96,-.01,0],.02,mats.silver,.012);
    link(wheel,'lower-spoke',[side*.038,-.03,0],[side*half*.40,-half*.91,0],.013,mats.silver,.012);
    const hinge=region(wheel,side>0?'left-shift-paddle':'right-shift-paddle');
    hinge.position.set(side*.118,.014,.041);
    hinge.userData.native_cockpit_role=side>0?'paddle_down':'paddle_up';
    const paddle=chamfered(hinge,'shift-paddle',.032,.110,.012,.008,[0,.021,0],mats.silver);
    paddle.rotation.z=-side*.24;
    link(wheel,'paddle-hinge',[side*.048,.014,.042],[side*.118,.014,.042],.012,mats.satin);
  }
  chamfered(wheel,'hexagonal-horn-surround',.133,.109,.021,.028,[0,-.004,-.014],mats.silver);
  chamfered(wheel,'padded-horn',.120,.099,.018,.025,[0,-.004,-.029],mats.trim);
  for(const x of [-.039,.039]) for(const y of [-.026,.019]) {
    box(wheel,'horn-fixing',[.005,.005,.002],[x,y,-.039],mats.silver);
  }
  return wheel;
}

function buildCabin(shell, mats, layout, reduced, mirrors) {
  const cabin=region(shell,'veloce-gt-2plus2-cabin');
  const trim=facets(cabin,'closed-interior-tub');
  const moving=[];
  const control=(parent,role,position,metadata={})=>{
    const group=region(parent,'gt-'+role);
    group.position.fromArray(position);
    Object.assign(group.userData,{native_cockpit_role:role},metadata);
    moving.push(group);
    return group;
  };
  const fine=new THREE.Group();
  fine.name='cockpit-trim-detail';
  const lod=new THREE.LOD();
  lod.name='veloce-cockpit-detail-lod';
  lod.addLevel(fine,0);
  lod.addLevel(new THREE.Group(),16,.12);
  cabin.add(lod);
  box(cabin,'sealed-cabin-floor',[1.49,.055,2.67],[0,.282,-.395],mats.well);
  box(cabin,'front-firewall',[1.48,.48,.050],[0,.525,.915],mats.well);
  box(cabin,'rear-cabin-bulkhead',[1.41,.533,.07],[0,.55,-1.69],mats.well);
  box(cabin,'rear-parcel-shelf',[1.47,.038,.43],[0,.836,-1.49],mats.leather);
  box(shell,'flat-undertray',[1.41,.028,4.08],[0,.160,-.04],mats.well);
  if(!reduced){
    const {texture:weave}=drawTexture(64,64,(ctx,w,h)=>{
      ctx.fillStyle='#b7b8ba';ctx.fillRect(0,0,w,h);
      for(let y=0;y<h;y+=2)for(let x=0;x<w;x+=2){
        const grain=(x*19+y*31+x*y*7)%29,shade=166+grain+((x+y)%4===0?12:0);
        ctx.fillStyle='rgb('+shade+','+shade+','+shade+')';ctx.fillRect(x,y,2,1);
      }
    });
    weave.wrapS=weave.wrapT=THREE.RepeatWrapping;
    mats.fabric.map=weave;
  }
  for(const side of [-1,1]) {
    const profile=(y,z,x)=>[side*x,y,z];
    const frontFoot=profile(.31,.81,.71);
    const sill=profile(.795,.845,.715),header=profile(1.222,.190,.560);
    const rearTop=profile(1.213,-.929,.560),rearFoot=profile(.365,-1.54,.687);
    buildCageRail(cabin,[frontFoot,sill,header,rearTop,rearFoot],mats.blue);
    for(const point of [frontFoot,rearFoot]) box(cabin,'cage-foot-plate',[.1,.016,.11],point,mats.satin);
    const mount=chamfered(cabin,'header-gusset',.078,.064,.016,.010,header,mats.blue);
    mount.rotation.z=side*.25;
    box(fine,'header-gusset-fastener',[.013,.013,.006],[header[0],header[1],header[2]-.010],mats.silver);
    trim.polygon(mats.blue,[profile(.787,.68,.700),profile(.806,-.77,.716),profile(.743,-.77,.711),profile(.72,.68,.695)]);
    trim.polygon(mats.white,[profile(.733,.68,.695),profile(.754,-.77,.711),profile(.743,-.77,.710),profile(.721,.68,.694)]);
    trim.polygon(mats.leather,[profile(.27,.91,.74),profile(.27,-1.70,.74),profile(.819,-1.70,.759),profile(.815,.91,.734)]);
    trim.polygon(mats.satin,[profile(.805,.80,.722),profile(.831,-.90,.741),profile(.760,-.90,.718),profile(.733,.80,.698)]);
    trim.polygon(mats.trim,[profile(.57,.62,.74),profile(.57,-.82,.74),profile(.666,-.83,.658),profile(.688,.61,.658)]);
    trim.polygon(mats.satin,[profile(.824,-1.04,.743),profile(.83,-1.62,.749),profile(.774,-1.62,.562),profile(.757,-1.04,.562)]);
    trim.polygon(mats.leather,[profile(.757,-1.04,.562),profile(.774,-1.62,.562),profile(.29,-1.62,.562),profile(.29,-1.04,.562)]);
    trim.polygon(mats.leather,[profile(.824,-1.04,.743),profile(.757,-1.04,.562),profile(.29,-1.04,.562),profile(.29,-1.04,.743)]);
    if(!reduced) {
      link(fine,'satin-door-inlay',profile(.788,.61,.704),profile(.811,-.75,.718),.009,mats.satin);
      chamfered(fine,'inner-door-release',.017,.026,.102,.006,[side*.697,.755,.38],mats.silver);
      box(fine,'window-control',[.041,.009,.14],[side*.674,.683,.25],mats.well);
      for(const z of [.222,.273])box(fine,'window-rocker',[.026,.009,.035],[side*.674,.692,z],mats.satin);
      const speaker=chamfered(fine,'door-speaker',.15,.12,.013,.018,[side*.726,.483,.57],mats.well);
      speaker.rotation.y=side*Math.PI/2;
      for(let n=0;n<10;n++)box(speaker,'speaker-grille-rib',[.0015,.080,.002],[(n-4.5)*.011,0,-.007],mats.satin);
    }
  }
  cabinTube(cabin,'windscreen-header-crossmember',[[-.560,1.222,.190],[0,1.258,.190],[.560,1.222,.190]],.022,mats.blue);
  trim.finish();
  const seat=(side, rearSeat)=>{
    const x=side*(rearSeat?.326:.365),z=rearSeat?-1.24:-.46;
    const group=region(cabin,rearSeat?'rear-seat-'+side:'front-seat-'+side);
    if(!rearSeat){
      buildBucket(group,x,z,mats,reduced);
      mergeMeshes(group,{recursive:true});return group;
    }
    const width=.388;
    const bottom=rearSeat?.356:.385;
    chamfered(group,'seat-cushion',width,.118,rearSeat?.43:.54,.032,[x,bottom+.055,z+.075],mats.leather);
    const back=chamfered(group,'sculpted-seat-back',width,.479,.115,.053,[x,bottom+.307,z-.19],mats.leather);
    back.rotation.x=.16;
    const head=chamfered(group,'headrest',rearSeat?.174:.215,rearSeat?.124:.171,.115,.027,[x,bottom+(rearSeat?.571:.622),z-.239],mats.leather);
    head.rotation.x=.16;
    for (const dir of [-1,1]) {
      link(group,'shaped-cushion-bolster',[x+dir*width*.42,bottom+.101,z+.30],[x+dir*width*.45,bottom+.127,z-.103],.064,mats.trim,.067);
      link(group,'seat-back-bolster',[x+dir*width*.41,bottom+.13,z-.113],[x+dir*width*.47,bottom+.51,z-.169],.065,mats.trim,.092);
      if(!reduced) link(fine,'leather-piping',[x+dir*.09,bottom+.18,z-.125],[x+dir*.09,bottom+.493,z-.18],.005,mats.stitch);
    }
    if(!reduced) {
      const insert=chamfered(fine,'perforated-seat-insert',width*.53,.30,.012,.012,[x,bottom+.303,z-.127],mats.fabric);
      insert.rotation.x=.16;
    }
    mergeMeshes(group,{recursive:true});
    return group;
  };
  const seats=[];
  for (const side of [-1,1]) { seats.push(seat(side,false),seat(side,true)); }
  chamfered(cabin,'rear-2plus2-seat-divider',.18,.16,.50,.027,[0,.445,-1.27],mats.trim);

  // A shallow dashboard wraps across the doors and cowl. The driver reads the
  // instruments through clear space above the rim without raising the binnacle.
  const dash=facets(cabin,'wraparound-gt-dashboard');
  const dashboard=[[-.74,.827,.59],[-.50,.867,.529],[-.10,.876,.477],[.10,.889,.453],[.41,.906,.454],[.72,.858,.605]];
  for(let i=1;i<dashboard.length;i++) {
    const a=dashboard[i-1],b=dashboard[i];
    const top=([x,y,z])=>[x,y+.035,z+.295];
    const low=([x,y,z])=>[x,y-.176,z+.025];
    dash.polygon(mats.leather,[a,b,top(b),top(a)]);
    dash.polygon(mats.trim,[low(a),low(b),b,a]);
    if(!reduced) dash.polygon(mats.satin,[a,b,[b[0],b[1]-.017,b[2]-.004],[a[0],a[1]-.017,a[2]-.004]]);
  }
  dash.finish();
  // The glovebox door follows the passenger-side sweep, below the stripe.
  const glovebox=region(cabin,'inset-glove-compartment');
  glovebox.position.set(-.410,.743,.505);glovebox.rotation.y=.135;
  chamfered(glovebox,'glovebox-shutline',.424,.130,.015,.013,[0,0,0],mats.well);
  chamfered(glovebox,'glovebox-door',.415,.121,.013,.012,[0,0,-.009],mats.leather);
  chamfered(glovebox,'glovebox-finger-pull',.072,.012,.004,.003,[0,.045,-.017],mats.well);
  for(const side of [-1,1]){
    const x=side*.406;
    const perimeter=[[-.193,-.167],[.172,-.167],[.199,-.117],[.171,.725],[.122,.78],[-.150,.78],[-.186,.717],[-.198,-.104]];
    const shape=new THREE.Shape(perimeter.map(([u,z])=>new THREE.Vector2(u,-z)));
    const carpet=new THREE.Mesh(new THREE.ExtrudeGeometry(shape,{depth:.004,bevelEnabled:false}),mats.fabric);
    carpet.rotation.x=-Math.PI/2;carpet.position.set(x,.311,0);carpet.name='bound-footwell-carpet';cabin.add(carpet);
    for(let k=0;k<perimeter.length;k++){
      const p=perimeter[k],q=perimeter[(k+1)%perimeter.length];
      link(cabin,'carpet-overlock-edge',[x+p[0],.316,p[1]],[x+q[0],.316,q[1]],.004,mats.stitch);
    }
  }
  const [cx,cy,cz]=layout.cluster.position;
  chamfered(cabin,'instrument-binnacle',.350,.123,.192,.031,layout.cluster.binnacle,mats.trim);
  const cowl=facets(cabin,'binnacle-side-sweep');
  for(const side of [-1,1]){
    const x=cx+side*.164;
    cowl.polygon(mats.trim,[[x,.920,.39],[x,1.019,.433],[x+side*.076,.922,.537],[x+side*.064,.890,.445]]);
  }
  cowl.finish();
  const cluster=control(cabin,'cluster_screen',[cx,cy,cz],{flip_vertical:true});
  const {canvas,context,texture}=drawTexture(640,224,()=>{});
  const screen=new THREE.Mesh(new THREE.PlaneGeometry(.306,.103),new THREE.MeshBasicMaterial({map:texture,toneMapped:false}));
  screen.name='cockpit-instrument-display';screen.rotation.y=Math.PI;
  screen.userData.native_display_surface=true;cluster.add(screen);
  const display={canvas,context,texture,lastUpdate:-Infinity,draw(car) {
    const speed=Math.round(Math.abs(car.speed||0)*3.6),rpm=THREE.MathUtils.clamp(car.revFrac??car.rpm??0,0,1);
    const gear=car.reverse?'R':String(car.gear??1),key=speed+'/'+gear+'/'+Math.round(rpm*100);
    if(this.key===key)return;this.key=key;
    const ctx=context,x=320,y=178,r=132;
    ctx.fillStyle='#0a1017';ctx.fillRect(0,0,640,224);
    const angle=ratio=>Math.PI*(.98+ratio*1.04);
    ctx.lineWidth=7;
    for(const [lo,hi,color] of [[0,.82,'#566d86'],[.82,1,'#cf5349'],[0,rpm,'#88c5ff']]){
      ctx.strokeStyle=color;ctx.beginPath();ctx.arc(x,y,r,angle(lo),angle(hi));ctx.stroke();
    }
    ctx.textAlign='center';ctx.textBaseline='middle';ctx.font='17px sans-serif';ctx.fillStyle='#c4d2e4';
    for(let i=0;i<=7;i++){const t=angle(i/7);ctx.fillText(String(i),x+(r-19)*Math.cos(t),y+(r-19)*Math.sin(t));}
    ctx.fillStyle='#eef5ff';ctx.font='bold 62px sans-serif';ctx.fillText(String(speed),x,146);
    ctx.font='16px sans-serif';ctx.fillStyle='#a4bdd7';ctx.fillText('km/h',x,190);
    ctx.fillText('GEAR',89,126);ctx.font='bold 38px sans-serif';ctx.fillStyle='#ecf4ff';ctx.fillText(gear,89,165);
    ctx.font='17px sans-serif';ctx.fillStyle='#8ea8c4';ctx.fillText('VELOCE GT',540,122);
    ctx.fillStyle='#5089c9';ctx.fillRect(490,145,100*rpm,5);
    texture.needsUpdate=true;
  }};
  cabin.userData.cockpitDisplay=display;
  updateCockpitDisplay(display,{speed:0,gear:1,rpm:0});
  const vent=(role,x,y,z,width,height)=>{
    chamfered(cabin,'brushed-vent-bezel',width,height,.024,height*.29,[x,y,z],mats.silver);
    chamfered(cabin,'recessed-vent-throat',width-.009,height-.009,.012,height*.24,[x,y,z-.013],mats.well);
    const vane=control(cabin,role,[x,y,z-.020],{interaction_size:[width,height,.035]});
    for(const dy of [-.012,.004])box(vane,'angled-vent-vane',[width-.028,.005,.015],[0,dy,0],mats.satin);
    box(vane,'vent-thumb-tab',[.025,.009,.012],[0,.004,-.006],mats.silver);
  };
  vent('vent_center_left',.076,.834,.439,.143,.054);
  vent('vent_center_right',-.076,.834,.439,.143,.054);
  vent('vent_left',.653,.823,.573,.111,.057);
  vent('vent_right',-.653,.823,.553,.111,.057);
  // Cabin stripes follow the actual top face of the passenger-side dashboard.
  const stripe=facets(cabin,'dash-ivory-stripes');
  for(const x0 of [-.438,-.401]){
    const surface=(x,t)=>{const f=(x+.50)/.40;return [x,.868+.009*f+t*.035,.529-.052*f+t*.295];};
    stripe.polygon(mats.white,[surface(x0,0),surface(x0+.028,0),surface(x0+.028,1),surface(x0,1)]);
  }
  stripe.finish();
  chamfered(cabin,'control-stack-housing',.255,.187,.060,.021,[0,.724,.482],mats.trim);
  const dials=['fan_dial','temperature_dial','distribution_dial'];
  for(const [i,role] of dials.entries()){
    const x=(1-i)*.073,y=.755;
    const dial=control(cabin,role,[x,y,.445],{interaction_size:[.058,.058,.035]});
    for(const [radius,depth,z,mat] of [[.027,.014,0,mats.silver],[.022,.018,-.010,mats.well]]) {
      const knob=new THREE.Mesh(new THREE.CylinderGeometry(radius,radius,depth,24),mat);
      knob.rotation.x=Math.PI/2;knob.position.z=z;dial.add(knob);
    }
    if(!reduced){
      for(let j=0;j<9;j++){
        const angle=(-.76+j*.19)*Math.PI;
        const tick=box(fine,'dial-scale-tick',[.0018,.004,.0015],[x+.030*Math.sin(angle),y+.030*Math.cos(angle),.443],i===1&&j>=6?mats.red:i===1&&j<=2?mats.blue:mats.silver);
        tick.rotation.z=-angle;
      }
      const symbol=region(dial,'climate-symbol');
      symbol.position.z=-.0205;
      if(i===0)for(let k=0;k<3;k++){
        const rotor=region(symbol,'fan-blade');rotor.rotation.z=k*Math.PI*2/3;
        chamfered(rotor,'fan-petal',.004,.008,.001,.001,[0,.004,0],mats.silver);
      }
      if(i===1){
        box(symbol,'temperature-stem',[.002,.011,.001],[0,.002,0],mats.silver);
        chamfered(symbol,'temperature-bulb',.006,.006,.001,.002,[0,-.005,0],mats.silver);
      }
      if(i===2)for(let j=0;j<3;j++){
        link(symbol,'air-stream',[-.005,.003-j*.003,0],[.004,.006-j*.003,0],.0011,mats.silver);
      }
    }
    box(dial,'dial-index',[.002,.007,.002],[0,.016,-.020],mats.white);
  }
  for(const [i,role] of ['lights_switch','hazard_switch','wipers_switch'].entries()){
    const x=(1-i)*.065;
    chamfered(cabin,'switch-socket',.037,.036,.013,.004,[x,.681,.447],mats.well);
    const toggle=control(cabin,role,[x,.681,.437],{interaction_size:[.040,.042,.032]});
    const rocker=chamfered(toggle,'rocker',.025,.027,.012,.003,[0,0,0],mats.satin);
    rocker.rotation.x=.14;
    if(role==='hazard_switch') {
      cabinTube(toggle,'hazard-symbol',[[-.006,-.005,-.008],[0,.005,-.008],[.006,-.005,-.008]],.0012,mats.red,true,6);
    }
  }
  const console=chamfered(cabin,'centre-console-bridge',.264,.195,1.12,.026,[0,.450,.022],mats.trim);
  console.rotation.x=-.16;
  chamfered(cabin,'armrest-leather',.233,.055,.31,.025,[0,.553,-.397],mats.leather);
  for(const x of [-.021,.021])box(cabin,'armrest-stripes',[.030,.002,.267],[x,.582,-.397],mats.white);
  chamfered(cabin,'selector-alloy-surround',.148,.023,.17,.011,[0,.578,.14],mats.silver);
  chamfered(cabin,'selector-gaiter-base',.126,.024,.151,.009,[0,.589,.14],mats.well);
  const gaiter=facets(cabin,'pleated-dct-gaiter');
  const rings=[[.600,.060,.070],[.612,.060,.057],[.624,.041,.053],[.640,.040,.033],[.665,.014,.014]];
  const ringPoint=(ring,j)=>{
    const [y,w,d]=ring,t=j*Math.PI/4;
    const xy=v=>Math.sign(v)*Math.abs(v)**.6;
    return [w*xy(Math.cos(t)),y,.14+d*xy(Math.sin(t))];
  };
  for(let k=1;k<rings.length;k++)for(let j=0;j<8;j++){
    gaiter.polygon(mats.leather,[ringPoint(rings[k-1],j),ringPoint(rings[k],j),ringPoint(rings[k],j+1),ringPoint(rings[k-1],j+1)]);
  }
  gaiter.finish();
  if(!reduced)for(const j of [5,7]){
    const points=rings.map(r=>ringPoint(r,j)).map(([x,y,z])=>[x,y+.001,z-.001]);
    cabinTube(fine,'blue-gaiter-seam',points,.0012,mats.stitch,false,14);
  }
  const selector=control(cabin,'shifter',[0,.646,.14],{selector_type:'dct'});
  link(selector,'dct-lever',[0,0,0],[0,.077,.014],.019,mats.silver);
  chamfered(selector,'dct-selector-grip',.052,.053,.061,.011,[0,.09,.014],mats.satin);
  for(const [i,role] of ['pedal_clutch','pedal_brake','pedal_throttle'].entries()){
    const x=.466-i*.117;
    box(cabin,'pedal-firewall-bracket',[.037,.040,.078],[x,.537,.866],mats.satin);
    const pivot=control(cabin,role,[x,.536,.834],{cockpit_travel:role==='pedal_throttle'?-.24:-.19});
    link(pivot,'suspended-pedal-arm',[0,0,0],[0,-.128,-.061],.014,mats.well);
    const halfWidth=i===2?.023:.033, halfHeight=i===2?.053:.042, r=.006;
    const plate=new THREE.Shape();
    plate.moveTo(-halfWidth+r,-halfHeight);plate.lineTo(halfWidth-r,-halfHeight);
    plate.quadraticCurveTo(halfWidth,-halfHeight,halfWidth,-halfHeight+r);
    plate.lineTo(halfWidth,halfHeight-r);plate.quadraticCurveTo(halfWidth,halfHeight,halfWidth-r,halfHeight);
    plate.lineTo(-halfWidth+r,halfHeight);plate.quadraticCurveTo(-halfWidth,halfHeight,-halfWidth,halfHeight-r);
    plate.lineTo(-halfWidth,-halfHeight+r);plate.quadraticCurveTo(-halfWidth,-halfHeight,-halfWidth+r,-halfHeight);
    const rows=i===2?5:4,columns=i===2?2:3;
    for(let row=0;row<rows;row++)for(let col=0;col<columns;col++){
      const bore=new THREE.Path();
      bore.absarc((col-(columns-1)/2)*.015,(row-(rows-1)/2)*.016,.0044,0,Math.PI*2,true);
      plate.holes.push(bore);
    }
    const shoe=new THREE.Mesh(new THREE.ExtrudeGeometry(plate,{depth:.006,steps:1,curveSegments:reduced?3:6,bevelEnabled:false}),mats.silver);
    shoe.name='through-drilled-pedal-shoe';shoe.position.set(0,-.149,-.072);
    shoe.castShadow=true;pivot.add(shoe);
  }
  const steering=buildGTRim(layout.wheel,mats,reduced);
  cabin.add(steering);
  const [wx,wy,wz]=layout.wheel.position;
  link(cabin,'steering-column',[wx,wy,wz+.023],[wx,wy-.072,wz+.354],.053,mats.well);
  cabin.userData.steering=steering;
  cabin.userData.eye={...layout.eye};
  const mirror=buildInteriorMirror({position:layout.mirrors.centre,mount:layout.mirrorMount,width:.227,height:.065});
  Object.assign(mirror.group.userData,{native_cockpit_role:'mirror_center',mirror_size:[.210,.050],mirror_radius:0});
  // The head swivels around the ball at the top of the casing. Leave the
  // roof attachment fixed and retain the swivel point in both coordinate frames.
  const eye=new THREE.Vector3(layout.eye.x,layout.eye.y,layout.eye.z);
  const toEye=eye.sub(mirror.group.position).normalize();
  const toRear=new THREE.Vector3(0,1.05,-32).sub(mirror.group.position).normalize();
  const headNormal=toEye.add(toRear).normalize();
  const pivot=new THREE.Vector3(0,.065/2-.002,.010);
  const headRotation=new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0,0,-1),headNormal);
  for(const piece of mirror.group.children) {
    if(piece.name==='short-ceiling-mirror-stem')continue;
    piece.position.sub(pivot).applyQuaternion(headRotation).add(pivot);
    piece.quaternion.premultiply(headRotation);
  }
  mirror.surface.userData.native_display_surface=true;
  cabin.add(mirror.group);
  mirrors.push({mesh:mirror.surface,region:'centre'});
  mergeMeshes(cabin,{recursive:true,exclude:[...seats,lod,steering,mirror.group,...moving]});
  mergeMeshes(fine,{recursive:true});
  return { cabin, lod };
}

function driverFigure(cabin, mats, reduced) {
  const pilot=region(cabin,'veloce-seated-pilot');
  const body=chamfered(pilot,'driver-suit',.30,.319,.21,.048,[.365,.744,-.434],mats.leather);
  body.rotation.x=.11;
  const head=new THREE.Mesh(new THREE.IcosahedronGeometry(.104,reduced?0:1),mats.trim);
  head.position.set(.352,1.09,-.445);
  pilot.add(head);
  chamfered(pilot,'driver-visor',.145,.050,.027,.012,[.352,1.105,-.357],mats.well);
  cabin.userData.driverBody=pilot;
  cabin.userData.driver=pilot;
}

export function buildVeloceGT(spec, common, { detail, number = 1, authoring = false } = {}) {
  const reduced=detail==='reduced';
  const layout=getCockpitLayout(spec);
  const root=new THREE.Group(), shell=region(root,'veloce-independent-gt-coupe');
  if (authoring) root.userData.preserveEditableParts = true;
  const mats={
    paint:material(spec.color,'rosso-paint',.41,.14),
    fender:material(new THREE.Color(spec.color).multiplyScalar(.81),'paint-recess',.45,.13),
    white:material(0xf5f3f4,'racing-white',.47,.08),
    trim:material(0x242831,'graphite',.63),
    well:material(0x101317,'matte-black',.83),
    satin:material(0x515b69,'satin',.55,.24),
    silver:material(0xa9b2bf,'brushed-metal',.38,.54),
    leather:material(0x33353a,'stitched-leather',.78),
    fabric:material(0x292c32,'gt-suede',.94),
    blue:material(0x215495,'gt-enamel-blue',.34,.38),
    web:material(0x3564a8,'blue-harness-webbing',.91),
    stitch:material(0x4874ab,'contrast-stitch',.81),
    red:material(0xc5263e,'red-accent',.67),
    glass:new THREE.MeshStandardMaterial({name:'tinted-glass',color:0x22354d,roughness:.20,metalness:.05,
      transparent:true,opacity:.62,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
    innerGlass:new THREE.MeshBasicMaterial({name:'windscreen-tint',color:0x95acc7,opacity:.022,
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
    redLens:common.redlight, tail:common.tailEmitter, head:common.headlightEmitter.clone(), reverse:common.reverseLens,
    indicator:material(0xbb641e,'Amber indicator',.26,.11),
  };
  mats.head.name='Warm white LED';
  for(const mat of [mats.tail,mats.head,mats.reverse,mats.redLens]) mat.side=THREE.DoubleSide;
  for(const mat of [mats.leather,mats.fabric,mats.satin]) {
    mat.emissive.set(0x21262e);mat.emissiveIntensity=.21;
  }
  // The shared model contract exposes the exact body paint for the garage,
  // car batching, and per-player/custom online colours.
  common.paint=mats.paint;
  if (!reduced) buildVeloceRunningGear(shell, mats, spec);
  buildBodyside(shell,spec,mats,reduced,number);
  const {roof,glazing}=buildUpperBody(shell,mats,reduced);
  buildFascias(shell,mats,reduced);
  const wing=buildWing(shell,mats);
  const wipers=buildWipers(shell,mats);
  const mirrors=[];
  const {cabin,lod}=buildCabin(shell,mats,layout,reduced,mirrors);
  const sideMirrors=[];
  for(const side of [-1,1]) {
    const key=side===1?'left':'right', position=layout.mirrors[key];
    const sail=facets(shell,'door-mirror-sail');
    const outline=[[.733,.837,.805],[.748,.838,.485],[.697,.956,.650]];
    const plate=outline.map(([x,y,z])=>[side*(x+.011),y,z]);
    sail.polygon(mats.trim,plate);
    for(let i=0;i<3;i++){
      const j=(i+1)%3;
      sail.polygon(mats.well,[plate[i],plate[j],[side*(outline[j][0]-.015),...outline[j].slice(1)],[side*(outline[i][0]-.015),...outline[i].slice(1)]]);
    }
    sail.finish();
    const {group,surface}=buildSideMirror({side,position,material:mats.paint,frameMaterial:mats.well,yaw:.25});
    const eye=new THREE.Vector3(layout.eye.x,layout.eye.y,layout.eye.z);
    const directionToEye=eye.sub(group.position).normalize();
    const directionToRear=new THREE.Vector3(side*.06,0,-1).normalize();
    const bisector=directionToEye.add(directionToRear).normalize();
    group.rotation.order='YXZ';
    group.rotation.set(Math.asin(bisector.y),Math.atan2(-bisector.x,-bisector.z),0,'YXZ');
    group.userData.native_cockpit_role='mirror_'+key;
    group.userData.mirror_size=[.19*.875,.079*.805];
    group.userData.mirror_radius=.8;
    surface.userData.native_display_surface=true;
    shell.add(group);
    const socket=group.localToWorld(new THREE.Vector3(-side*.059,-.014,.030)).toArray();
    const root=[side*.740,.862,.641], elbow=[side*.84,.868,.601];
    link(shell,'door-mirror-base',root,elbow,.043,mats.trim,.065);
    link(shell,'door-mirror-stem',elbow,socket,.031,mats.trim,.045);
    sideMirrors.push(group);
    mirrors.push({mesh:surface,region:key});
  }
  driverFigure(cabin,mats,reduced);
  mergeMeshes(shell,{recursive:true,exclude:[cabin,roof,glazing,wing,...wipers,...sideMirrors]});
  const wheels=[];
  const radius=spec.body.wheelR;
  for(const frontAxle of [true,false])for(const side of [-1,1]) {
    const z=spec.phys.wb*.5*(frontAxle?1:-1);
    const x=side*(frontAxle?spec.body.track:1.56)*.5;
    const wheel=region(root,`veloce-wheel-${frontAxle?'front':'rear'}-${side}`);
    const assembly=wheelAssembly({r:radius,width:frontAxle?.225:.244,style:'spoke',spokes:5,
      caliper:0xa9273e,hubColor:0xbb253d,dir:side,detail:reduced?'reduced':'full',surfaceDetail:!reduced,
      buildRim:(r,width,style,spokes,color,dir)=>forgedAlloy(mats,r,width,dir,reduced),
      buildCaliper:(r,width,dir)=>{
        const fixed=new THREE.Group();
        const half=frontAxle?.081:.064, x=width*.06*dir, z=r*.51;
        for(const sign of [-1,1]){
          const cheek=chamfered(fixed,'fixed-caliper-half',half*2,.060,.024,.013,[x+sign*.019,0,z],mats.red);
          cheek.rotation.z=Math.PI/2;cheek.rotation.y=Math.PI/2;
        }
        for(const dy of [-half*.66,half*.66])box(fixed,'caliper-bridge',[.058,.023,.034],[x,dy,z+.020],mats.red);
        return fixed;
      }});
    wheel.position.set(x,radius,z);
    wheel.add(assembly);
    wheel.userData={front:frontAxle,hx:x,hz:z,spin:assembly.userData.spin,discMat:assembly.userData.discMat};
    wheels.push(wheel);
  }
  return {group:root,shell,cabin,greenhouse:glazing,wheels,visualLOD:lod,shellY:0,mirrorSurfaces:mirrors,
    roofPanel:roof,exteriorMirrors:[],handlesNumberDecals:true};
}
