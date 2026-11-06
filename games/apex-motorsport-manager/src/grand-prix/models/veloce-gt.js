import * as THREE from '../../../vendor/three.module.js';
import { wheelAssembly, updateCockpitDisplay, mergeMeshes } from '../carart.js';
import { region, facets, drawTexture, material, box, link, chamfered } from './mesh-parts.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { buildSideMirror } from './side-mirror.js';
import { buildSteeringWheel } from './steering-wheel.js';
import { buildInteriorMirror } from './interior-mirror.js';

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
  return [lerp(a[1], b[1], u), lerp(a[2], b[2], u), lerp(a[3], b[3], u)];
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

function buildBodyside(shell, spec, mats, reduced, number) {
  const skin = facets(shell, 'formed-flank');
  const well = facets(shell, 'wheelhouse');
  const axle = spec.phys.wb / 2;
  const stations = new Set(SECTIONS.map(s => s[0]));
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
      return [[side*flank,cut,z],[side*w,upper,z],[side*(w-.023),y,z]];
    };
    for (let j = 1; j < zs.length; j++) {
      const za=zs[j-1], zb=zs[j], a=rails(za), b=rails(zb);
      for (let i = 0; i < 2; i++) {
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
    chamfered(shell,'flush-door-handle',.022,.032,.145,.007,[side*.852,.764,-.70],mats.fender);
  }
  skin.finish();well.finish();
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
  const sections = SECTIONS.map(row=>row[0]);
  const topPoint = (z,u) => {
    const [width,shoulder,crown]=sampleSection(z);
    const x = Math.abs(u);
    const y = x<=.56 ? lerp(crown,crown-.022,x/.56) : lerp(crown-.022,shoulder,(x-.56)/.44);
    return [u*(width-.023),y,z];
  };
  const bands = [-1,-.78,-.56,-.29,-.275,-.258,-.018,.018,.258,.275,.29,.56,.78,1];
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
  // Blend the windscreen and rear window seats into the actual upper body edge.
  steel.polygon(mats.paint,[topPoint(.89,-1),topPoint(.89,1),frontLip,reflect(frontLip,-1)]);
  steel.polygon(mats.paint,[topPoint(-1.62,1),topPoint(-1.62,-1),reflect(rearLip,-1),rearLip]);

  const roofSections=[[.215,.591,1.264,1.293],[.035,.608,1.294,1.320],[-.36,.616,1.291,1.318],[-.73,.608,1.270,1.297],[-.965,.598,1.241,1.269]];
  const roofPoint = (s,u)=>[s[1]*u,lerp(s[3],s[2],Math.abs(u)**2),s[0]];
  for(let i=1;i<roofSections.length;i++) striped(canopy,roofSections[i-1],roofSections[i],roofPoint);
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
    const quarter=[.766,.865,-1.60];
    const q=points=>points.map(p=>reflect(p,side));
    glass.polygon(mats.glass,q([frontLip,windTop,topB,bottomB]));
    glass.polygon(mats.glass,q([bottomB,topB,roofRear,quarter]));
    steel.polygon(mats.paint,q([topB,roofRear,rearLip,quarter]));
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
  steel.finish();canopy.finish();glass.finish();liner.finish();inside.finish();
  return { roof, glazing };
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
    part(nf,mats.paint,[[.718,.527,2.31],[.711,.523,2.31],[.794,.599,2.12],[.820,.591,2.12]]);
    part(nf,mats.trim,[[.752,.185,2.246],[.832,.355,2.125],[.820,.162,2.111],[.736,.155,2.263]]);

    part(tf,mats.paint,[[.64,.384,-2.305],[.807,.510,-2.301],[.845,.484,-2.212],[.835,.30,-2.211],[.738,.208,-2.271]]);
    part(tf,mats.fender,[[.788,.585,-2.329],[.807,.510,-2.301],[.845,.484,-2.212],[.846,.744,-2.21],[.755,.708,-2.312]]);
    part(tf,mats.redLens,[[.275,.612,-2.331],[.755,.596,-2.331],[.771,.668,-2.323],[.277,.677,-2.324]]);
    part(tf,mats.tail,[[.297,.631,-2.333],[.743,.615,-2.333],[.752,.645,-2.328],[.300,.655,-2.328]]);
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
    link(wing,'swept-wing-upright',[side*.58,.795,-1.91],[side*.61,1.158,-2.038],.043,mats.trim,.115);
    const end=chamfered(wing,'wing-tip-cap',.035,.071,.279,.013,[side*.855,1.159,-1.966],mats.trim);
    end.rotation.x=-.06;
  }
  blade.finish();
  mergeMeshes(wing,{recursive:true});
  return wing;
}

