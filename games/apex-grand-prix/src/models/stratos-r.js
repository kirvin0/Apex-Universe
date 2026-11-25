import * as THREE from '../../vendor/three.module.js';
import { getArtMobile, mergeMeshes, updateCockpitDisplay, wheelAssembly } from '../carart.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { box, chamfered, drawTexture, facets, link, material, region } from './mesh-parts.js';
import { buildSideMirror } from './side-mirror.js';
import { buildSteeringWheel } from './steering-wheel.js';

const FRONT = 2.045;
const REAR = -2.045;
const AXLE = 1.24;
const AXLE_Y = .34;
const ARCH = .398;
const ROCKER = .17;

// z, half-width at the shoulder, centre of the bonnet/deck, shoulder height.
const sections = [
  [2.015,.702,.410,.384],[1.90,.768,.466,.458],[1.73,.792,.521,.540],
  [1.50,.816,.566,.625],[1.24,.819,.607,.675],[.96,.815,.636,.675],
  [.78,.773,.653,.653],[.59,.756,.683,.660],[.29,.756,.696,.661],
  [-.16,.757,.704,.673],[-.50,.774,.724,.687],[-.80,.791,.753,.708],
  [-1.02,.816,.742,.729],[-1.24,.820,.727,.735],[-1.48,.813,.696,.714],
  [-1.70,.799,.657,.656],[-1.90,.767,.629,.603],[-2.018,.716,.616,.572],
];

function sided(points, side) {
  const pointsOnSide = points.map(([x,y,z])=>[side*x,y,z]);
  return side===1 ? pointsOnSide : pointsOnSide.reverse();
}

function pair(builder, mat, points) {
  for(const side of [1,-1]) builder.polygon(mat,sided(points,side));
}

function ring(builder, mat, outer, inner) {
  for(let i=0;i<outer.length;i++){
    const j=(i+1)%outer.length;
    builder.polygon(mat,[outer[i],outer[j],inner[j],inner[i]]);
  }
}

function sidedRing(builder, mat, outer, inner) {
  for(let i=0;i<outer.length;i++){
    const j=(i+1)%outer.length;
    pair(builder,mat,[outer[i],outer[j],inner[j],inner[i]]);
  }
}

function sectionAt(z) {
  const i=sections.findIndex(row=>row[0]<=z);
  if(i<=0)return sections[0];
  const a=sections[i-1],b=sections[i],t=(z-a[0])/(b[0]-a[0]);
  return [z,...a.slice(1).map((v,j)=>THREE.MathUtils.lerp(v,b[j+1],t))];
}

function flankTexture(side, paint, number) {
  const {texture}=drawTexture(1024,256,(ctx,w,h)=>{
    const x=z=>(.5-side*z/4.09)*w;
    const y=height=>(.80-height)/.66*h;
    const poly=(color,points)=>{
      ctx.fillStyle=color;
      ctx.beginPath();
      points.forEach(([z,height],i)=>i?ctx.lineTo(x(z),y(height)):ctx.moveTo(x(z),y(height)));
      ctx.closePath();
      ctx.fill();
    };
    ctx.fillStyle='#'+paint.getHexString();
    ctx.fillRect(0,0,w,h);
    poly('#2e2b42',[[1.92,.491],[-1.95,.614],[-1.95,.345],[-1.32,.369],[-.64,.253],[.65,.266],[1.98,.380]]);
    poly('#ffffff',[[1.97,.440],[.97,.499],[-.97,.560],[-1.84,.593],[-1.75,.530],[-.98,.497],[.93,.426],[1.97,.391]]);
    poly('#b7b8c6',[[1.82,.386],[.98,.407],[-1.72,.508],[-1.66,.474],[.97,.352],[1.82,.355]]);
    poly('#ffffff',[[.95,.349],[.49,.328],[-.66,.349],[-1.08,.360],[-.65,.322],[.45,.288],[.95,.312]]);
    const text=(label,z,height,font,color)=>{
      ctx.fillStyle=color;
      ctx.font=font;
      ctx.textAlign='center';
      ctx.fillText(label,x(z),y(height));
    };
    ctx.beginPath();
    for(const [i,[z,height]] of [[.552,.609],[.587,.551],[.535,.323],[.452,.212],[-.548,.213],[-.611,.275],[-.568,.500]].entries()){
      if(i)ctx.lineTo(x(z),y(height));
      else ctx.moveTo(x(z),y(height));
    }
    ctx.strokeStyle='#28223e';ctx.lineWidth=1.7;ctx.stroke();
    text('APEX',-.349,.365,'italic 900 28px Arial','#f7f8fc');
    if(!number)return;
    const z=.22;
    poly('#f8f9ff',[[z+.24,.574],[z-.218,.591],[z-.258,.262],[z+.221,.252]]);
    poly('#161827',[[z+.220,.562],[z-.203,.579],[z-.239,.274],[z+.202,.265]]);
    text('APEX',z,.509,'italic 900 23px Arial','#fff');
    text(String(number),z-.014,.342,'italic 900 65px Arial','#fff');
    text('FACTORY SERIES',z-.014,.286,'bold 12px Arial','#fff');
  });
  const mat=material(0xffffff,'stratos-side-livery-'+side,.49,.10);
  mat.map=texture;
  return mat;
}

