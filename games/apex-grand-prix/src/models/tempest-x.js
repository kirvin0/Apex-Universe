import * as THREE from '../../vendor/three.module.js';
import { wheelAssembly, updateCockpitDisplay, mergeMeshes } from '../carart.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { region, facets, drawTexture, material, box, link, chamfered } from './mesh-parts.js';
import { buildSideMirror } from './side-mirror.js';
import { buildInteriorMirror } from './interior-mirror.js';
import { buildSteeringWheel } from './steering-wheel.js';

import { fitTempestCabin } from './tempest-cabin.js';

const {lerp}=THREE.MathUtils;
const NOSE=2.31, TAIL=-2.31, SILL=.141, ARCH=.421;
// Longitudinal hard points for the wedge. Each section independently controls the
// front and rear fender peaks, the dark side break, and the height of the hood centre.
const SECTIONS=[
  [TAIL,.880,.615,.628],[-2.19,.950,.690,.701],[-1.96,.996,.763,.754],
  [-1.62,1.024,.825,.797],[-1.275,1.03,.842,.771],[-.97,.994,.812,.735],
  [-.82,.945,.774,.704],[-.37,.888,.719,.689],[.14,.886,.711,.677],
  [.81,.941,.745,.655],[1.06,1.011,.803,.611],[1.275,1.03,.808,.574],
  [1.53,.997,.724,.504],[1.80,.946,.615,.441],[2.08,.846,.465,.391],[NOSE,.663,.351,.361],
];
const mirror=(points,side)=>points.map(([x,y,z])=>[x*side,y,z]);

function section(z) {
  const j=SECTIONS.findIndex(row=>row[0]>=z-1e-7);
  if(j<=0)return SECTIONS[j===0?0:SECTIONS.length-1].slice(1);
  const a=SECTIONS[j-1],b=SECTIONS[j],t=(z-a[0])/(b[0]-a[0]);
  return [lerp(a[1],b[1],t),lerp(a[2],b[2],t),lerp(a[3],b[3],t)];
}

function doorMap(number,side) {
  return drawTexture(1024,256,(ctx,w,h)=>{
    const X=z=>(NOSE-z)/(NOSE-TAIL)*w;
    const Y=y=>(1-y)*h;
    function print(color,points){
      ctx.beginPath();points.forEach(([z,y],i)=>i?ctx.lineTo(X(z),Y(y)):ctx.moveTo(X(z),Y(y)));
      ctx.closePath();ctx.fillStyle=color;ctx.fill();
    }
    print('#8c939e',[[1.02,.383],[.79,.463],[-.30,.568],[-1.51,.714],[-1.87,.66],[-1.39,.515],[.80,.293]]);
    print('#d9dde3',[[1.01,.357],[.66,.414],[-.28,.516],[-1.45,.666],[-1.76,.603],[-1.48,.512],[.68,.285]]);
    print('#1e2328',[[.87,.275],[.48,.339],[-.26,.411],[-1.58,.553],[-1.71,.47],[-1.50,.299],[.60,.198]]);
    ctx.beginPath();ctx.strokeStyle='#604819';ctx.lineWidth=1.5;
    for(const [i,[z,y]] of [[.795,.718],[.69,.41],[.56,.215],[-.60,.218],[-.90,.577],[-.82,.755]].entries()){
      if(i)ctx.lineTo(X(z),Y(y));else ctx.moveTo(X(z),Y(y));
    }
    ctx.stroke();
    ctx.save();ctx.translate(X(.22),Y(.473));ctx.scale(side,1);
    ctx.fillStyle='#1e2328';ctx.strokeStyle='#e7e9ed';ctx.lineWidth=3;
    ctx.beginPath();ctx.moveTo(-42,-57);ctx.lineTo(42,-62);ctx.lineTo(45,51);ctx.lineTo(-42,57);ctx.closePath();ctx.fill();ctx.stroke();
    ctx.fillStyle='#fff';ctx.font='italic 900 95px Arial';ctx.textAlign='center';ctx.fillText(String(number),0,32);ctx.restore();
    ctx.save();ctx.translate(X(-.20),Y(.31));ctx.scale(side,1);
    ctx.fillStyle='#eef1f4';ctx.font='italic 900 29px Arial';ctx.textAlign='center';ctx.fillText('APEX',0,0);ctx.restore();
  }).texture;
}

