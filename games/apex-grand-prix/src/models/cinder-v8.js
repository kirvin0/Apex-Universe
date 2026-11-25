import * as THREE from '../../vendor/three.module.js';
import { wheelAssembly, updateCockpitDisplay, mergeMeshes, getArtMobile } from '../carart.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { region, facets, drawTexture, material, box, link, chamfered } from './mesh-parts.js';
import { buildSideMirror } from './side-mirror.js';
import { buildInteriorMirror } from './interior-mirror.js';
import { buildSteeringWheel } from './steering-wheel.js';

const HALF_LENGTH = 2.465;
const AXLE = 1.42;
const ARCH_RADIUS = .432;
const SILL = .176;
const { lerp } = THREE.MathUtils;
const frontZ = x => 2.426-.133*(Math.abs(x)/.87)**1.65;
const hoodEdgeZ = x => frontZ(x*1.047)-.036;
// z, shoulder width, shoulder height, centre height, lower-body width.
// The deep front fascia, high cowl, pinched doors and kicked-up rear quarter are independent.
const SECTIONS = [
  [-2.42,.788,.749,.767,.743],[-2.28,.853,.807,.811,.778],
  [-1.91,.904,.849,.846,.860],[-1.64,.924,.879,.858,.886],
  [-1.42,.930,.887,.862,.893],[-1.13,.904,.861,.846,.875],
  [-.94,.869,.828,.826,.818],[-.54,.824,.807,.809,.763],
  [-.10,.819,.805,.813,.763],[.37,.832,.815,.822,.778],
  [.72,.854,.835,.840,.799],[1.02,.902,.863,.847,.853],
  [1.42,.927,.864,.834,.885],[1.68,.923,.833,.807,.884],
  [1.98,.907,.790,.768,.870],[2.23,.875,.751,.735,.810],
  [2.36,.832,.723,.714,.807],
];
const opposite = (points, side) => points.map(([x,y,z]) => [x*side,y,z]);
const signed = (points, side) => side > 0 ? points : opposite(points,-1).reverse();

function section(z) {
  const n = SECTIONS.findIndex(row => row[0] >= z);
  if (n <= 0) return SECTIONS[n === 0 ? 0 : SECTIONS.length-1].slice(1);
  const lo = SECTIONS[n-1], hi = SECTIONS[n];
  return lo.slice(1).map((v,i) => lerp(v,hi[i+1],(z-lo[0])/(hi[0]-lo[0])));
}

function sideMap(spec, side, number, reduced) {
  return drawTexture(reduced ? 512 : 1024, reduced ? 128 : 256, (ctx,w,h) => {
    const x = z => (HALF_LENGTH-z)/(HALF_LENGTH*2)*w;
    const y = metres => (1-metres)*h;
    ctx.fillStyle = '#' + spec.color.toString(16).padStart(6,'0');
    ctx.fillRect(0,0,w,h);
    function graphic(color, points) {
      ctx.beginPath();
      points.forEach(([z,height],i) => i ? ctx.lineTo(x(z),y(height)) : ctx.moveTo(x(z),y(height)));
      ctx.closePath();
      ctx.fillStyle = color;
      ctx.fill();
    }
    graphic('#9ea4ad',[[.99,.443],[.78,.515],[-.52,.656],[-1.22,.716],[-1.38,.651],[-1.14,.518],[.87,.312]]);
    graphic('#f2f2f2',[[.96,.394],[.74,.481],[-.56,.622],[-1.31,.691],[-1.37,.625],[-1.08,.530],[.72,.291]]);
    graphic('#1f2328',[[.94,.301],[.66,.402],[-.49,.511],[-1.23,.588],[-1.13,.455],[-.84,.382],[.55,.222],[.94,.221]]);
    graphic('#f2f2f2',[[.71,.258],[.53,.326],[-.32,.413],[-.76,.456],[-.88,.407],[.53,.294],[.72,.223]]);
    graphic('#814130',[[.687,.757],[.654,.756],[.575,.579],[.526,.391],[.467,.223],[-.864,.237],[-.977,.464],[-.866,.748],[-.832,.800],[-.823,.799],[-.856,.749],[-.968,.465],[-.854,.243],[.474,.231],[.537,.395],[.584,.584]]);
    const scale = h/256;
    ctx.save();
    ctx.translate(x(-.125),y(.480));ctx.scale(side*scale,scale);
    ctx.fillStyle='#1f2328';ctx.strokeStyle='#f2f2f2';ctx.lineWidth=3;
    ctx.beginPath();ctx.moveTo(-40,-56);ctx.lineTo(37,-63);ctx.lineTo(41,49);ctx.lineTo(-40,57);ctx.closePath();ctx.fill();ctx.stroke();
    ctx.fillStyle='#f2f2f2';ctx.textAlign='center';ctx.font='italic 900 95px Arial';ctx.fillText(String(number),0,29);
    ctx.font='bold 9px Arial';ctx.fillText('FACTORY SERIES',0,45);
    ctx.restore();
    ctx.save();ctx.translate(x(-.69),y(.46));ctx.scale(side*scale,scale);
    ctx.font='italic 900 27px Arial';ctx.textAlign='center';ctx.fillStyle='#f2f2f2';ctx.fillText('APEX',0,0);ctx.restore();
  }).texture;
}