function bodyShell(shell,mats,number,reduced) {
  const skin=facets(shell,'faceted-wheel-shoulders');
  const flanks=[flankTexture(1,mats.paint.color,number),flankTexture(-1,mats.paint.color,number)];
  const zList=new Set([...sections.map(row=>row[0]),-.93,-1.62]);
  const divisions=reduced?8:12;
  for(const axle of [-AXLE,AXLE]){
    for(let i=0;i<=divisions;i++)zList.add(axle+ARCH*Math.cos(i*Math.PI/divisions));
  }
  const rows=[...zList].sort((a,b)=>b-a).filter((z,i,all)=>i===0||all[i-1]-z>.001).map(z=>{
    const [,w,centre,shoulder]=sectionAt(z);
    const wheelZ=z>=0?AXLE:-AXLE;
    const distance=Math.abs(z-wheelZ);
    const rise=Math.sqrt(Math.max(0,ARCH**2-distance**2));
    const endRise=Math.sqrt(Math.max(0,.436**2-distance**2));
    const crown=Math.max(shoulder,AXLE_Y+endRise+.023);
    const sill=distance<ARCH+.001?AXLE_Y+rise:ROCKER;
    const upper=Math.max(crown-.070,sill+.018);
    const inner=wheelZ>0?Math.min(.51,w-.187):Math.min(.548,w-.176);
    return {
      z,top:[[0,centre,z],[.106,centre-.001,z],[.134,centre-.004,z],
        [inner,centre-.015,z],[w-.119,crown-.025,z],[w-.073,crown,z],
        [w-.044,crown-.003,z],[w,crown-.032,z]],
      belt:[w-.004,upper,z],crease:[w-.022,sill+(upper-sill)*.38,z],
      hem:[w-.057,sill,z],well:[Math.min(w-.069,.552),Math.min(sill,centre-.042),z],under:[.51,ROCKER,z]
    };
  });
  for(let i=1;i<rows.length;i++){
    const a=rows[i-1],b=rows[i];
    const z=(a.z+b.z)*.5;
    const grille=z<-.93&&z>-1.62;
    const cockpitOpening=z<.59&&z>-.80;
    for(let j=1;j<a.top.length;j++){
      if((grille&&j<=3)||(cockpitOpening&&j<=4))continue;
      const stripe=j<=2&&!(z<.59&&z>-.84);
      const archTrim=j===6&&z>.88&&z<1.65;
      const mat=archTrim?mats.trim:stripe?mats.white:mats.paint;
      pair(skin,mat,[a.top[j-1],b.top[j-1],b.top[j],a.top[j]]);
    }
    pair(skin,mats.paint,[a.top.at(-1),b.top.at(-1),b.belt,a.belt]);
    const upper=[a.belt,b.belt,b.crease,a.crease],lower=[a.crease,b.crease,b.hem,a.hem];
    for(const side of [1,-1]){
      const mat=flanks[side===1?0:1];
      for(const panel of [upper,lower]){
        if(a.z<=-.50&&b.z>=-.80&&panel===upper)continue;
        const points=sided(panel,side);
        skin.polygon(mat,points,points.map(([,y,z])=>[.5-side*z/4.09,1-(.80-y)/.66]));
      }
    }
    pair(skin,mats.trim,[a.hem,b.hem,b.well,a.well]);
    pair(skin,mats.deep,[a.well,b.well,b.under,a.under]);
  }
  // Seal the tail cross-section behind the inset fascia.
  const tail=rows.at(-1);
  const edge=[...tail.top,tail.belt,tail.crease,tail.hem];
  const close=([x,,z])=>[x,ROCKER,z+.160];
  for(let i=1;i<edge.length;i++){
    const a=edge[i-1],b=edge[i];
    pair(skin,mats.paint,[a,b,close(b),close(a)]);
  }
  // Opening takes the place of the upper side skin in this bay.
  const a=rows.find(row=>Math.abs(row.z+.50)<.002);
  const b=rows.find(row=>Math.abs(row.z+.80)<.002);
  const mouth=[a.belt,b.belt,b.crease,a.crease];
  const throat=mouth.map(([x,y,z],i)=>[x-.082,y+(i<2?-.016:.022),THREE.MathUtils.lerp(z,-.65,.20)]);
  sidedRing(skin,mats.trim,mouth,throat);
  pair(skin,mats.deep,throat);
  for(let i=0;i<(reduced?2:3);i++){
    const z=-.60-i*.049;
    pair(skin,mats.graphite,[[.708,.647,z+.018],[.709,.431,z+.043],[.719,.430,z+.021],[.720,.647,z]]);
  }
  skin.finish();
  chamfered(shell,'sealed-composite-undertray',1.19,.085,3.88,.032,[0,.130,.012],mats.deep);
  for(const side of [1,-1]){
    const rocker=facets(shell,'carbon-rocker');
    const sill=[
      [.661,.181,.818],[.757,.179,.789],[.765,.158,.570],[.774,.156,-.775],
      [.729,.184,-.836],[.665,.213,-.742],[.665,.213,.706]
    ];
    const low=sill.map(([x,y,z])=>[x-.013,y-.059,z]);
    rocker.polygon(mats.trim,sided(sill,side));
    for(let i=0;i<sill.length;i++){
      const j=(i+1)%sill.length;
      rocker.polygon(mats.graphite,sided([sill[i],low[i],low[j],sill[j]],side));
    }
    rocker.finish();
  }
}