function flanks(shell,mats,spec,reduced,number) {
  const body=facets(shell,'tempest-formed-flank');
  const vent=facets(shell,'deep-side-intake');
  const axle=spec.phys.wb*.5;
  const cuts=new Set([...SECTIONS.map(s=>s[0]),-.81,-.43]);
  const steps=reduced?8:14;
  for(const at of [-axle,axle]){
    cuts.add(at-ARCH-.002);cuts.add(at+ARCH+.002);
    for(let i=0;i<=steps;i++)cuts.add(at+ARCH*Math.cos(i*Math.PI/steps));
  }
  const stations=[...cuts].sort((a,b)=>a-b);
  function contour(z) {
    const [w,high]=section(z);
    const d=Math.abs(Math.abs(z)-axle);
    const cut=d>ARCH+1e-8?SILL:.345+Math.sqrt(Math.max(0,ARCH*ARCH-d*d));
    return [[w-.062,cut,z],[w,Math.max(cut+.016,high-.099),z],[w-.031,high,z]];
  }
  for(const side of [-1,1]){
    const sideDecal=new THREE.MeshStandardMaterial({name:'tempest-livery',map:doorMap(number,side),
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true,
      polygonOffset:true,polygonOffsetFactor:-2,polygonOffsetUnits:-2,roughness:.53});
    const face=(mat,q)=>body.polygon(mat,mirror(q,side));
    const print=q=>body.polygon(sideDecal,mirror(q.map(([x,y,z])=>[x+.0017,y,z]),side),
      q.map(([,y,z])=>[(NOSE-z)/(NOSE-TAIL),y]));
    for(let i=1;i<stations.length;i++){
      const a=contour(stations[i-1]),b=contour(stations[i]);
      const centre=(a[0][2]+b[0][2])*.5;
      const duct=centre>-.81&&centre<-.43;
      if(!duct){
        const skin=[a[0],a[1],b[1],b[0]];
        face(mats.paint,skin);
        if(centre>-.82&&centre<.87)print(skin);
      } else {
        // The skin ends at the mouth: short returns lead into a recessed,
        // louvred duct. The rear rim opens wider into the mid-engine shoulder.
        const mouth=(s)=>{
          const z=s[0][2],t=(-z-.43)/.38;
          return [[lerp(s[0][0],s[1][0],.22),lerp(s[0][1],s[1][1],.22),z+(1-t)*.09],
            [lerp(s[0][0],s[1][0],.96),lerp(s[0][1],s[1][1],.96),z-.055]];
        };
        const ma=mouth(a),mb=mouth(b);
        for(const q of [[a[0],ma[0],mb[0],b[0]],[ma[1],a[1],b[1],mb[1]]]){face(mats.paint,q);print(q);}
        const inboard=([x,y,z])=>[x-.113,lerp(y,.44,.18),z-.039];
        const inner=[inboard(ma[0]),inboard(ma[1]),inboard(mb[1]),inboard(mb[0])];
        const outer=[ma[0],ma[1],mb[1],mb[0]];
        vent.polygon(mats.deep,mirror(inner,side));
        for(const j of [0,1,2,3]){
          const next=(j+1)%4;
          vent.polygon(j===1?mats.graphite:mats.carbon,mirror([outer[j],outer[next],inner[next],inner[j]],side));
        }
        if(!reduced){
          for(let j=1;j<5;j++){
            const t=j/5;
            const at=(q,rise)=>[lerp(q[0][0],q[1][0],t)+rise,lerp(q[0][1],q[1][1],t),q[0][2]];
            const p=at([inner[0],inner[1]],.023),q=at([inner[3],inner[2]],.023);
            vent.polygon(mats.graphite,mirror([p,q,[q[0]+.029,q[1]+.015,q[2]],[p[0]+.029,p[1]+.015,p[2]]],side));
          }
        }
      }
      const shoulder=[a[1],a[2],b[2],b[1]];
      face(mats.paint,shoulder);
      const inArch=Math.abs(Math.abs(centre)-axle)<ARCH;
      const p=a[0],q=b[0],inner=inArch?.62:.73;
      face(mats.carbon,[p,q,[inner,q[1]-.008,q[2]],[inner,p[1]-.008,p[2]]]);
      if(inArch)face(mats.deep,[[inner,p[1]-.008,p[2]],[inner,q[1]-.008,q[2]],[inner,.123,q[2]],[inner,.123,p[2]]]);
    }
    face(mats.carbon,[[.945,.139,.84],[.996,.125,-.84],[.955,.233,-.75],[.916,.220,.69]]);
    face(mats.graphite,[[.953,.155,.79],[.994,.142,-.76],[.970,.166,-.77],[.951,.180,.77]]);
    chamfered(shell,'flush-supercar-door-handle',.023,.029,.108,.006,[side*.872,.687,-.269],mats.carbon);
  }
  body.finish();vent.finish();
}