function exteriorPanels(shell, m, spec, reduced, number) {
  const sidePanels = facets(shell,'stamped-quarters');
  const deck = facets(shell,'cinder-long-bonnet-and-trunk');
  const stations = new Set(SECTIONS.map(([z]) => z));
  const count = reduced ? 10 : 18;
  for (const axle of [-AXLE,AXLE]) {
    stations.add(axle-ARCH_RADIUS-.012);stations.add(axle+ARCH_RADIUS+.012);
    for (let i=0;i<=count;i++) stations.add(axle+ARCH_RADIUS*Math.cos(i*Math.PI/count));
  }
  const sorted = [...stations].sort((a,b) => a-b);
  const onArch = z => Math.abs(Math.abs(z)-AXLE) < ARCH_RADIUS+1e-8;
  function outline(z) {
    const [w,belt,,sillWidth] = section(z);
    const delta = Math.abs(Math.abs(z)-AXLE);
    const arc = onArch(z) ? .356+Math.sqrt(Math.max(0,ARCH_RADIUS**2-delta**2)) : SILL;
    const noseStation = z===SECTIONS.at(-1)[0];
    const edge = onArch(z) ? w-.015 : sillWidth;
    return {
      edge:[edge,arc,noseStation?hoodEdgeZ(edge):z],
      middle:[w,Math.max(arc+.012,belt-.125),noseStation?hoodEdgeZ(w):z],
      top:[w-.034,belt,noseStation?hoodEdgeZ(w-.034):z],
    };
  }
  for (const side of [-1,1]) {
    const printed = material(0xffffff,'cinder-side-graphics',.46,.075);
    printed.map = sideMap(spec,side,number,reduced);
    const face = (mat,p) => sidePanels.polygon(mat,signed(p,side));
    for (let i=1;i<sorted.length;i++) {
      const a=outline(sorted[i-1]),b=outline(sorted[i]),z=(sorted[i-1]+sorted[i])*.5;
      const hasLip=onArch(z);
      const bevel=([x,y,z])=>[x-.006,y+.023,z];
      const insetA=hasLip ? bevel(a.edge) : a.edge, insetB=hasLip ? bevel(b.edge) : b.edge;
      const skin=[insetA,insetB,b.middle,a.middle];
      const patch=signed(skin,side);
      if(z>-1.65&&z<1.12) sidePanels.polygon(printed,patch,patch.map(([,y,z])=>[(HALF_LENGTH-z)/(2*HALF_LENGTH),y]));
      else sidePanels.polygon(m.paint,patch);
      if(hasLip) face(m.paint,[a.edge,b.edge,insetB,insetA]);
      face(m.paint,[a.middle,b.middle,b.top,a.top]);
      const well = ([,y,z]) => [.637,y-.018,z];
      face(m.black,[a.edge,well(a.edge),well(b.edge),b.edge]);
      if (onArch(z)) face(m.black,[well(a.edge),[.637,SILL,a.edge[2]],[.637,SILL,b.edge[2]],well(b.edge)]);
    }
    face(m.trim,[[.797,.181,1.00],[.806,.180,-.971],[.848,.129,-.980],[.845,.128,1.015]]);
    face(m.black,[[.845,.128,1.015],[.848,.129,-.980],[.812,.108,-.962],[.808,.108,1.002]]);
    chamfered(shell,'cinder-flush-door-handle',.028,.030,.130,.006,[side*.819,.696,-.793],m.trim);
  }
  const stripeBands=[-.255,-.186,0,.186,.255];
  function surface(z,x) {
    const [w,belt,crown]=section(z);
    const a=Math.abs(x);
    const y=a<.45 ? lerp(crown,crown-.015,a/.45) :
      a<.64 ? lerp(crown-.015,belt+.028,(a-.45)/.19) :
      lerp(belt+.028,belt,(a-.64)/(w-.034-.64));
    return [x,y,z===SECTIONS.at(-1)[0]?hoodEdgeZ(x):z];
  }
  for(let i=1;i<SECTIONS.length;i++) {
    const a=SECTIONS[i-1][0],b=SECTIONS[i][0];
    const strip=(p,q,mat)=>deck.polygon(mat,[p(a),q(a),q(b),p(b)]);
    const edge=(z,side)=>side*(section(z)[0]-.034);
    if(a>=.72||b<=-1.91){
      const bands=[z=>edge(z,-1),z=>-.64,z=>-.45,...stripeBands.map(x=>()=>x),z=>.45,z=>.64,z=>edge(z,1)];
      for(let j=1;j<bands.length;j++){
        const p=bands[j-1],q=bands[j],centre=Math.abs((p(a)+q(a))*.5);
        strip(z=>surface(z,p(z)),z=>surface(z,q(z)),centre<.186?m.trim:centre<.255?m.white:m.paint);
      }
    }else{
      const sill=z=>lerp(.710,.716,(z+1.91)/2.63);
      for(const side of [-1,1]) {
        const outer=z=>surface(z,edge(z,side));
        const inner=z=>[side*sill(z),section(z)[1]+.004,z];
        strip(outer,inner,m.paint);
      }
    }
  }
  if (shell.userData.preserveEditableParts) {
    for (const side of [-1,1]) {
      const [x,y,z] = surface(1.88,side*.545);
      const plate = new THREE.Mesh(new THREE.CylinderGeometry(.034,.036,.006,24),m.silver);
      plate.name='flush-hood-pin-plate'; plate.position.set(x,y+.002,z); shell.add(plate);
      const lock = new THREE.Mesh(new THREE.TorusGeometry(.018,.0028,6,20),m.trim);
      lock.name='hood-retaining-ring'; lock.rotation.x=Math.PI*.42;
      lock.position.set(x,y+.010,z);shell.add(lock);
      link(shell,'hood-pin-crossbar',[x-.018,y+.009,z],[x+.018,y+.009,z],.004,m.silver);
    }
  }
  sidePanels.finish();deck.finish();
}