function fascia(shell,mats,reduced) {
  const mesh=facets(shell,'independent-nose-and-tail');
  const opening=[[-.495,.220,2.035],[.495,.220,2.035],[.454,.318,2.038],[.386,.368,2.039],
    [-.386,.368,2.039],[-.454,.318,2.038]];
  const throat=opening.map(([x,y])=>[x*.94,.285+(y-.285)*.83,1.976]);
  ring(mesh,mats.trim,opening,throat);
  mesh.polygon(mats.mesh,throat,throat.map(([x,y])=>[x*2+.5,(y-.22)*10]));
  const lamp=[[.425,.344,2.035],[.671,.384,2.024],[.688,.427,2.005],[.413,.392,2.038]];
  const lens=[[.438,.356,2.036],[.660,.393,2.026],[.667,.413,2.016],[.433,.380,2.038]];
  sidedRing(mesh,mats.trim,lamp,lens);
  pair(mesh,mats.head,lens);
  pair(mesh,mats.paint,[[0,.410,2.015],[.106,.409,2.015],[.134,.406,2.015],[.511,.395,2.015],
    lamp[3],opening[3],[0,.368,2.039]]);
  pair(mesh,mats.paint,[[.511,.395,2.015],[.583,.359,2.015],[.629,.384,2.015],[.658,.381,2.015],
    [.702,.352,2.015],lamp[2],lamp[3]]);
  const cheek=[.710,.254,2.015];
  pair(mesh,mats.paint,[[.702,.352,2.015],[.768,.426,1.90],[.765,.294,1.901],cheek,lamp[1],lamp[2]]);
  pair(mesh,mats.paint,[opening[3],lamp[3],lamp[0],opening[2]]);
  pair(mesh,mats.paint,[opening[2],lamp[0],lamp[1],cheek,[.700,.176,2.023],opening[1]]);
  pair(mesh,mats.paint,[cheek,[.765,.294,1.901],[.711,.170,1.90],[.700,.176,2.023]]);
  pair(mesh,mats.trim,[[0,.217,2.033],opening[1],[.700,.176,2.023],[.700,.158,2.033],[0,.158,2.044]]);
  const lip=[[0,.143,FRONT],[.530,.143,FRONT],[.729,.146,2.026],[.797,.160,1.908],[.771,.164,1.78],
    [.655,.166,1.813],[.465,.174,1.920],[0,.181,1.946]];
  pair(mesh,mats.graphite,lip);
  const lipBase=lip.map(([x,y,z])=>[x,y-.057,z]);
  for(let i=1;i<lip.length;i++){
    pair(mesh,mats.trim,[lip[i-1],lipBase[i-1],lipBase[i],lip[i]]);
  }

  const tailFace=[[-.713,.384,-2.023],[.713,.384,-2.023],[.737,.454,-2.020],[.690,.576,-2.033],
    [-.690,.576,-2.033],[-.737,.454,-2.020]];
  mesh.polygon(mats.trim,tailFace);
  pair(mesh,mats.paint,[[0,.574,-2.036],[.690,.576,-2.036],[.767,.571,-1.9],[.670,.626,-1.9],[0,.618,-2.022]]);
  const rearLamp=[[.322,.465,-2.038],[.683,.452,-2.026],[.693,.499,-2.033],[.328,.520,-2.039]];
  const tailLed=[[.329,.475,-2.040],[.672,.463,-2.031],[.680,.487,-2.037],[.335,.506,-2.041]];
  sidedRing(mesh,mats.red,rearLamp,tailLed);
  pair(mesh,mats.tail,tailLed);
  pair(mesh,mats.paint,[[0,.365,-2.032],[.716,.366,-2.032],[.713,.427,-2.034],[0,.431,-2.037]]);
  pair(mesh,mats.trim,[[.711,.144,-2.034],[.789,.228,-1.90],[.775,.472,-1.93],[.714,.396,-2.031]]);
  pair(mesh,mats.graphite,[[0,.143,-2.043],[.707,.143,-2.043],[.684,.090,-1.40],[0,.090,-1.39]]);
  pair(mesh,mats.deep,[[0,.354,-1.982],[.706,.353,-1.982],[.707,.151,-2.018],[0,.151,-2.018]]);
  for(const x of (reduced?[.26,.56]:[.178,.354,.553,.694])){
    pair(mesh,mats.graphite,[[x,.146,-2.044],[x+.014,.151,-1.69],[x+.018,.304,-1.84],[x+.021,.341,-2.038]]);
    pair(mesh,mats.trim,[[x,.146,-2.044],[x+.021,.341,-2.038],[x+.042,.337,-2.036],[x+.022,.145,-2.044]]);
  }
  const exhaust=[[-.101,.226,-2.044],[.101,.226,-2.044],[.132,.251,-2.044],[.132,.309,-2.044],
    [.100,.333,-2.044],[-.100,.333,-2.044],[-.132,.309,-2.044],[-.132,.251,-2.044]];
  const inlet=exhaust.map(([x,y,z])=>[x*.80,.280+(y-.280)*.71,z-.0005]);
  const inside=inlet.map(([x,y])=>[x*.83,y,-1.995]);
  ring(mesh,mats.silver,exhaust,inlet);
  ring(mesh,mats.graphite,inlet,inside);
  mesh.polygon(mats.deep,inside);
  const centreGrille=[[-.273,.470,-2.037],[.273,.470,-2.037],[.273,.526,-2.037],[-.273,.526,-2.037]];
  mesh.polygon(mats.mesh,centreGrille,centreGrille.map(([x,y])=>[x*3+.5,(y-.466)*10]));
  const reverse=[[-.065,.445,-2.040],[.065,.445,-2.040],[.065,.454,-2.040],[-.065,.454,-2.040]];
  mesh.polygon(mats.reverse,reverse);
  mesh.finish();
}