function topSurfaces(shell,mats,reduced) {
  const roof=region(shell,'tempest-low-roof');
  const glazing=region(shell,'tempest-glazing');
  const outer=region(glazing,'exterior-laminated-glass'),inner=region(glazing,'clear-cockpit-windscreen');
  glazing.userData.exteriorCanopy=outer;glazing.userData.frontGlass=inner;
  const panels=facets(shell,'wedge-hood-and-rear-deck'), lid=facets(roof,'roof-panel'),
    panes=facets(outer,'window'), wind=facets(inner,'windshield-inner');
  const frontB=[.710,.722,.845],frontT=[.527,1.124,.087],rearT=[.558,1.111,-.768],rearB=[.692,.791,-1.65];
  function upper(z,u) {
    const [w,shoulder,crown]=section(z),x=Math.abs(u);
    const archWeight=Math.max(0,1-Math.abs(Math.abs(z)-1.275)/.55);
    const archShoulder=lerp(crown+.018,shoulder,.61)+.091*archWeight;
    const y=x<.54?lerp(crown,crown+.018,x/.54):x<.82?
      lerp(crown+.018,archShoulder,(x-.54)/.28):lerp(archShoulder,shoulder,(x-.82)/.18);
    return [u*(w-.031),y,z];
  }
  for(const side of [-1,1]){
    for(let index=0;index<7;index++){
      const z=.865+index*.094;
      const a=upper(z,side*.418),b=upper(z,side*.574);
      a[1]+=.006;b[1]+=.006;
      link(shell,'bonnet-extractor-louvre',a,b,.008,mats.graphite,.017);
    }
  }
  const bands=[-1,-.82,-.58,-.41,-.155,-.137,0,.137,.155,.41,.58,.82,1];
  function patch(part,a,b,point,kind){
    for(let i=1;i<bands.length;i++){
      const u=bands[i-1],v=bands[i],x=Math.abs((u+v)*.5);
      const mat=x<.137?mats.stripe:x<.155?mats.graphite:kind==='bonnet'&&a>=.81&&b<=1.53&&x>.41&&x<.58?mats.carbon:mats.paint;
      const q=[point(a,u),point(a,v),point(b,v),point(b,u)];
      part.polygon(mat,kind==='roof'?q:q.reverse());
    }
  }
  for(let i=1;i<SECTIONS.length;i++){
    const a=SECTIONS[i-1][0],b=SECTIONS[i][0];
    if(b===NOSE){
      // Form each lens and its black frame from the hood itself.
      for(let j=1;j<bands.length;j++){
        const u=bands[j-1],v=bands[j],x=Math.abs((u+v)*.5);
        const point=(t,w)=>upper(lerp(a,b,t),w);
        const row=(t0,t1,mat)=>panels.polygon(mat,[point(t1,u),point(t1,v),point(t0,v),point(t0,u)]);
        if(x>.58){
          row(0,.27,mats.paint);row(.27,.40,mats.deep);
          row(.40,.58,mats.head);row(.58,.72,mats.deep);row(.72,1,mats.paint);
        }else row(0,1,x<.137?mats.stripe:x<.155?mats.graphite:mats.paint);
      }
    }else if(a>=.81||b<=-1.62)patch(panels,a,b,upper,a>=.81?'bonnet':'tail');
    else {
      for(const side of [-1,1]){
        const sill=z=>[side*lerp(.692,.710,(z+1.62)/2.43),lerp(.791,.722,(z+1.62)/2.43),z];
        panels.polygon(mats.paint,[upper(a,side),sill(a),sill(b),upper(b,side)]);
      }
    }
  }
  panels.polygon(mats.paint,[upper(.81,-1),upper(.81,1),frontB,[-frontB[0],frontB[1],frontB[2]]]);
  panels.polygon(mats.paint,[upper(-1.62,1),upper(-1.62,-1),[-rearB[0],rearB[1],rearB[2]],rearB]);
  const windshield=[...mirror([frontB],-1),frontB,frontT,...mirror([frontT],-1)];
  panes.polygon(mats.glass,windshield);wind.polygon(mats.innerGlass,windshield);
  panes.polygon(mats.glass,[rearT,...mirror([rearT,rearB],-1),rearB]);
  const roofStations=[[.087,.527,1.124,1.145],[-.10,.554,1.137,1.16],[-.49,.571,1.132,1.155],[-.768,.558,1.111,1.133]];
  const roofPoint=([z,w,y,c],u)=>[u*w,lerp(c,y,u*u),z];
  for(let i=1;i<roofStations.length;i++){
    const a=roofStations[i-1],b=roofStations[i];
    patch(lid,a,b,roofPoint,'roof');
    lid.polygon(mats.fabric,[[-a[1],a[2]-.017,a[0]],[a[1],a[2]-.017,a[0]],[b[1],b[2]-.017,b[0]],[-b[1],b[2]-.017,b[0]]]);
    for(const side of [-1,1]){
      const p=roofPoint(a,side),q=roofPoint(b,side);
      lid.polygon(mats.paint,[p,q,[q[0],q[1]-.022,q[2]],[p[0],p[1]-.022,p[2]]]);
    }
  }
  for(const side of [-1,1]){
    const q=points=>mirror(points,side);
    const doorRear=[.711,.758,-.845],doorTop=[.563,1.122,-.596],quarter=[.707,.787,-1.370];
    panes.polygon(mats.glass,q([frontB,frontT,doorTop,doorRear]));
    panes.polygon(mats.glass,q([doorRear,doorTop,rearT,quarter]));
    panels.polygon(mats.paint,q([doorTop,rearT,rearB,quarter]));
    link(shell,'swept-a-pillar',...q([frontB,frontT]),.033,mats.carbon,.038);
    link(shell,'coupe-b-pillar',...q([doorRear,doorTop]),.032,mats.carbon,.041);
    link(shell,'coupe-window-seal',...q([frontB,quarter]),.018,mats.carbon);
  }
  const vent=facets(shell,'engine-deck-cooling');
  if(!reduced)for(let i=0;i<5;i++){
    const z=-1.70-i*.062;
    const point=(at,u,raise)=>{const [x,y]=upper(at,u);return [x,y+raise,at];};
    for(const side of [-1,1])vent.polygon(mats.carbon,[
      point(z,side*.184,.019),point(z,side*.464,.019),
      point(z-.023,side*.464,.004),point(z-.023,side*.184,.004),
    ]);
  }
  vent.finish();panels.finish();lid.finish();panes.finish();wind.finish();
  return {roof,glazing};
}