function greenhouse(shell,m) {
  const roof=region(shell,'cinder-closed-fastback-roof');
  const glass=region(shell,'cinder-glazing');
  const exterior=region(glass,'exterior-glazing'),interior=region(glass,'cockpit-windshield');
  glass.userData.exteriorCanopy=exterior;glass.userData.frontGlass=interior;
  const outer=facets(exterior,'smoke-glass'),wind=facets(interior,'driver-windshield');
  const panels=facets(roof,'steel-roof'), pillars=facets(shell,'cinder-fastback-sail-panel');
  const a=[.716,.839,.72], b=[.568,1.271,-.073];
  const c=[.581,1.246,-1.194],d=[.670,.853,-1.91];
  const windscreen=[...opposite([a],-1),a,b,...opposite([b],-1)];
  outer.polygon(m.glass,windscreen);wind.polygon(m.clear,windscreen);
  outer.polygon(m.glass,[c,...opposite([c,d],-1),d]);
  const rows=[
    [b[2],b[0],b[1],1.292],[-.24,.590,1.295,1.32],
    [-.69,.598,1.295,1.32],[-.99,.593,1.277,1.302],[c[2],c[0],c[1],1.266],
  ];
  const bands=[-1,-.80,-.44,-.345,0,.345,.44,.80,1];
  const point=([z,w,y,top],u)=>[u*w,lerp(top,y,u*u),z];
  for(let i=1;i<rows.length;i++){
    const p=rows[i-1],q=rows[i];
    for(let j=1;j<bands.length;j++){
      const l=bands[j-1],r=bands[j],x=Math.abs((l+r)*.5);
      panels.polygon(x<.345?m.trim:x<.44?m.white:m.paint,[point(p,l),point(p,r),point(q,r),point(q,l)]);
    }
    const liner=(row,u)=>{const [x,y,z]=point(row,u);return [x,y-.024,z];};
    panels.polygon(m.fabric,[liner(p,-1),liner(p,1),liner(q,1),liner(q,-1)]);
    for(const side of [-1,1])panels.polygon(m.paint,[point(p,side),point(q,side),liner(q,side),liner(p,side)]);
  }
  for(const side of [-1,1]){
    const q=points=>signed(points,side);
    const doorTop=[.601,1.284,-.692], doorBase=[.724,.826,-.866];
    const quarter=[.709,.853,-1.565], outerSail=[.739,.855,-1.800];
    outer.polygon(m.glass,q([a,b,[.588,1.298,-.262],doorTop,doorBase]));
    outer.polygon(m.glass,q([doorBase,doorTop,[.588,1.254,-1.119],quarter]));
    pillars.polygon(m.paint,q([[.588,1.254,-1.119],c,d,outerSail,quarter]));
    link(shell,'angled-a-pillar',...opposite([a,b],side),.037,m.trim,.046);
    link(shell,'coupe-b-pillar',...opposite([doorBase,doorTop],side),.029,m.trim,.037);
    link(shell,'window-belt-seal',...opposite([a,quarter],side),.018,m.trim);
  }
  panels.finish();pillars.finish();outer.finish();wind.finish();
  return {roof,glass};
}

function hoodScoop(shell,m,reduced) {
  const scoop=facets(shell,'raised-v8-air-scoop');
  const topFront=[[-.256,.941,1.415],[.256,.941,1.415]];
  const topRear=[[-.208,.895,.802],[.208,.895,.802]];
  const frontFloor=[[-.294,.818,1.456],[.294,.818,1.456]];
  const backFloor=[[-.238,.830,.798],[.238,.830,.798]];
  const opening=[
    [-.235,.851,1.446],[.235,.851,1.446],[.210,.924,1.424],[-.210,.924,1.424],
  ];
  const surround=[...frontFloor,topFront[1],topFront[0]];
  const depth=opening.map(([x,y,z])=>[x*.84,lerp(y,.881,.21),z-.235]);
  scoop.polygon(m.trim,[...topFront,topRear[1],topRear[0]]);
  scoop.polygon(m.trim,[...topRear,backFloor[1],backFloor[0]]);
  for(const i of [0,1])scoop.polygon(m.trim,[frontFloor[i],backFloor[i],topRear[i],topFront[i]]);
  for(let i=0;i<4;i++){
    const j=(i+1)%4;
    scoop.polygon(m.trim,[surround[i],surround[j],opening[j],opening[i]]);
    scoop.polygon(m.black,[opening[i],opening[j],depth[j],depth[i]]);
  }
  scoop.polygon(m.black,depth);
  if(!reduced) scoop.polygon(m.trim,[[0,.851,1.448],[.014,.851,1.448],[.014,.926,1.423],[0,.926,1.423]]);
  scoop.finish();
}