function buildCabin(shell, mats, layout, reduced, mirrors) {
  const cabin=region(shell,'veloce-gt-2plus2-cabin');
  const trim=facets(cabin,'closed-interior-tub');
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
  for(const side of [-1,1]) {
    const profile=(y,z,x)=>[side*x,y,z];
    trim.polygon(mats.leather,[profile(.27,.91,.74),profile(.27,-1.70,.74),profile(.819,-1.70,.759),profile(.815,.91,.734)]);
    trim.polygon(mats.satin,[profile(.805,.80,.722),profile(.831,-.90,.741),profile(.760,-.90,.718),profile(.733,.80,.698)]);
    trim.polygon(mats.trim,[profile(.57,.62,.74),profile(.57,-.82,.74),profile(.666,-.83,.658),profile(.688,.61,.658)]);
    trim.polygon(mats.satin,[profile(.824,-1.04,.743),profile(.83,-1.62,.749),profile(.774,-1.62,.562),profile(.757,-1.04,.562)]);
    trim.polygon(mats.leather,[profile(.757,-1.04,.562),profile(.774,-1.62,.562),profile(.29,-1.62,.562),profile(.29,-1.04,.562)]);
    trim.polygon(mats.leather,[profile(.824,-1.04,.743),profile(.757,-1.04,.562),profile(.29,-1.04,.562),profile(.29,-1.04,.743)]);
    if(!reduced) {
      link(fine,'satin-door-inlay',profile(.788,.61,.704),profile(.811,-.75,.718),.009,mats.satin);
      chamfered(fine,'inner-door-release',.017,.026,.102,.006,[side*.697,.755,.38],mats.silver);
      box(fine,'window-control',[.041,.009,.14],[side*.675,.680,.25],mats.well);
    }
  }
  trim.finish();
  const seat=(side, rearSeat)=>{
    const x=side*(rearSeat?.326:.365),z=rearSeat?-1.24:-.46;
    const group=region(cabin,rearSeat?'rear-seat-'+side:'front-seat-'+side);
    const width=rearSeat?.388:.446;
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
  const [cx,cy,cz]=layout.cluster.position;
  chamfered(cabin,'instrument-binnacle',.350,.123,.192,.031,layout.cluster.binnacle,mats.trim);
  const cowl=facets(cabin,'binnacle-side-sweep');
  for(const side of [-1,1]){
    const x=cx+side*.164;
    cowl.polygon(mats.trim,[[x,.920,.39],[x,1.019,.433],[x+side*.076,.922,.537],[x+side*.064,.890,.445]]);
  }
  cowl.finish();
  const display=(name,w,h,position,content)=>{
    const {canvas,context,texture}=drawTexture(384,96,content);
    const mesh=new THREE.Mesh(new THREE.PlaneGeometry(w,h),
      new THREE.MeshBasicMaterial({map:texture, toneMapped:false}));
    mesh.name=name;mesh.position.fromArray(position);mesh.rotation.y=Math.PI;cabin.add(mesh);
    return {canvas,context,texture,lastUpdate:-Infinity,label:'VELOCE  /  GT',accent:'#9fcf72'};
  };
  cabin.userData.cockpitDisplay=display('cockpit-instrument-display',.293,.080,[cx,cy,cz],()=>{});
  updateCockpitDisplay(cabin.userData.cockpitDisplay,{speed:0,gear:1,rpm:0});
  chamfered(cabin,'inset-infotainment-bezel',.306,.145,.093,.016,[-.087,.907,.50],mats.well);
  display('infotainment-display',.270,.105,[-.087,.911,.451],(ctx,w,h)=>{
    ctx.fillStyle='#091116';ctx.fillRect(0,0,w,h);
    ctx.fillStyle='#afcf8c';ctx.font='700 20px Arial';ctx.fillText('APEX   /   GT CONTROL',22,25);
    for(let i=0;i<3;i++){ctx.fillStyle='#242d36';ctx.fillRect(24,37+i*17,332,10);ctx.fillStyle='#a8ca72';ctx.fillRect(24,37+i*17,231-i*40,4);}
  });
  const console=chamfered(cabin,'centre-console-bridge',.264,.225,1.12,.026,[0,.470,.022],mats.trim);
  console.rotation.x=-.16;
  chamfered(cabin,'armrest-leather',.233,.055,.31,.025,[0,.574,-.397],mats.leather);
  chamfered(cabin,'shift-gate-red-surround',.132,.020,.154,.011,[0,.610,.14],mats.red);
  chamfered(cabin,'shift-gate',.106,.022,.123,.008,[0,.624,.14],mats.well);
  link(cabin,'transmission-selector',[0,.627,.14],[0,.725,.173],.026,mats.silver);
  chamfered(cabin,'selector-grip',.065,.051,.079,.014,[0,.739,.175],mats.satin);
  for(const x of [-.178,-.088,.002]) {
    const mesh=new THREE.Mesh(new THREE.CylinderGeometry(.024,.024,.019,reduced?8:12),mats.silver);
    mesh.name='climate-control-knob';mesh.rotation.x=Math.PI/2;mesh.position.set(x,.788,.435);cabin.add(mesh);
  }
  for(const x of [-.61,.614]) {
    chamfered(cabin,'dash-air-outlet',.129,.060,.019,.012,[x,.825,.560],mats.well);
    if(!reduced) for(let i=0;i<3;i++) box(fine,'vent-vane',[.098,.005,.012],[x,.812+i*.013,.547],mats.satin);
  }
  for(const [i,x] of [.228,.337,.444].entries()){
    link(cabin,'pedal-arm',[x,.46,.89],[x,.331,.779],.017,mats.well);
    const pedal=chamfered(cabin,'pedal',i===2?.038:.058,.059,.014,.006,[x,.341,.763],mats.satin);
    pedal.rotation.x=-.26;
  }
  const steering=buildSteeringWheel(layout.wheel,{reduced});
  box(steering,'red-twelve-oclock-marker',[.025,.014,.016],[0,layout.wheel.width/2-.009,-.012],mats.red);
  cabin.add(steering);
  const [wx,wy,wz]=layout.wheel.position;
  link(cabin,'steering-column',[wx,wy,wz+.023],[wx,wy-.072,wz+.354],.053,mats.well);
  cabin.userData.steering=steering;
  cabin.userData.eye={...layout.eye};
  const mirror=buildInteriorMirror({position:layout.mirrors.centre,mount:layout.mirrorMount,width:.227,height:.065});
  cabin.add(mirror.group);
  mirrors.push({mesh:mirror.surface,region:'centre'});
  mergeMeshes(cabin,{recursive:true,exclude:[...seats,lod,steering,mirror.group,cabin.getObjectByName('cockpit-instrument-display')]});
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

export function buildVeloceGT(spec, common, { detail, number = 1 } = {}) {
  const reduced=detail==='reduced';
  const layout=getCockpitLayout(spec);
  const root=new THREE.Group(), shell=region(root,'veloce-independent-gt-coupe');
  const mats={
    paint:material(spec.color,'rosso-paint',.41,.14),
    fender:material(new THREE.Color(spec.color).multiplyScalar(.81),'paint-recess',.45,.13),
    white:material(0xf5f3f4,'racing-white',.47,.08),
    trim:material(0x242831,'graphite',.63),
    well:material(0x101317,'matte-black',.83),
    satin:material(0x515b69,'satin',.55,.24),
    silver:material(0xa9b2bf,'brushed-metal',.38,.54),
    leather:material(0x424b59,'stitched-leather',.78),
    fabric:material(0x515c6e,'seat-insert',.93),
    stitch:material(0x929cab,'contrast-stitch',.81),
    red:material(0xc5263e,'red-accent',.67),
    glass:new THREE.MeshStandardMaterial({name:'tinted-glass',color:0x22354d,roughness:.20,metalness:.05,
      transparent:true,opacity:.62,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
    innerGlass:new THREE.MeshBasicMaterial({name:'windscreen-tint',color:0x95acc7,opacity:.022,
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
    redLens:common.redlight, tail:common.tailEmitter, head:common.headlightEmitter, reverse:common.reverseLens,
  };
  for(const mat of [mats.tail,mats.head,mats.reverse,mats.redLens]) mat.side=THREE.DoubleSide;
  for(const mat of [mats.leather,mats.fabric,mats.satin]) {
    mat.emissive.set(0x21262e);mat.emissiveIntensity=.21;
  }
  // The shared model contract exposes the exact body paint for the garage,
  // car batching, and per-player/custom online colours.
  common.paint=mats.paint;
  buildBodyside(shell,spec,mats,reduced,number);
  const {roof,glazing}=buildUpperBody(shell,mats,reduced);
  buildFascias(shell,mats,reduced);
  const wing=buildWing(shell,mats);
  const mirrors=[];
  const {cabin,lod}=buildCabin(shell,mats,layout,reduced,mirrors);
  const sideMirrors=[];
  for(const side of [-1,1]) {
    const key=side===1?'left':'right', position=layout.mirrors[key];
    link(shell,'door-mirror-low-stem',[side*.765,.825,.612],[position[0]-side*.042,position[1]-.019,position[2]+.048],.027,mats.trim,.043);
    const {group,surface}=buildSideMirror({side,position,material:mats.paint,frameMaterial:mats.well,yaw:.25});
    shell.add(group);
    sideMirrors.push(group);
    mirrors.push({mesh:surface,region:key});
  }
  driverFigure(cabin,mats,reduced);
  mergeMeshes(shell,{recursive:true,exclude:[cabin,roof,glazing,wing,...sideMirrors]});
  const wheels=[];
  const radius=spec.body.wheelR;
  for(const frontAxle of [true,false])for(const side of [-1,1]) {
    const z=spec.phys.wb*.5*(frontAxle?1:-1);
    const x=side*(frontAxle?spec.body.track:1.56)*.5;
    const wheel=region(root,`veloce-wheel-${frontAxle?'front':'rear'}-${side}`);
    const assembly=wheelAssembly({r:radius,width:frontAxle?.225:.244,style:'spoke',spokes:5,
      caliper:0xa9273e,hubColor:0xbb253d,dir:side,detail:reduced?'reduced':'full',surfaceDetail:false});
    wheel.position.set(x,radius,z);
    wheel.add(assembly);
    wheel.userData={front:frontAxle,hx:x,hz:z,spin:assembly.userData.spin,discMat:assembly.userData.discMat};
    wheels.push(wheel);
  }
  return {group:root,shell,cabin,greenhouse:glazing,wheels,visualLOD:lod,shellY:0,mirrorSurfaces:mirrors,
    roofPanel:roof,exteriorMirrors:[],handlesNumberDecals:true};
}