function aeroEnds(shell,mats,reduced) {
  const nose=region(shell,'tempest-fascia'), tail=region(shell,'tempest-diffuser');
  const front=facets(nose,'split-front-ducts'), rear=facets(tail,'exhaust-and-diffuser');
  const shoulder=section(NOSE);
  const edge=[[-(shoulder[0]-.031),shoulder[1],NOSE],[-.34,.377,NOSE],[0,.361,NOSE],[.34,.377,NOSE],[shoulder[0]-.031,shoulder[1],NOSE]];
  for(let i=1;i<edge.length;i++){
    const a=edge[i-1],b=edge[i];
    front.polygon(mats.paint,[a,b,[b[0],b[1]-.046,b[2]-.025],[a[0],a[1]-.046,a[2]-.025]]);
  }
  const lip=[[-.955,.094,1.95],[-.781,.087,2.214],[-.552,.091,2.31],[.552,.091,2.31],[.781,.087,2.214],[.955,.094,1.95]];
  front.polygon(mats.graphite,[...lip,[.877,.105,1.873],[-.877,.105,1.873]]);
  for(let i=1;i<lip.length;i++){
    const a=lip[i-1],b=lip[i];
    front.polygon(mats.carbon,[a,b,[b[0],b[1]-.028,b[2]],[a[0],a[1]-.028,a[2]]]);
  }
  front.polygon(mats.deep,[[-.483,.127,2.176],[.483,.127,2.176],[.405,.323,2.245],[-.405,.323,2.245]]);
  front.polygon(mats.carbon,[[-.515,.097,2.31],[.515,.097,2.31],[.483,.127,2.176],[-.483,.127,2.176]]);
  rear.polygon(mats.carbon,[[-.88,.100,-2.157],[.88,.100,-2.157],[.91,.275,-2.158],[-.91,.275,-2.158]]);
  rear.polygon(mats.deep,[[-.908,.262,-2.211],[.908,.262,-2.211],[.822,.463,-2.274],[-.822,.463,-2.274]]);
  rear.polygon(mats.carbon,[[-.916,.443,-2.250],[.916,.443,-2.250],[.849,.654,-2.309],[-.849,.654,-2.309]]);
  for(const side of [-1,1]){
    const face=(part,mat,q)=>part.polygon(mat,mirror(q,side));
    face(front,mats.deep,[[.51,.122,2.171],[.847,.129,1.969],[.780,.346,2.066],[.523,.330,2.171]]);
    face(front,mats.carbon,[[.417,.112,2.274],[.523,.330,2.171],[.444,.380,2.261],[.342,.126,2.267]]);
    face(front,mats.graphite,[[.481,.102,2.260],[.791,.106,2.088],[.847,.129,1.969],[.51,.122,2.171]]);
    face(front,mats.paint,[[.544,.332,2.276],[.767,.312,2.145],[.882,.443,2.023],[.813,.464,2.08],[.607,.375,2.287]]);
    face(front,mats.paint,[[.767,.312,2.145],[.781,.087,2.214],[.955,.094,1.95],[.884,.340,2.023],[.882,.443,2.023]]);
    face(front,mats.carbon,[[.672,.126,2.182],[.723,.131,2.161],[.735,.328,2.133],[.703,.326,2.153]]);
    face(rear,mats.paint,[[.849,.654,-2.309],[.916,.443,-2.250],[.996,.527,-1.96],[.95,.690,-2.19]]);
    face(rear,mats.redLens,[[.243,.512,-2.294],[.793,.501,-2.302],[.845,.572,-2.318],[.292,.583,-2.314]]);
    face(rear,mats.tail,[[.273,.535,-2.307],[.797,.526,-2.313],[.818,.548,-2.319],[.286,.555,-2.319]]);
    face(rear,mats.graphite,[[.214,.402,-2.292],[.842,.420,-2.251],[.938,.346,-2.178],[.880,.137,-2.269],[.807,.125,-2.284],[.770,.347,-2.276],[.221,.342,-2.304]]);
    face(rear,mats.carbon,[[.807,.125,-2.284],[.971,.122,-2.162],[.994,.225,-2.016],[.938,.346,-2.178],[.880,.137,-2.269]]);
    face(rear,mats.reverse,[[.772,.465,-2.287],[.840,.462,-2.282],[.851,.481,-2.285],[.783,.485,-2.291]]);
  }
  rear.polygon(mats.graphite,[[-.928,.123,-2.260],[.928,.123,-2.260],[.911,.089,-2.159],[-.911,.089,-2.159]]);
  for(const x of [-.662,-.43,-.235,.235,.43,.662]){
    const fin=facets(tail,'sloped-diffuser-strake'),w=.020;
    const q=[[x-w,.099,-2.243],[x-w,.128,-1.885],[x-w,.220,-1.888],[x-w,.350,-2.235]];
    const p=q.map(([x,y,z])=>[x+2*w,y,z]);
    fin.polygon(mats.carbon,q);fin.polygon(mats.carbon,p);
    for(let i=0;i<4;i++){const n=(i+1)%4;fin.polygon(i===3?mats.graphite:mats.carbon,[q[i],q[n],p[n],p[i]]);}
    fin.finish();
  }
  chamfered(tail,'centre-exhaust-alloy',.228,.111,.058,.023,[0,.365,-2.278],mats.silver);
  chamfered(tail,'centre-exhaust-bore',.169,.064,.054,.014,[0,.369,-2.289],mats.deep);
  box(shell,'flat-splitter-undertray',[1.49,.035,4.07],[0,.121,-.020],mats.carbon);
  const badge=drawTexture(192,64,(ctx,w,h)=>{
    ctx.fillStyle='#f4f5f8';ctx.font='italic 900 47px Arial';ctx.textAlign='center';ctx.fillText('APEX',w/2,h*.77);
  }).texture;
  const logo=new THREE.Mesh(new THREE.PlaneGeometry(.288,.081),new THREE.MeshBasicMaterial({map:badge,transparent:true,depthWrite:false}));
  logo.name='apex-rear-badge';logo.rotation.y=Math.PI;logo.position.set(0,.555,-2.322);tail.add(logo);
  if(!reduced){
    for(const x of [-.20,0,.20]) {
      const strut=box(nose,'intake-vertical-fin',[.016,.215,.111],[x,.218,2.237],mats.carbon);
      strut.rotation.x=-.18;
    }
  }
  front.finish();rear.finish();
}