function factoryBadge(parent, label, x, y, z, width, rear=false) {
  const map=drawTexture(192,64,(ctx,w,h)=>{
    ctx.font='italic 900 46px Arial';ctx.textAlign='center';ctx.fillStyle='#f2f2f2';ctx.fillText(label,w/2,h*.76);
  }).texture;
  const mesh=new THREE.Mesh(new THREE.PlaneGeometry(width,width/3),new THREE.MeshBasicMaterial({map,transparent:true,depthWrite:false}));
  mesh.position.set(x,y,z);if(rear)mesh.rotation.y=Math.PI;parent.add(mesh);
}

function endTreatment(shell,m,reduced) {
  const nose=facets(shell,'cinder-upright-front');
  const rear=facets(shell,'cinder-wide-tail');
  const zRear=x=>-2.427+.118*(Math.abs(x)/.86)**2;
  function fascia(part,point,rings,materials) {
    for(let i=1;i<rings.length;i++) {
      const a=rings[i-1].map(point),b=rings[i].map(point);
      for(let j=0;j<a.length;j++){
        const k=(j+1)%a.length;
        part.polygon(materials[i-1],[a[j],a[k],b[k],b[j]]);
      }
    }
    part.polygon(materials.at(-1),rings.at(-1).map(point));
  }
  const frontPoint=([x,y,z=0])=>[x,y,frontZ(x)+z];
  const rearPoint=([x,y,z=0])=>[x,y,zRear(x)-z];
  const faceTop=[[-.798,.723,2.36],[-.64,.751,2.36],[-.45,.699,2.36],[-.255,.706,2.36],[-.186,.708,2.36],[0,.714,2.36],[.186,.708,2.36],[.255,.706,2.36],[.45,.699,2.36],[.64,.751,2.36],[.798,.723,2.36]].map(([x,y])=>[x,y,hoodEdgeZ(x)]);
  for(let i=1;i<faceTop.length;i++) {
    const a=faceTop[i-1],b=faceTop[i],x=Math.abs((a[0]+b[0])*.5);
    const point=([x,y])=>frontPoint([x*1.047,lerp(y,.690,.8),.009]);
    nose.polygon(x<.186?m.trim:x<.255?m.white:m.paint,[a,b,point(b),point(a)]);
  }
  const surround=[[-.834,.696,.009],[.834,.696,.009],[.868,.545],[.727,.373],[.464,.346],[-.464,.346],[-.727,.373],[-.868,.545]];
  const mask=[[-.778,.662,.004],[.778,.662,.004],[.816,.559,.009],[.701,.471,.005],[.480,.484,.003],[-.480,.484,.003],[-.701,.471,.005],[-.816,.559,.009]];
  fascia(nose,frontPoint,[surround,mask,mask.map(([x,y])=>[x*.986,lerp(y,.555,.115),-.041])],[m.paint,m.trim,m.black]);
  const lower=[[-.382,.341,-.005],[.382,.341,-.005],[.496,.184,.001],[-.496,.184,.001]];
  fascia(nose,frontPoint,[lower,[[-.340,.318,-.039],[.340,.318,-.039],[.439,.203,-.025],[-.439,.203,-.025]]],[m.trim,m.black]);
  const lip=[[-.845,.125,2.265],[-.686,.114,2.401],[-.434,.114,HALF_LENGTH],[.434,.114,HALF_LENGTH],[.686,.114,2.401],[.845,.125,2.265]];
  nose.polygon(m.trim,[...lip,[.843,.155,2.205],[-.843,.155,2.205]]);
  for(let i=1;i<lip.length;i++){
    const a=lip[i-1],b=lip[i];
    nose.polygon(m.black,[a,b,[b[0],b[1]-.032,b[2]],[a[0],a[1]-.032,a[2]]]);
  }
  for(const side of [-1,1]){
    const f=(part,point,mat,q)=>part.polygon(mat,signed(q.map(point),side));
    f(nose,frontPoint,m.paint,[[.382,.341,-.005],[.464,.346,0],[.727,.373,0],[.800,.337,.005],[.700,.269,.028],[.496,.184,.001]]);
    f(nose,frontPoint,m.trim,[[.496,.184,.001],[.700,.269,.028],[.800,.337,.005],[.822,.202,.029],[.681,.149,.051]]);
    f(nose,frontPoint,m.black,[[.704,.258,.029],[.799,.321,.011],[.802,.214,.031],[.667,.181,.044]]);
    nose.polygon(m.trim,signed([[.807,.176,hoodEdgeZ(.807)],[.822,.202,frontZ(.822)+.029],[.845,.125,2.265],[.843,.155,2.205]],side));
    f(nose,frontPoint,m.trim,[[.444,.625,.010],[.766,.642,.016],[.797,.569,.016],[.729,.526,.012],[.469,.533,.010],[.429,.559,.010]]);
    f(nose,frontPoint,m.graphite,[[.476,.603,.016],[.752,.619,.024],[.767,.580,.023],[.471,.563,.018]]);
    for(const [l,r] of [[.482,.609],[.620,.749]]){
      const hi=x=>.601+.059*(x-.482),lo=x=>hi(x)-.032;
      f(nose,frontPoint,m.head,[[l,hi(l),.023],[r,hi(r),.029],[r,lo(r),.029],[l,lo(l),.023]]);
    }
    const frontCorner=[
      [.798,.723,hoodEdgeZ(.798)],[.832,.598,hoodEdgeZ(.832)],[.807,.176,hoodEdgeZ(.807)],
    ];
    nose.polygon(m.paint,signed([frontCorner[0],frontPoint([.834,.696,.009]),frontPoint([.868,.545]),frontCorner[1]],side));
    nose.polygon(m.paint,signed([frontCorner[1],frontPoint([.868,.545]),frontPoint([.727,.373]),frontPoint([.800,.337,.005]),frontPoint([.822,.202,.029]),frontCorner[2]],side));
  }
  const tailMask=[[-.800,.713],[.800,.713],[.844,.641],[.756,.478],[-.756,.478],[-.844,.641]];
  const tailOuter=[[-.787,.749,-.003],[.787,.749,-.003],[.856,.645],[.795,.444],[-.795,.444],[-.856,.645]];
  fascia(rear,rearPoint,[tailOuter,tailMask,tailMask.map(([x,y])=>[x*.981,lerp(y,.59,.07),-.022])],[m.paint,m.trim,m.black]);
  const diffuser=[[-.749,.420,-.002],[.749,.420,-.002],[.829,.290,.008],[.746,.154,.007],[-.746,.154,.007],[-.829,.290,.008]];
  fascia(rear,rearPoint,[diffuser,[[-.691,.374,-.009],[.691,.374,-.009],[.755,.272,-.021],[.701,.164,-.042],[-.701,.164,-.042],[-.755,.272,-.021]]],[m.trim,m.black]);
  const rearTop=SECTIONS[0];
  for(const side of [-1,1]){
    const q=(mat,points)=>rear.polygon(mat,signed(points.map(rearPoint),side));
    q(m.paint,[[.000,.478,-.006],[.756,.478,.008],[.808,.442,.006],[.748,.419,.009],[0,.418,.003]]);
    q(m.red,[[.256,.673,.004],[.715,.673,.008],[.772,.632,.010],[.744,.537,.007],[.256,.536,.004]]);
    for(const y of [.579,.638]){
      q(m.tail,[[.286,y,.010],[.736,y,.017],[.751,y-.020,.016],[.286,y-.020,.011]]);
    }
    q(m.reverse,[[.312,.524,.005],[.377,.524,.005],[.377,.510,.005],[.312,.510,.005]]);
    const tailCorner=[[.754,.749,rearTop[0]],[.788,.624,rearTop[0]],[.743,.176,rearTop[0]]];
    rear.polygon(m.paint,signed([tailCorner[0],rearPoint([.787,.749,-.003]),rearPoint([.856,.645]),tailCorner[1]],side));
    rear.polygon(m.paint,signed([tailCorner[1],rearPoint([.856,.645]),rearPoint([.795,.444]),rearPoint([.829,.290,.008]),tailCorner[2]],side));
    rear.polygon(m.trim,signed([tailCorner[2],rearPoint([.829,.290,.008]),rearPoint([.746,.154,.007]),[.690,.137,-2.27]],side));
    for(const x of [.510,.639]) exhaust(shell,side*x,-2.407,m,reduced);
  }
  for(const x of [-.382,-.219,.219,.382]){
    const part=box(shell,'cinder-rear-diffuser-fin',[.022,.114,.230],[x,.220,-2.316],m.trim);
    part.rotation.x=.28;
  }
  box(shell,'cinder-solid-undertray',[1.31,.037,4.36],[0,.148,-.027],m.black);
  // A repeatable, low-resolution grille mask in the recess. The bumper remains solid geometry.
  const grille=material(0xffffff,'cinder-perforated-grille',.85);
  grille.map=drawTexture(128,64,(ctx,w,h)=>{
    ctx.fillStyle='#161a20';ctx.fillRect(0,0,w,h);ctx.fillStyle='#343a42';
    for(let y=0;y<h;y+=6)for(let x=0;x<w;x+=6)ctx.fillRect(x+(y%12?3:0),y,2,2);
  }).texture;
  grille.map.wrapS=grille.map.wrapT=THREE.RepeatWrapping;
  const grilleFace=(part,point,q,repeat)=>part.polygon(grille,q.map(point),q.map(([x,y])=>[(x+.75)*repeat,y*3.6]));
  grilleFace(nose,frontPoint,[[-.460,.643,-.025],[.460,.643,-.025],[.431,.493,-.025],[-.431,.493,-.025]],2);
  grilleFace(nose,frontPoint,[[-.327,.309,-.020],[.327,.309,-.020],[.421,.208,-.012],[-.421,.208,-.012]],2);
  factoryBadge(shell,'APEX',.120,.568,2.417,.162);
  factoryBadge(shell,'APEX',0,.612,-2.437,.192,true);
  nose.finish();rear.finish();
}