function motorDeck(shell,mats,reduced) {
  const deck=facets(shell,'recessed-mid-engine-cover');
  const front=-.93,rear=-1.62;
  const edge=(z,x)=>{
    const [,,y]=sectionAt(z);
    return [x,y-.015*(x/.548),z];
  };
  const frame=[edge(front,0),edge(front,.548),edge(-1.24,.548),edge(rear,.548),edge(rear,0)];
  const mouth=[[0,.692,-1.015],[.357,.698,-1.02],[.345,.677,-1.24],[.270,.638,-1.554],[0,.637,-1.566]];
  sidedRing(deck,mats.graphite,frame,mouth);
  const floor=mouth.map(([x,y,z])=>[x*.92,y-.108,z]);
  for(let i=1;i<mouth.length-1;i++){
    pair(deck,mats.trim,[mouth[i-1],mouth[i],floor[i],floor[i-1]]);
  }
  pair(deck,mats.trim,[mouth[3],mouth[4],floor[4],floor[3]]);
  pair(deck,mats.deep,floor);
  const count=reduced?3:5;
  for(let i=0;i<count;i++){
    const t=i/count,z=THREE.MathUtils.lerp(-1.08,-1.53,t),w=.343-t*.064,y=.704-t*.055;
    const slat=[[0,y,z],[w-.035,y-.009,z],[w,y-.028,z-.030],[w-.014,y-.046,z-.054],[0,y-.044,z-.063]];
    pair(deck,mats.trim,slat);
    pair(deck,mats.graphite,[[0,y,z],[w-.035,y-.009,z],[w-.053,y-.020,z-.018],[0,y-.011,z-.019]]);
    pair(deck,mats.deep,[[0,y-.044,z-.063],[w-.014,y-.046,z-.054],[w-.021,y-.062,z-.049],[0,y-.066,z-.053]]);
  }
  deck.finish();
}

function cabinStructure(shell,mats) {
  const glazing=region(shell,'stratos-raked-windscreen');
  const roof=region(shell,'stratos-targa-bridge');
  const cowl=[[0,.693,.577],[.626,.684,.592]];
  const header=[[0,1.167,.059],[.466,1.133,.010]];
  const window=facets(glazing,'clear-laminated-windshield');
  pair(window,mats.glass,[cowl[0],cowl[1],header[1],header[0]]);
  window.finish();
  glazing.userData.exteriorCanopy=glazing.children[0];
  glazing.userData.frontGlass=glazing.children[0];

  const bars=facets(roof,'roll-structure-and-narrow-roof');
  const panels=[
    [[0,1.189,.076],[.131,1.185,.071],[.466,1.157,.033],[.498,1.133,-.036]],
    [[0,1.210,-.405],[.131,1.206,-.408],[.479,1.175,-.442],[.523,1.143,-.462]],
    [[0,1.200,-.617],[.131,1.196,-.620],[.498,1.156,-.660],[.548,1.103,-.692]]
  ];
  for(let i=1;i<panels.length;i++){
    const a=panels[i-1],b=panels[i];
    for(let j=1;j<a.length;j++){
      pair(bars,j===1?mats.white:j===2?mats.paint:mats.trim,[a[j-1],b[j-1],b[j],a[j]]);
      const under=([x,y,z])=>[x,y-.034,z];
      pair(bars,mats.fabric,[under(a[j-1]),under(a[j]),under(b[j]),under(b[j-1])]);
      if(j===3)pair(bars,mats.trim,[a[j],b[j],under(b[j]),under(a[j])]);
    }
  }
  for(const [edge,mat] of [[panels[0],mats.trim],[panels.at(-1),mats.trim]]){
    pair(bars,mat,[edge[0],edge[2],edge[3],[edge[3][0],edge[3][1]-.040,edge[3][2]],[0,edge[0][1]-.040,edge[0][2]]]);
  }
  pair(bars,mats.trim,[header[0],header[1],panels[0][2],panels[0][0]]);
  const rail=[[.621,.683,.599],[.666,.711,.582],[.499,1.151,.036],[.458,1.156,.039]];
  const trim=rail.map(([x,y,z])=>[x-.025,y-.017,z-.029]);
  sidedRing(bars,mats.trim,rail,trim);
  pair(bars,mats.graphite,rail);
  pair(bars,mats.fabric,trim);
  const pillar=[[.595,.712,-.895],[.704,.745,-1.041],[.552,1.089,-.665],[.481,1.151,-.588],
    [.517,.996,-.501],[.565,.737,-.518]];
  const inside=pillar.map(([x,y,z])=>[x-.062,y-.027,z]);
  pair(bars,mats.trim,pillar);
  sidedRing(bars,mats.trim,pillar,inside);
  pair(bars,mats.fabric,inside);
  bars.finish();
  const frame=facets(shell,'sealed-window-base-and-rear-cowl');
  pair(frame,mats.trim,[[0,.693,.610],[.633,.685,.613],[.631,.695,.566],[0,.706,.558]]);
  pair(frame,mats.paint,[[0,.714,-.64],[.132,.715,-.646],[.132,.750,-.931],[0,.753,-.931]]);
  pair(frame,mats.trim,[[.133,.716,-.637],[.520,.736,-.609],[.635,.758,-.925],[.134,.750,-.931]]);
  frame.finish();
  return {glazing,roof};
}