function rearWing(shell,mats) {
  const wing=region(shell,'tempest-wide-aerofoil'), foil=facets(wing,'sealed-wing');
  const points=[
    [-.984,1.079,-1.88],[-.741,1.099,-1.745],[-.38,1.11,-1.715],[.38,1.11,-1.715],[.741,1.099,-1.745],[.984,1.079,-1.88],
  ];
  const rows=points.map(([x,y,z])=>[[x,y,z],[x,y+.032,z-.127],[x,y+.018,z-.324],[x,y-.023,z-.293]]);
  for(let i=1;i<rows.length;i++)for(let j=0;j<4;j++){
    const n=(j+1)%4;
    foil.polygon(i===1||i===rows.length-1?mats.paint:j===0?mats.graphite:mats.carbon,
      [rows[i-1][j],rows[i][j],rows[i][n],rows[i-1][n]]);
  }
  foil.polygon(mats.paint,rows[0]);foil.polygon(mats.paint,rows.at(-1));
  for(const side of [-1,1]){
    link(wing,'rear-wing-pylon',[side*.465,.777,-1.869],[side*.584,1.096,-1.996],.054,mats.carbon,.123);
    chamfered(wing,'blade-endplate',.039,.084,.259,.016,[side*.965,1.088,-2.028],mats.paint);
  }
  foil.finish();mergeMeshes(wing,{recursive:true});return wing;
}