function exhaust(parent,x,z,m,reduced){
  const part=facets(parent,'cinder-rolled-metal-exhaust');
  const y=.257, segments=reduced?10:18;
  const rings=[[.062,z+.146],[.064,z+.017],[.054,z],[.043,z+.007],[.040,z+.133]];
  const point=([r,z],i)=>[x+Math.cos(i*2*Math.PI/segments)*r,y+Math.sin(i*2*Math.PI/segments)*r,z];
  for(let j=1;j<rings.length;j++)for(let i=0;i<segments;i++){
    const a=rings[j-1],b=rings[j];
    part.polygon(j===4?m.black:m.silver,[point(a,i),point(a,i+1),point(b,i+1),point(b,i)]);
  }
  part.polygon(m.black,Array.from({length:segments},(_,i)=>point(rings.at(-1),i)));
  part.finish();
}

function spoiler(shell,m){
  const part=facets(shell,'cinder-boot-ducktail');
  const rows=[
    [-.773,.796,-2.283],[-.642,.816,-2.286],[-.382,.833,-2.251],
    [.382,.833,-2.251],[.642,.816,-2.286],[.773,.796,-2.283],
  ].map(([x,y,z])=>[[x,y-.013,z+.090],[x,y+.095-Math.abs(x)*.02,z-.051],[x,y+.072-Math.abs(x)*.016,z-.118],[x,y-.014,z-.078]]);
  for(let i=1;i<rows.length;i++)for(let j=0;j<4;j++){
    const k=(j+1)%4;
    part.polygon(j===0?m.graphite:m.trim,[rows[i-1][j],rows[i][j],rows[i][k],rows[i-1][k]]);
  }
  part.polygon(m.trim,rows[0]);part.polygon(m.trim,rows.at(-1));
  part.finish();
}
function dashboard(cabin,m,layout,reduced) {
  const dash=facets(cabin,'cinder-wide-dual-cowl');
  const rail=[[-.716,.857,.487],[-.557,.880,.461],[-.252,.899,.418],
    [-.113,.924,.380],[.062,.922,.374],[.202,.935,.385],[.494,.946,.389],[.605,.895,.441],[.713,.874,.489]];
  const top=([x,y,z])=>[x,y+.008,z+.246];
  const under=([x,y,z])=>[x,y-.155,z+.009];
  for(let i=1;i<rail.length;i++){
    const a=rail[i-1],b=rail[i];
    dash.polygon(m.fabric,[a,b,top(b),top(a)]);
    dash.polygon(m.trim,[a,under(a),under(b),b]);
    const stripe=([x,y,z],drop)=>[x,y-drop,z-.002];
    dash.polygon(m.inlay,[stripe(a,.046),stripe(b,.046),stripe(b,.054),stripe(a,.054)]);
  }
  dash.finish();
  const {cluster}=layout;
  chamfered(cabin,'hooded-cinder-instrument-binnacle',.337,.136,.161,.028,cluster.binnacle,m.black);
  const display=(name,width,height,position,draw)=>{
    const data=drawTexture(384,104,draw);
    const screen=new THREE.Mesh(new THREE.PlaneGeometry(width,height),new THREE.MeshBasicMaterial({map:data.texture,toneMapped:false}));
    screen.name=name;screen.rotation.y=Math.PI;screen.position.fromArray(position);cabin.add(screen);
    return {...data,label:'CINDER  /  V8',accent:'#f28655',lastUpdate:-Infinity};
  };
  const gauges=display('cockpit-instrument-display',.278,.085,cluster.position,()=>{});
  chamfered(cabin,'infotainment-and-switch-panel',.285,.248,.093,.018,[-.064,.799,.408],m.black);
  const consoleDisplay=display('cinder-centre-display',.218,.082,[-.064,.858,.360],()=>{});
  function updateConsole(car){
    const percent=Math.round((car.throttle??0)*10)*10;
    const gear=car.gear??1;
    if(percent===consoleDisplay.percent && gear===consoleDisplay.gear)return;
    consoleDisplay.percent=percent;consoleDisplay.gear=gear;
    const {context:ctx,canvas,texture}=consoleDisplay;
    ctx.fillStyle='#181c22';ctx.fillRect(0,0,canvas.width,canvas.height);
    ctx.fillStyle='#ed915f';ctx.font='bold 22px sans-serif';ctx.fillText('APEX  /  V8 POWER',16,30);
    ctx.fillStyle='#d8dcdf';ctx.font='bold 18px sans-serif';ctx.fillText('THROTTLE '+percent+'%     GEAR '+gear,16,60);
    ctx.fillStyle='#da743d';ctx.fillRect(16,75,percent*3.50,5);
    texture.needsUpdate=true;
  }
  gauges.updateExtra=updateConsole;
  updateCockpitDisplay(gauges,{speed:0,gear:1,revFrac:0});
  cabin.userData.cockpitDisplay=gauges;
  for(const [x,y,z] of [[-.593,.819,.437],[.609,.855,.439]]){
    chamfered(cabin,'outboard-vent-frame',.138,.062,.024,.009,[x,y,z],m.silver);
    chamfered(cabin,'outboard-vent',.117,.043,.026,.007,[x,y,z-.009],m.black);
    box(cabin,'outboard-vent-vane',[.095,.006,.009],[x,y,z-.025],m.trim);
  }
  for(const x of [-.139,-.066,.011]){
    const dial=new THREE.Mesh(new THREE.CylinderGeometry(.019,.019,.015,reduced?8:14),m.silver);
    dial.rotation.x=Math.PI/2;dial.position.set(x,.758,.352);cabin.add(dial);
  }
  for(let i=0;i<3;i++) box(cabin,'centre-vent-vane',[.155,.009,.011],[-.058,.690-i*.014,.351],m.graphite);
}