function rearWing(shell,mats) {
  const wing=region(shell,'stratos-adjustable-wing');
  wing.position.set(0,1.092,-1.777);
  const foil=facets(wing,'tapered-carbon-airfoil');
  const cross=(x,chord)=>{
    const lift=.014*x;
    return [[x,lift,-.015+chord],[x,.027+lift,-.076],[x,.018+lift,-.155+chord],
      [x,-.005+lift,-.215+chord],[x,-.013+lift,-.117],[x,-.009+lift,-.014+chord]];
  };
  const root=cross(0,0),bend=cross(.57,0),tip=cross(.794,.030);
  sidedRing(foil,mats.trim,root,bend);
  sidedRing(foil,mats.trim,bend,tip);
  pair(foil,mats.graphite,tip);
  for(const side of [1,-1]){
    const plate=chamfered(wing,'angled-wing-endplate',.027,.081,.214,.019,[side*.794,.021,-.103],mats.trim);
    plate.rotation.x=-.15;
    if (shell.userData.preserveEditableParts) {
      for(const z of [-.068,.055]) {
        const bush=new THREE.Mesh(new THREE.CylinderGeometry(.009,.009,.005,16),mats.silver);
        bush.name='endplate-insert';bush.rotation.z=Math.PI/2;
        bush.position.set(side*.014,0,z);plate.add(bush);
        const bolt=new THREE.Mesh(new THREE.CylinderGeometry(.005,.005,.007,6),mats.graphite);
        bolt.name='endplate-hex-head';bolt.rotation.copy(bush.rotation);
        bolt.position.set(side*.017,0,z);plate.add(bolt);
      }
    }
    link(shell,'fixed-diagonal-wing-upright',[side*.425,.701,-1.540],[side*.549,1.102,-1.832],.042,mats.trim,.081);
    chamfered(shell,'wing-mounting-shoe',.088,.035,.161,.018,[side*.425,.688,-1.577],mats.graphite);
  }
  foil.finish();
  mergeMeshes(wing,{recursive:true});
  return wing;
}