// Aim the optical normal halfway between the driver and the rear lane.
function aimMirror(group,surface,role,layout,side){
  const eye=new THREE.Vector3(layout.eye.x,layout.eye.y,layout.eye.z);
  const centre=group.position.clone();
  const target=new THREE.Vector3(side*2.1,1,-18);
  const aim=eye.sub(centre).normalize().add(target.sub(centre).normalize()).normalize();
  const stem=group.getObjectByName('short-ceiling-mirror-stem');
  const oldStem=stem?.position.clone(),oldRotation=stem?.quaternion.clone();
  group.quaternion.setFromUnitVectors(new THREE.Vector3(0,0,-1),aim);
  if(stem){
    const inverse=group.quaternion.clone().invert();
    stem.position.copy(oldStem).applyQuaternion(inverse);
    stem.quaternion.copy(inverse).multiply(oldRotation);
  }
  Object.assign(group.userData,{native_cockpit_role:role,mirror_radius:side?.95:0,
    mirror_size:side?[.166,.064]:[.200,.046]});
  surface.userData.native_display_surface=true;
}

function cockpit(shell,mats,layout,reduced,mirrors) {
  const cabin=region(shell,'tempest-cockpit-2plus0');
  const lod=new THREE.LOD();
  const detail=new THREE.Group();
  lod.addLevel(detail,0);lod.addLevel(new THREE.Group(),17,.12);cabin.add(lod);
  box(cabin,'closed-cockpit-floor',[1.398,.048,1.87],[0,.228,-.057],mats.deep);
  box(cabin,'insulated-mid-engine-bulkhead',[1.353,.599,.083],[0,.535,-.975],mats.carbon);
  box(cabin,'forward-firewall',[1.409,.488,.065],[0,.473,.86],mats.carbon);
  box(cabin,'rear-shelf',[1.34,.041,.267],[0,.765,-.876],mats.fabric);
  const tub=facets(cabin,'angular-cockpit-tub');
  for(const side of [-1,1]){
    const q=(mat,points)=>tub.polygon(mat,mirror(points,side));
    q(mats.carbon,[[.694,.237,.891],[.694,.237,-.997],[.720,.747,-.997],[.708,.721,.891]]);
    q(mats.fabric,[[.704,.69,.748],[.722,.733,-.816],[.670,.573,-.725],[.666,.576,.58]]);
    q(mats.graphite,[[.668,.564,.55],[.671,.569,-.746],[.602,.510,-.662],[.613,.502,.43]]);
    q(mats.paint,[[.673,.580,.535],[.677,.586,-.732],[.674,.599,-.746],[.670,.594,.554]]);
    chamfered(cabin,'flush-interior-door-pull',.025,.033,.119,.007,[side*.658,.650,.278],mats.silver);
    link(cabin,'pillar-interior-wrap',[side*.682,.724,.831],[side*.511,1.096,.098],.027,mats.fabric,.036);
  }
  tub.finish();
  const seats=[];
  for(const side of [-1,1]){
    const seat=region(cabin,'tempest-seat-'+side),x=side*.347;
    chamfered(seat,'shaped-seat-base',.413,.103,.484,.033,[x,.323,-.363],mats.fabric);
    const back=chamfered(seat,'composite-bucket-back',.423,.48,.105,.059,[x,.562,-.587],mats.fabric);
    back.rotation.x=.19;
    chamfered(seat,'integrated-headrest',.228,.163,.108,.034,[x,.841,-.647],mats.carbon);
    for(const n of [-1,1]){
      link(seat,'side-bolster',[x+n*.172,.374,-.138],[x+n*.190,.418,-.541],.062,mats.graphite,.064);
      link(seat,'shoulder-bolster',[x+n*.168,.389,-.530],[x+n*.201,.752,-.577],.054,mats.carbon,.074);
    }
    if(!reduced){
      link(detail,'seat-back-yellow-inlay',[x,.392,-.524],[x,.767,-.584],.035,mats.welt,.006);
      link(detail,'seat-base-yellow-inlay',[x,.381,-.168],[x,.397,-.494],.035,mats.welt,.006);
    }
    mergeMeshes(seat,{recursive:true});seats.push(seat);
  }
  const dash=facets(cabin,'low-layered-dashboard');
  const rail=[[-.692,.711,.616],[-.46,.742,.566],[-.17,.758,.481],[.06,.775,.465],[.38,.805,.427],[.563,.767,.514],[.697,.731,.628]];
  for(let i=1;i<rail.length;i++){
    const a=rail[i-1],b=rail[i];
    const top=([x,y,z])=>[x,y+.016,z+.199];
    const under=([x,y,z])=>[x,y-.137,z+.032];
    dash.polygon(mats.graphite,[a,b,top(b),top(a)]);
    dash.polygon(mats.carbon,[a,under(a),under(b),b]);
    const inlay=([x,y,z])=>[x,y-.018,z+.001];
    dash.polygon(mats.paint,[a,b,inlay(b),inlay(a)]);
  }
  dash.finish();
  const display=(name,w,h,position,draw)=>{
    const data=drawTexture(384,96,draw);
    const face=new THREE.Mesh(new THREE.PlaneGeometry(w,h),new THREE.MeshBasicMaterial({map:data.texture,toneMapped:false}));
    face.name=name;face.rotation.y=Math.PI;face.position.fromArray(position);cabin.add(face);
    return {...data,label:'TEMPEST  /  V8',accent:'#e8b441',lastUpdate:-Infinity};
  };
  const cluster=layout.cluster;
  chamfered(cabin,'low-faceted-instrument-hood',.337,.124,.181,.033,cluster.binnacle,mats.carbon);
  cabin.userData.cockpitDisplay=display('cockpit-instrument-display',.280,.075,cluster.position,()=>{});
  updateCockpitDisplay(cabin.userData.cockpitDisplay,{speed:0,gear:1,rpm:0});
  chamfered(cabin,'track-console-display-bezel',.263,.105,.071,.015,[-.088,.769,.470],mats.deep);
  const telemetry=display('track-console-display',.237,.077,[-.088,.772,.432],()=>{});
  const refresh=car=>{
    const gear=car.gear??1,throttle=Math.round((car.throttle??0)*100);
    const key=gear+'/'+throttle;
    if(telemetry.key===key)return;
    telemetry.key=key;
    const {context:ctx,canvas,texture}=telemetry;
    ctx.fillStyle='#101914';ctx.fillRect(0,0,canvas.width,canvas.height);
    ctx.fillStyle='#e4ba61';ctx.font='bold 23px Arial';ctx.fillText('TEMPEST  /  TRACK',16,27);
    ctx.fillStyle='#9ccd84';ctx.font='bold 20px Arial';
    ctx.fillText('GEAR  '+gear+'     THROTTLE  '+throttle+'%',16,61);
    ctx.fillRect(16,73,throttle*3.43,5);texture.needsUpdate=true;
  };
  cabin.userData.cockpitDisplay.updateExtra=refresh;refresh({gear:1});
  const spine=chamfered(cabin,'raised-supercar-tunnel',.245,.218,1.10,.030,[0,.415,.017],mats.carbon);
  spine.rotation.x=-.21;
  chamfered(cabin,'selector-machined-surround',.109,.032,.189,.012,[0,.550,.190],mats.graphite);
  const controls=fitTempestCabin(cabin,mats,layout);
  const steering=buildSteeringWheel(layout.wheel,{reduced});
  box(steering,'yellow-wheel-centre-stripe',[.023,.013,.017],[0,layout.wheel.width*.5-.010,-.013],mats.paint);
  cabin.add(steering);cabin.userData.steering=steering;cabin.userData.eye={...layout.eye};
  const [wx,wy,wz]=layout.wheel.position;
  link(cabin,'steering-column',[wx,wy,wz+.022],[wx,wy-.071,.554],.043,mats.carbon);
  const part=buildInteriorMirror({position:layout.mirrors.centre,mount:layout.mirrorMount,width:.215,height:.057,glassWidth:.200,glassHeight:.046});
  aimMirror(part.group,part.surface,'mirror_center',layout,0);
  cabin.add(part.group);mirrors.push({mesh:part.surface,region:'centre'});
  mergeMeshes(cabin,{recursive:true,exclude:[...seats,controls.assembly,steering,lod,part.group,cabin.getObjectByName('cockpit-instrument-display')]});
  mergeMeshes(detail,{recursive:true});
  const driver=region(cabin,'tempest-helmet-and-suit');
  driver.userData.native_role='driver_figure';
  const helmet=new THREE.Mesh(new THREE.IcosahedronGeometry(.096,reduced?0:1),mats.graphite);
  helmet.position.set(.344,.969,-.476);driver.add(helmet);
  chamfered(driver,'helmet-visor',.134,.046,.025,.008,[.344,.988,-.393],mats.deep);
  chamfered(driver,'race-suit',.29,.278,.174,.037,[.344,.712,-.439],mats.fabric);
  cabin.userData.driver=driver;cabin.userData.driverBody=driver;
  return {cabin,lod};
}