function cockpit(shell,m,layout,reduced,mirrors) {
  const cabin=region(shell,'cinder-cockpit-2plus2');
  const detail=new THREE.Group();
  const lod=new THREE.LOD();
  lod.addLevel(detail,0);lod.addLevel(new THREE.Group(),16,.12);cabin.add(lod);
  box(cabin,'sealed-floor-pan',[1.435,.058,2.51],[0,.218,-.588],m.black);
  box(cabin,'firewall',[1.415,.61,.065],[0,.549,.650],m.trim);
  box(cabin,'trunk-bulkhead',[1.420,.562,.062],[0,.519,-1.802],m.trim);
  box(cabin,'parcel-shelf',[1.404,.055,.179],[0,.771,-1.825],m.fabric);
  const panels=facets(cabin,'cinder-interior-door-cards');
  for(const side of [-1,1]){
    const q=(mat,p)=>panels.polygon(mat,signed(p,side));
    q(m.trim,[[.702,.218,.678],[.706,.215,-1.815],[.713,.821,-1.818],[.723,.843,.720]]);
    q(m.fabric,[[.713,.817,.636],[.704,.804,-.916],[.666,.633,-.838],[.670,.654,.578]]);
    q(m.graphite,[[.674,.677,.458],[.672,.661,-.835],[.624,.560,-.740],[.632,.578,.362]]);
    q(m.inlay,[[.675,.684,.460],[.673,.666,-.841],[.672,.655,-.841],[.673,.672,.459]]);
    q(m.fabric,[[.700,.797,-.940],[.707,.805,-1.813],[.602,.621,-1.735],[.605,.605,-1.064]]);
    q(m.trim,[[.605,.605,-1.064],[.602,.621,-1.735],[.590,.225,-1.780],[.594,.222,-1.060]]);
    chamfered(cabin,'cinder-interior-door-release',.026,.033,.130,.007,[side*.671,.722,.234],m.silver);
    link(cabin,'interior-a-pillar-wrap',[side*.699,.831,.696],[side*.553,1.249,-.070],.034,m.fabric,.040);
    link(cabin,'interior-b-pillar-wrap',[side*.705,.824,-.865],[side*.577,1.250,-.700],.037,m.fabric,.034);
  }
  panels.finish();
  const seats=[];
  for(const side of [-1,1]){
    const x=side*.344;
    const seat=region(cabin,'cinder-front-seat-'+side);
    chamfered(seat,'front-cushion',.424,.109,.494,.035,[x,.326,-.444],m.fabric);
    const back=chamfered(seat,'front-backrest',.406,.467,.133,.045,[x,.575,-.655],m.fabric);
    back.rotation.x=-.21;
    chamfered(seat,'front-headrest',.218,.175,.119,.030,[x,.866,-.721],m.trim);
    for(const n of [-1,1]){
      link(seat,'front-thigh-bolster',[x+n*.166,.388,-.202],[x+n*.186,.412,-.627],.064,m.trim,.073);
      link(seat,'front-shoulder-bolster',[x+n*.163,.431,-.599],[x+n*.176,.782,-.684],.063,m.graphite,.075);
    }
    link(seat,'orange-backrest-inlay',[x,.405,-.544],[x,.782,-.662],.040,m.inlay,.008);
    link(seat,'orange-cushion-inlay',[x,.382,-.217],[x,.395,-.616],.040,m.inlay,.009);
    const aft=region(cabin,'cinder-rear-seat-'+side);
    chamfered(aft,'rear-cushion',.381,.108,.406,.035,[x,.349,-1.346],m.fabric);
    const rearBack=chamfered(aft,'rear-sculpted-backrest',.368,.365,.107,.030,[x,.558,-1.625],m.fabric);
    rearBack.rotation.x=-.19;
    chamfered(aft,'rear-headrest',.159,.127,.106,.022,[x,.768,-1.682],m.trim);
    link(aft,'rear-upholstery-inlay',[x,.380,-1.533],[x,.721,-1.601],.034,m.inlay,.007);
    if(!reduced){
      link(detail,'front-seat-belt',[side*.668,1.024,-.869],[side*.185,.421,-.608],.039,m.belt,.009);
      link(detail,'rear-seat-belt',[side*.645,.801,-1.644],[side*.141,.385,-1.282],.033,m.belt,.009);
    }
    for(const group of [seat,aft]){mergeMeshes(group,{recursive:true});seats.push(group);}
  }
  dashboard(cabin,m,layout,reduced);
  const tunnel=chamfered(cabin,'muscle-tunnel-console',.283,.218,1.230,.038,[0,.406,-.238],m.trim);
  tunnel.rotation.x=-.098;
  chamfered(cabin,'selector-alloy-surround',.135,.025,.191,.011,[0,.526,.061],m.silver);
  chamfered(cabin,'selector-leather-gaiter',.102,.037,.149,.017,[0,.544,.061],m.black);
  link(cabin,'manual-shift-stalk',[0,.547,.065],[0,.654,.052],.022,m.silver);
  const knob=new THREE.Mesh(new THREE.SphereGeometry(.035,reduced?10:16,8),m.silver);
  knob.name="manual-knob";
  knob.position.set(0,.661,.050);cabin.add(knob);
  chamfered(cabin,'console-padded-armrest',.214,.089,.419,.022,[0,.548,-.509],m.fabric);
  for(const [i,x] of [.245,.350,.450].entries()){
    link(cabin,'pedal-arm',[x,.422,.641],[x,.306,.559],.016,m.trim);
    chamfered(cabin,'brushed-pedal',i===2?.033:.057,.068,.017,.006,[x,.314,.548],m.silver);
  }
  const steering=buildSteeringWheel(layout.wheel,{reduced});
  box(steering,'orange-wheel-centre-marker',[.017,.012,.018],[0,layout.wheel.width*.5-.009,-.012],m.inlay);
  cabin.add(steering);cabin.userData.steering=steering;cabin.userData.eye={...layout.eye};
  const [x,y,z]=layout.wheel.position;
  link(cabin,'cinder-steering-column',[x,y,z+.025],[x,y-.050,.466],.050,m.trim);
  const mirror=buildInteriorMirror({
    position:layout.mirrors.centre,mount:layout.mirrorMount,width:.181,height:.048,glassWidth:.164,glassHeight:.037,
  });
  cabin.add(mirror.group);mirrors.push({mesh:mirror.surface,region:'centre'});
  const screens=['cockpit-instrument-display','cinder-centre-display'].map(name=>cabin.getObjectByName(name));
  mergeMeshes(cabin,{recursive:true,exclude:[...seats,steering,lod,mirror.group,...screens]});
  mergeMeshes(detail,{recursive:true});
  const driver=region(cabin,'cinder-driver');
  const helmet=new THREE.Mesh(new THREE.IcosahedronGeometry(.090,reduced?0:1),m.fabric);
  helmet.position.set(.344,1.123,-.590);driver.add(helmet);
  chamfered(driver,'driver-visor',.134,.045,.027,.009,[.344,1.143,-.509],m.black);
  chamfered(driver,'driver-suit',.285,.283,.179,.036,[.344,.876,-.546],m.trim);
  cabin.userData.driver=driver;cabin.userData.driverBody=driver;
  return {cabin,lod};
}