function cockpit(shell,mats,layout,reduced) {
  const cabin=region(shell,'stratos-two-seat-club-cockpit');
  const lod=new THREE.LOD(),close=new THREE.Group(),distance=new THREE.Group();
  lod.addLevel(close,0);lod.addLevel(distance,18,.15);
  cabin.add(lod);
  box(cabin,'sealed-cockpit-floor',[1.253,.054,1.47],[0,.214,-.091],mats.deep);
  box(cabin,'engine-firewall',[1.249,.619,.091],[0,.499,-.826],mats.trim);
  box(cabin,'pedal-firewall',[1.241,.491,.082],[0,.431,.662],mats.trim);
  chamfered(cabin,'insulated-rear-bulkhead-shelf',1.209,.059,.204,.022,[0,.790,-.741],mats.fabric);
  const tub=facets(cabin,'sculpted-interior-sills');
  pair(tub,mats.trim,[[.621,.241,.671],[.622,.237,-.853],[.666,.700,-.846],[.652,.675,.632]]);
  pair(tub,mats.fabric,[[.648,.692,.593],[.655,.697,-.730],[.600,.517,-.710],[.597,.505,.435]]);
  pair(tub,mats.graphite,[[.640,.630,.439],[.650,.642,-.645],[.572,.576,-.534],[.578,.558,.387]]);
  pair(tub,mats.paint,[[.636,.622,.431],[.646,.634,-.624],[.643,.623,-.624],[.633,.610,.428]]);
  tub.finish();
  for(const side of [1,-1]){
    link(cabin,'recessed-door-pull',[side*.620,.617,-.065],[side*.627,.634,-.263],.024,mats.silver,.023);
  }

  const seats=[];
  for(const side of [1,-1]){
    const x=side*.300,seat=region(cabin,'stratos-bucket-'+side);
    seats.push(seat);
    chamfered(seat,'bucket-base',.400,.109,.420,.042,[x,.302,-.347],mats.fabric);
    const back=chamfered(seat,'reinforced-seat-shell',.404,.456,.110,.047,[x,.547,-.541],mats.fabric);
    back.rotation.x=.185;
    chamfered(seat,'helmet-headrest',.220,.169,.112,.039,[x,.832,-.629],mats.trim);
    for(const offset of [-.164,.164]){
      link(seat,'side-support',[x+offset,.339,-.147],[x+offset,.426,-.497],.058,mats.graphite,.058);
      link(seat,'shoulder-support',[x+offset,.410,-.463],[x+offset,.725,-.518],.058,mats.graphite,.064);
      if(!reduced)link(close,'violet-harness-webbing',[x+offset*.54,.486,-.443],[x+offset*.65,.756,-.556],.025,mats.paint,.007);
    }
    if(!reduced){
      link(close,'violet-seat-insert',[x,.357,-.159],[x,.372,-.487],.034,mats.paint,.006);
      chamfered(close,'harness-buckle',.049,.029,.032,.005,[x,.464,-.439],mats.silver);
    }
    mergeMeshes(seat,{recursive:true});
  }
  const dash=facets(cabin,'track-dashboard');
  const rail=[[-.622,.719,.580],[-.465,.728,.513],[-.180,.752,.445],[.068,.754,.422],[.435,.777,.428],[.621,.727,.565]];
  for(let i=1;i<rail.length;i++){
    const a=rail[i-1],b=rail[i];
    const top=([x,y,z])=>[x,y+.017,z+.179];
    const below=([x,y,z])=>[x,y-.118,z+.043];
    dash.polygon(mats.graphite,[a,b,top(b),top(a)]);
    dash.polygon(mats.trim,[a,below(a),below(b),b]);
  }
  dash.finish();
  function screen(name,size,position){
    const display=drawTexture(384,96,()=>{});
    const mesh=new THREE.Mesh(new THREE.PlaneGeometry(...size),new THREE.MeshBasicMaterial({map:display.texture,toneMapped:false}));
    mesh.name=name;
    mesh.rotation.y=Math.PI;
    mesh.position.fromArray(position);
    cabin.add(mesh);
    return {...display,label:'STRATOS R  /  I6',accent:'#c6b1fa',lastUpdate:-Infinity};
  }
  chamfered(cabin,'integrated-cluster-support',.291,.153,.237,.028,[.300,.839,.443],mats.graphite);
  chamfered(cabin,'instrument-hood',.298,.100,.147,.027,layout.cluster.binnacle,mats.trim);
  const display=screen('cockpit-instrument-display',[.253,.070],layout.cluster.position);
  cabin.userData.cockpitDisplay=display;
  chamfered(cabin,'track-multifunction-display-bezel',.222,.085,.064,.016,[-.107,.765,.456],mats.deep);
  const telemetry=screen('stratos-track-display',[.202,.065],[-.107,.766,.422]);
  display.updateExtra=car=>{
    const brake=Math.round((car.brake??0)*20)*5,gear=car.reverse?'R':car.gear??1;
    const warning=car.overRev?'SHIFT':car.offTrack>.10?'LIMITS':'';
    const key=gear+'-'+brake+'-'+warning;
    if(telemetry.key===key)return;
    telemetry.key=key;
    const {context:ctx,canvas,texture}=telemetry;
    ctx.fillStyle='#101216';ctx.fillRect(0,0,canvas.width,canvas.height);
    ctx.fillStyle='#c6b1fa';ctx.font='bold 24px Arial';ctx.fillText('STRATOS / CLUB',14,30);
    ctx.fillStyle='#bad98e';ctx.font='bold 19px Arial';ctx.fillText('BRAKE  '+brake+'%     GEAR  '+gear,14,62);
    ctx.fillRect(14,74,brake*3.44,6);
    if(warning){ctx.fillStyle='#ffad71';ctx.fillText(warning,263,62);}
    texture.needsUpdate=true;
  };
  updateCockpitDisplay(display,{speed:0,gear:1,revFrac:1000/8800});
  display.updateExtra({gear:1});
  chamfered(cabin,'compact-centre-tunnel',.184,.245,.985,.027,[0,.357,-.052],mats.trim);
  chamfered(cabin,'machined-selector-base',.104,.026,.130,.012,[0,.495,.132],mats.silver);
  link(cabin,'short-shifter',[0,.504,.130],[0,.612,.151],.021,mats.silver);
  chamfered(cabin,'shifter-knob',.047,.036,.044,.012,[0,.622,.154],mats.graphite);
  for(const x of [-.141,-.089,-.037]){
    chamfered(close,'track-switch',.026,.024,.020,.006,[x,.683,.445],mats.silver);
  }
  for(const [i,x] of [.215,.294,.386].entries()){
    link(close,'pedal-pivot',[x,.401,.631],[x,.304,.561],.014,mats.trim);
    chamfered(close,'drilled-pedal',i===2?.036:.050,.055,.013,.005,[x,.313,.550],mats.silver);
  }
  const steering=buildSteeringWheel(layout.wheel,{reduced});
  box(steering,'violet-wheel-centre-mark',[.022,.012,.016],[0,layout.wheel.width*.5-.009,-.013],mats.paint);
  cabin.add(steering);cabin.userData.steering=steering;cabin.userData.eye={...layout.eye};
  const [wx,wy,wz]=layout.wheel.position;
  link(cabin,'steering-column',[wx,wy,wz+.018],[wx,wy-.062,.532],.039,mats.trim);
  mergeMeshes(close,{recursive:true});
  mergeMeshes(cabin,{recursive:true,exclude:[steering,lod,...seats,cabin.getObjectByName('cockpit-instrument-display')]});
  const driver=region(cabin,'stratos-driver');
  const helmet=new THREE.Mesh(new THREE.IcosahedronGeometry(.091,reduced?0:1),mats.graphite);
  helmet.position.set(.300,1.031,-.412);driver.add(helmet);
  chamfered(driver,'helmet-visor',.138,.047,.023,.007,[.300,1.047,-.332],mats.deep);
  chamfered(driver,'club-racing-suit',.266,.269,.162,.032,[.300,.768,-.425],mats.fabric);
  link(driver,'helmet-restraint-collar',[.300,.879,-.430],[.300,.959,-.418],.096,mats.trim,.078);
  cabin.userData.driver=driver;cabin.userData.driverBody=driver;
  return {cabin,lod};
}