export function buildTempestX(spec,common,{detail,number=1,authoring=false}={}) {
  const reduced=detail==='reduced',layout=getCockpitLayout(spec);
  const root=new THREE.Group(), shell=region(root,'tempest-independent-mid-engine-wedge');
  if(authoring)root.userData.preserveEditableParts=true;
  const mats={
    paint:material(spec.color,'golden-yellow',.38,.12),
    welt:material(0xdeaa17,'woven-gold-welt',.86),
    stripe:material(0xf0f0ed,'silver-grey-stripe',.50,.11),
    graphite:material(0x515b69,'aero-graphite',.56,.17),
    carbon:material(0x1e2328,'charcoal-carbon',.61),
    deep:material(0x10141a,'duct-interior',.86),
    silver:material(0xaab3c1,'machined-alloy',.39,.51),
    fabric:material(0x26272a,'sport-fabric',.87),
    red:material(0xbc2d37,'ignition-switch',.60),
    glass:new THREE.MeshStandardMaterial({name:'smoke-laminated-glass',color:0x26364d,roughness:.22,opacity:.60,
      transparent:true,side:THREE.DoubleSide,depthWrite:false,forceSinglePass:true}),
    innerGlass:new THREE.MeshBasicMaterial({name:'light-windshield-tint',color:0xa9c1de,opacity:.023,
      transparent:true,side:THREE.DoubleSide,depthWrite:false,forceSinglePass:true}),
    head:common.headlightEmitter,tail:common.tailEmitter,redLens:common.redlight,reverse:common.reverseLens,
  };
  for(const m of [mats.head,mats.tail,mats.redLens,mats.reverse])m.side=THREE.DoubleSide;
  mats.fabric.emissive.set(0x161d28);mats.fabric.emissiveIntensity=.29;
  common.paint=mats.paint;
  flanks(shell,mats,spec,reduced,number);
  const {roof,glazing}=topSurfaces(shell,mats,reduced);
  aeroEnds(shell,mats,reduced);
  const wing=rearWing(shell,mats);
  const mirrors=[],mirrorCases=[];
  const {cabin,lod}=cockpit(shell,mats,layout,reduced,mirrors);
  for(const side of [-1,1]){
    const key=side===1?'left':'right',p=layout.mirrors[key];
    link(shell,'aero-mirror-mount',[side*.747,.727,.568],[p[0]-side*.043,p[1]-.021,p[2]+.051],.027,mats.carbon,.043);
    const {group,surface}=buildSideMirror({side,position:p,material:mats.carbon,frameMaterial:mats.deep,yaw:.24});
    aimMirror(group,surface,'mirror_'+key,layout,side);
    shell.add(group);mirrorCases.push(group);mirrors.push({mesh:surface,region:key});
  }
  const ducts=shell.children.filter(o=>o.name.startsWith('deep-side-intake'));
  mergeMeshes(shell,{recursive:true,exclude:[cabin,roof,glazing,wing,...mirrorCases,...ducts]});
  const wheels=[];
  for(const front of [true,false])for(const side of [-1,1]){
    const pivot=region(root,'tempest-wheel-pivot');
    const x=side*(front?spec.body.track:1.78)/2,z=spec.phys.wb*(front?.5:-.5);
    const assembly=wheelAssembly({r:spec.body.wheelR,width:front?.237:.267,dir:side,spokes:6,rimRatio:.80,
      hubColor:spec.color,caliper:0xeeb21b,detail:reduced?'reduced':'full',surfaceDetail:false});
    pivot.position.set(x,spec.body.wheelR,z);pivot.add(assembly);
    pivot.userData={front,hx:x,hz:z,spin:assembly.userData.spin,discMat:assembly.userData.discMat};
    wheels.push(pivot);
  }
  return {group:root,shell,cabin,greenhouse:glazing,wheels,shellY:0,visualLOD:lod,mirrorSurfaces:mirrors,
    roofPanel:roof,exteriorMirrors:[],handlesNumberDecals:true};
}