export function buildCinderV8(spec,common,{detail,authoring=false,number=1}={}) {
  const reduced=detail==='reduced'||getArtMobile(),layout=getCockpitLayout(spec);
  const root=new THREE.Group(),shell=region(root,'cinder-independent-long-hood-coupe');
  if(authoring) shell.userData.preserveEditableParts=true;
  const mats={
    paint:material(spec.color,'burnt-orange',.46,.075),
    inlay:material(0xe85b34,'orange-cockpit-inlay',.62),
    white:material(0xf2f2f2,'white-race-stripe',.45,.09),
    trim:material(0x1f2328,'graphite-trim',.62,.09),
    graphite:material(0x596271,'steel-grey',.55,.16),
    black:material(0x111418,'recess-black',.83),
    silver:material(0x9ea4ad,'rolled-steel',.36,.51),
    fabric:material(0x373d47,'dark-seat-and-dash-trim',.88),
    belt:material(0x242831,'seat-belt-webbing',.94),
    glass:new THREE.MeshStandardMaterial({name:'cinder-tinted-glass',color:0x26354b,roughness:.21,opacity:.62,
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
    clear:new THREE.MeshBasicMaterial({name:'cinder-clear-windscreen',color:0xa9bdd0,opacity:.023,
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
    head:common.headlightEmitter,tail:common.tailEmitter,red:common.redlight,reverse:common.reverseLens,
  };
  for(const m of [mats.head,mats.tail,mats.red,mats.reverse])m.side=THREE.DoubleSide;
  common.paint=mats.paint;
  exteriorPanels(shell,mats,spec,reduced,number);
  const {roof,glass}=greenhouse(shell,mats);
  hoodScoop(shell,mats,reduced);
  endTreatment(shell,mats,reduced);
  spoiler(shell,mats);
  const mirrors=[],housings=[];
  const {cabin,lod}=cockpit(shell,mats,layout,reduced,mirrors);
  for(const side of [-1,1]){
    const key=side===1?'left':'right',pos=layout.mirrors[key];
    link(shell,'short-muscle-mirror-mount',[side*.788,.828,.484],
      [pos[0]-side*.052,pos[1]-.021,pos[2]+.036],.031,mats.trim,.052);
    const {group,surface}=buildSideMirror({side,position:pos,material:mats.trim,frameMaterial:mats.black,yaw:.18});
    shell.add(group);housings.push(group);mirrors.push({mesh:surface,region:key});
  }
  mergeMeshes(shell,{recursive:true,exclude:[cabin,roof,glass,...housings]});
  const wheels=[];
  for(const front of [true,false])for(const side of [-1,1]){
    const pivot=region(root,'cinder-wheel-pivot');
    const x=side*(front?spec.body.track:1.56)*.5,z=spec.phys.wb*(front?.5:-.5);
    const assembly=wheelAssembly({r:spec.body.wheelR,width:front?.229:.258,
      dir:side,spokes:5,rimRatio:.78,hubColor:0xe85b34,caliper:0xbc491f,
      detail:reduced?'reduced':'full',surfaceDetail:false});
    pivot.position.set(x,spec.body.wheelR,z);pivot.add(assembly);
    pivot.userData={front,hx:x,hz:z,spin:assembly.userData.spin,discMat:assembly.userData.discMat};
    wheels.push(pivot);
  }
  return {group:root,shell,cabin,greenhouse:glass,wheels,shellY:0,visualLOD:lod,mirrorSurfaces:mirrors,
    roofPanel:roof,exteriorMirrors:[],handlesNumberDecals:true};
}