// Instanced distant silhouette. Preserve the short nose, raised fenders, targa and wing.
function farSilhouette() {
  const positions=[],colors=[];
  function face(points,shade){
    for(let i=1;i<points.length-1;i++){
      for(const j of [0,i,i+1]){
        positions.push(...points[j]);
        colors.push(shade,shade,shade);
      }
    }
  }
  const rows=[
    [2.045,.70,.39,.35],[1.70,.79,.51,.63],[1.24,.82,.59,.79],[.76,.77,.65,.68],
    [.59,.76,.69,.67],[-.77,.79,.73,.70],[-1.24,.82,.72,.79],[-1.74,.79,.66,.65],[-2.045,.71,.59,.55]
  ].map(([z,w,y,shoulder])=>[[0,y,z],[w-.102,shoulder,z],[w,shoulder-.078,z],[w-.047,.171,z]]);
  for(const side of [1,-1]){
    for(let i=1;i<rows.length;i++){
      const a=rows[i-1],b=rows[i];
      for(let j=1;j<a.length;j++)face(sided([a[j-1],a[j],b[j],b[j-1]],side),j===3?.67:1);
    }
    for(const end of [rows[0],rows.at(-1)]){
      face(sided([...end,[0,.171,end[0][2]]],side),.52);
    }
    const front=[.62,.684,.59],header=[.466,1.145,.05],hoop=[.52,1.16,-.63],tail=[.64,.735,-.98];
    face(sided([[0,.684,.59],front,header,[0,1.17,.05]],side),.13);
    face(sided([[0,1.195,.07],header,hoop,[0,1.21,-.61]],side),.82);
    face(sided([header,hoop,tail,[.575,.726,-.615]],side),.20);
    face(sided([[.414,.684,-1.52],[.463,.684,-1.54],[.578,1.082,-1.83],[.532,1.082,-1.83]],side),.22);
    face(sided([[0,1.099,-1.79],[.80,1.097,-1.81],[.80,1.077,-2.00],[0,1.075,-2.00]],side),.23);
    face(sided([[.80,1.120,-1.80],[.80,1.120,-1.994],[.80,1.048,-1.986],[.80,1.054,-1.806]],side),.17);
  }
  const geometry=new THREE.BufferGeometry();
  geometry.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));
  geometry.setAttribute('color',new THREE.Float32BufferAttribute(colors,3));
  geometry.computeVertexNormals();
  return geometry;
}

function clubRim(r,width,side,detail,mats) {
  const rim=new THREE.Group();
  const faces=facets(rim,'forged-stratos-five-spoke');
  const polar=(radius,angle,depth)=>[side*width*depth,r*radius*Math.cos(angle),r*radius*Math.sin(angle)];
  const segments=detail==='full'?40:20;
  for(let i=0;i<segments;i++){
    const a=i*2*Math.PI/segments,b=(i+1)*2*Math.PI/segments;
    faces.polygon(mats.silver,[polar(.96,a,.402),polar(.96,b,.402),polar(1,b,.374),polar(1,a,.374)]);
    faces.polygon(mats.graphite,[polar(.89,a,.335),polar(.89,b,.335),polar(.96,b,.402),polar(.96,a,.402)]);
    faces.polygon(mats.trim,[polar(1,a,.374),polar(1,b,.374),polar(1,b,-.40),polar(1,a,-.40)]);
  }
  for(let i=0;i<5;i++){
    const a=i*2*Math.PI/5;
    const shape=[
      polar(.224,a-.26,.261),polar(.90,a-.24,.343),polar(.952,a-.14,.362),
      polar(.939,a+.25,.362),polar(.72,a+.194,.328),polar(.242,a+.258,.261)
    ];
    const ledge=shape.map(([x,y,z])=>[x-side*.017,y,z]);
    const ridge=[polar(.238,a-.10,.303),polar(.926,a-.045,.377),polar(.898,a+.146,.365),polar(.242,a+.15,.304)];
    ring(faces,mats.graphite,shape,ledge);
    faces.polygon(mats.silver,[shape[0],shape[1],shape[2],ridge[1],ridge[0]]);
    faces.polygon(mats.silver,ridge);
    faces.polygon(mats.silver,[ridge[3],ridge[2],shape[3],shape[4],shape[5]]);
    faces.polygon(mats.silver,[shape[2],shape[3],ridge[2],ridge[1]]);
    if(detail==='full'){
      const stud=new THREE.Mesh(new THREE.CylinderGeometry(.008,.009,.010,6),mats.deep);
      stud.rotation.z=Math.PI/2;
      stud.position.fromArray(polar(.185,a+.50,.393));
      rim.add(stud);
    }
  }
  const hub=new THREE.Mesh(new THREE.CylinderGeometry(r*.265,r*.269,width*.13,15),mats.graphite);
  hub.rotation.z=Math.PI/2;hub.position.x=width*.296*side;rim.add(hub);
  const centre=new THREE.Mesh(new THREE.CylinderGeometry(r*.109,r*.125,width*.067,10),mats.hub);
  centre.rotation.z=Math.PI/2;centre.position.x=width*.383*side;rim.add(centre);
  faces.finish();
  mergeMeshes(rim,{recursive:true});
  return rim;
}

export function buildStratosR(spec,common,{detail,authoring=false,number=1}={}) {
  const reduced=detail==='reduced'||getArtMobile(),layout=getCockpitLayout(spec);
  const group=new THREE.Group(),shell=region(group,'stratos-independent-mid-engine-chassis');
  if(authoring) shell.userData.preserveEditableParts=true;
  const grille=drawTexture(96,48,(ctx,w,h)=>{
    ctx.fillStyle='#101119';ctx.fillRect(0,0,w,h);
    ctx.strokeStyle='#343644';ctx.lineWidth=1.3;ctx.beginPath();
    for(let x=-h;x<w+h;x+=7){
      ctx.moveTo(x,0);ctx.lineTo(x+h,h);ctx.moveTo(x,h);ctx.lineTo(x+h,0);
    }
    ctx.stroke();
  }).texture;
  grille.wrapS=grille.wrapT=THREE.RepeatWrapping;
  const mats={
    paint:material(spec.color,'violet-purple',.41,.12),
    white:material(0xffffff,'white-racing-stripe',.43,.11),
    trim:material(0x2e2b42,'dark-violet-composite',.60,.08),
    graphite:material(0x414453,'graphite-facets',.51,.17),
    deep:material(0x13141c,'duct-interior',.80),
    fabric:material(0x363846,'bucket-fabric',.82),
    silver:material(0xb7b8c6,'satin-alloy',.38,.49),
    hub:material(0xc5a257,'amber-centre-lock',.39,.49),
    mesh:material(0xffffff,'recessed-wire-grille',.71),
    glass:new THREE.MeshStandardMaterial({name:'stratos-smoke-glass',color:0x47576d,roughness:.22,
      opacity:.35,transparent:true,side:THREE.DoubleSide,depthWrite:false,forceSinglePass:true}),
    head:common.headlightEmitter,tail:common.tailEmitter,red:common.redlight,reverse:common.reverseLens,
  };
  mats.mesh.map=grille;
  for(const lamp of [mats.head,mats.tail,mats.red,mats.reverse])lamp.side=THREE.DoubleSide;
  common.paint=mats.paint;
  bodyShell(shell,mats,number,reduced);
  fascia(shell,mats,reduced);
  motorDeck(shell,mats,reduced);
  const {roof,glazing}=cabinStructure(shell,mats);
  const wing=rearWing(shell,mats);
  const {cabin,lod}=cockpit(shell,mats,layout,reduced);
  const mirrorSurfaces=[],mirrorCases=[];
  for(const side of [1,-1]){
    const key=side===1?'left':'right',position=layout.mirrors[key];
    link(shell,'compact-side-mirror-stalk',[side*.664,.702,.542],
      [position[0]-side*.044,position[1]-.016,position[2]+.029],.024,mats.trim,.033);
    const {group:mirror,surface}=buildSideMirror({side,position,material:mats.trim,frameMaterial:mats.deep,yaw:.24});
    shell.add(mirror);mirrorCases.push(mirror);mirrorSurfaces.push({mesh:surface,region:key});
  }
  mergeMeshes(shell,{recursive:true,exclude:[roof,glazing,cabin,wing,...mirrorCases]});
  const wheels=[];
  for(const front of [true,false])for(const side of [1,-1]){
    const pivot=region(group,'stratos-wheel-pivot');
    const x=side*(front?spec.body.track:1.43)*.5,z=front?AXLE:-AXLE;
    const assembly=wheelAssembly({r:spec.body.wheelR,width:front?.204:.210,dir:side,spokes:5,rimRatio:.80,
      caliper:0x7461a8,discColor:0x80828d,detail:reduced?'reduced':'full',surfaceDetail:false,
      buildRim:(r,w,_style,_spokes,_accent,dir,level)=>clubRim(r,w,dir,level,mats)});
    pivot.position.set(x,spec.body.wheelR,z);pivot.add(assembly);
    pivot.userData={front,hx:x,hz:z,spin:assembly.userData.spin,discMat:assembly.userData.discMat};
    wheels.push(pivot);
  }
  return {group,shell,cabin,greenhouse:glazing,wheels,shellY:0,visualLOD:lod,mirrorSurfaces,
    roofPanel:roof,activeWing:wing,farSilhouette,exteriorMirrors:[],handlesNumberDecals:true};
}
