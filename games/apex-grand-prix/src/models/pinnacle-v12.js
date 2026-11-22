import { buildPinnacleCabinTrim } from './pinnacle-cabin.js';
import { aimMirror } from './mirror-aim.js';
import { buildInteriorMirror } from './interior-mirror.js';
import * as THREE from '../../vendor/three.module.js';
import { wheelAssembly, updateCockpitDisplay, mergeMeshes, getArtMobile } from '../carart.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { facets, region, drawTexture, material, box, link, chamfered } from './mesh-parts.js';
import { buildSideMirror } from './side-mirror.js';
import { pinnacleWheel } from './pinnacle-steering.js';

const AXLE=1.31, END=2.36, ARCH=.423, SILL=.123;
const {lerp}=THREE.MathUtils;
const mirror=(points,side)=>side===1?points:points.map(([x,y,z])=>[-x,y,z]).reverse();

function sideLivery(spec,side,number,reduced) {
  return drawTexture(reduced?512:1024,reduced?128:256,(ctx,w,h)=>{
    const x=z=>(END-z)/(END*2)*w,y=v=>(1-v)*h;
    const color='#'+spec.color.toString(16).padStart(6,'0');
    function fill(ink,poly){
      ctx.beginPath();poly.forEach(([z,v],i)=>i?ctx.lineTo(x(z),y(v)):ctx.moveTo(x(z),y(v)));
      ctx.closePath();ctx.fillStyle=ink;ctx.fill();
    }
    ctx.fillStyle='#0f172a';ctx.fillRect(0,0,w,h);
    fill(color,[[1.3,.54],[.92,.638],[.16,.690],[-.86,.783],[-1.12,.823],[-1.24,.683],[.83,.507]]);
    fill('#9ca3af',[[.98,.483],[.65,.526],[-.88,.684],[-1.05,.657],[-.59,.604],[.88,.426]]);
    fill(color,[[.8,.245],[.42,.305],[-.86,.423],[-1.13,.453],[-.83,.298],[.43,.201]]);
    fill('#b9c1ca',[[.77,.240],[.45,.284],[-.92,.405],[-.88,.372],[.42,.242],[.76,.209]]);
    ctx.save();ctx.translate(x(.475),y(.424));ctx.scale(side*w/1024*.92,h/256*.80);
    ctx.beginPath();ctx.moveTo(-39,-58);ctx.lineTo(34,-61);ctx.lineTo(42,52);ctx.lineTo(-36,57);ctx.closePath();
    ctx.fillStyle='#111827';ctx.fill();ctx.lineWidth=3;ctx.strokeStyle='#d9e7ed';ctx.stroke();
    ctx.fillStyle='#f2f6fa';ctx.textAlign='center';ctx.font='italic 900 96px Arial';ctx.fillText(String(number),0,29);
    ctx.font='bold 8px Arial';ctx.fillText('FACTORY SERIES',0,44);ctx.restore();
    ctx.save();ctx.translate(x(.004),y(.397));ctx.scale(side*w/1024*.93,h/256);
    ctx.fillStyle='#edf2f6';ctx.font='italic 900 28px Arial';ctx.textAlign='center';ctx.fillText('APEX',0,0);ctx.restore();
  }).texture;
}

// Paired pod profiles. Each row defines outer width, crown, inner break and inner height.
const PODS=[
  [-2.335,.842,.629,.375,.611],[-2.19,.920,.707,.373,.645],[-1.86,.972,.782,.414,.680],
  [-1.62,.98,.823,.477,.685],[-1.31,.98,.859,.505,.704],[-1.06,.959,.783,.556,.674],
  [-.887,.924,.717,.610,.639],[-.71,.892,.685,.637,.607],[-.39,.841,.628,.615,.581],
  [.07,.812,.603,.590,.556],[.44,.817,.603,.586,.561],[.72,.863,.657,.551,.593],
  [1.02,.931,.775,.518,.612],[1.31,.977,.845,.510,.568],[1.51,.98,.808,.467,.509],
  [1.76,.954,.675,.425,.430],[2.016,.900,.490,.409,.352],[2.218,.834,.376,.390,.315],
];
function pod(z){
  const i=PODS.findIndex(row=>row[0]>=z);
  if(i===0)return PODS[0].slice(1);
  const b=PODS[i],a=PODS[i-1];
  return a.slice(1).map((v,j)=>lerp(v,b[j+1],(z-a[0])/(b[0]-a[0])));
}

function wheelPods(shell,m,spec,reduced,number) {
  const body=facets(shell,'pinnacle-sculpted-pods');
  const inside=facets(shell,'pinnacle-through-side-duct');
  const bottom=facets(shell,'pinnacle-carbon-undertray');
  const cutStart=-.859,cutEnd=-.285;
  const stations=new Set([...PODS.map(r=>r[0]),cutStart,cutEnd]);
  const steps=reduced?8:18;
  for(const axle of [-AXLE,AXLE]){
    stations.add(axle-ARCH-.004);stations.add(axle+ARCH+.004);
    for(let i=0;i<=steps;i++)stations.add(axle+ARCH*Math.cos(i*Math.PI/steps));
  }
  const sorted=[...stations].sort((a,b)=>a-b);
  function profile(z){
    const [w,y,ix,iy]=pod(z),d=Math.abs(Math.abs(z)-AXLE);
    const arch=d<ARCH+1e-8;
    const rim=arch?.368+Math.sqrt(Math.max(0,ARCH*ARCH-d*d)):SILL;
    const lip=arch ? [w-.018,rim,z] : [w-.086,SILL,z];
    const archCrest=Math.max(0,1-d/.57);
    return [lip,[w,Math.max(rim+.015,y-.098),z],[w-.028,y,z],
      [lerp(ix,w,.49),Math.max(iy+.021,y-.038+.041*archCrest),z],[ix,iy,z]];
  }
  for(const side of [-1,1]){
    const graphic=material(0xffffff,'pinnacle-livery-panel',.52,.12);
    graphic.map=sideLivery(spec,side,number,reduced);
    const face=(mat,q)=>body.polygon(mat,mirror(q,side));
    const channel=(mat,q)=>inside.polygon(mat,mirror(q,side));
    const ductSection=([s,b])=>{
      const mix=(t,z)=>[lerp(s[0],b[0],t),lerp(s[1],b[1],t),s[2]+z];
      return [mix(.15,.092),mix(.91,-.029)];
    };
    const print=q=>{
      const p=mirror(q,side);
      body.polygon(graphic,p,p.map(([,y,z])=>[(END-z)/(2*END),y]));
    };
    // Share vertices across each painted fender, preserving the hard carbon shoulder.
    const vertices=[],indices=[],segments=10;
    for(const [row,z] of sorted.entries()){
      const profileRow=profile(z),outer=profileRow[2],crest=profileRow[3],inner=profileRow[4];
      for(let j=0;j<=segments;j++){
        const t=j/segments,k=t*(1-t);
        const x=lerp(inner[0],outer[0],t);
        const y=lerp(inner[1],outer[1],t)+4*k*(crest[1]-(inner[1]+outer[1])*.5);
        vertices.push(side*x,y,z);
        if(row && j){
          const b=row*(segments+1)+j,a=b-segments-1;
          indices.push(...(side===1?[a-1,b-1,b,a-1,b,a]:[a-1,b,b-1,a-1,a,b]));
        }
      }
    }
    const skin=new THREE.BufferGeometry();
    skin.setAttribute('position',new THREE.Float32BufferAttribute(vertices,3));skin.setIndex(indices);skin.computeVertexNormals();
    const fender=new THREE.Mesh(skin,m.paint);fender.name='continuous-sculpted-wheel-pod';fender.castShadow=true;shell.add(fender);
    for(let i=1;i<sorted.length;i++){
      const a=profile(sorted[i-1]),b=profile(sorted[i]),z=(sorted[i-1]+sorted[i])/2;
      const cut=z>cutStart&&z<cutEnd;
      if(cut){
        const [a0,a1]=ductSection(a),[b0,b1]=ductSection(b);
        print([a[0],b[0],b0,a0]);print([a1,b1,b[1],a[1]]);
        const outer=[a0,b0,b1,a1];
        const throat=outer.map(([x,y,z])=>[x-.158,lerp(y,.36,.13),z-.105]);
        channel(m.void,throat);
        for(let k=0;k<4;k++){
          if((k===1&&sorted[i]!==cutEnd)||(k===3&&sorted[i-1]!==cutStart))continue;
          const n=(k+1)%4;
          channel(k===0?m.graphite:k===2?m.carbon:m.tub,[outer[k],outer[n],throat[n],throat[k]]);
        }
        if(!reduced)for(const t of [.35,.65]){
          const p=(u,v)=>u.map((value,j)=>lerp(value,v[j],t));
          const a=p(throat[0],throat[3]),b=p(throat[1],throat[2]);
          channel(m.graphite,[a,b,[b[0]+.045,b[1]+.018,b[2]],[a[0]+.045,a[1]+.018,a[2]]]);
        }
      }else if(z>cutEnd&&z<.82)print([a[0],b[0],b[1],a[1]]);
      else face(m.carbon,[a[0],b[0],b[1],a[1]]);
      face(z>-.92&&z<.84?m.paint:m.carbon,[a[1],b[1],b[2],a[2]]);

      const inner=([,y,z])=>Math.abs(Math.abs(z)-AXLE)<ARCH+1e-8?[.704,y-.057,z]:[.628,y-.017,z];
      face(m.tub,[a[0],inner(a[0]),inner(b[0]),b[0]]);
      if(Math.abs(Math.abs(z)-AXLE)<ARCH)face(m.void,[inner(a[0]),[.704,SILL,a[0][2]],[.704,SILL,b[0][2]],inner(b[0])]);
    }
    for(let i=0;i<6;i++){
      const z=1.12+i*.078;
      const edge=(z,t)=>{
        const row=profile(z),a=row[4],b=row[2],c=row[3];
        return [side*lerp(a[0],b[0],t),lerp(a[1],b[1],t)+4*t*(1-t)*(c[1]-(a[1]+b[1])*.5)+.004,z];
      };
      const vent=facets(shell,'wheel-arch-pressure-extractor');
      vent.polygon(m.void,[edge(z,.56),edge(z,.81),edge(z+.064,.81),edge(z+.064,.56)]);
      vent.finish();
      link(shell,'extractor-blade',edge(z+.055,.57),edge(z+.055,.80),.009,m.graphite,.013);
    }
    const s=points=>mirror(points,side);
    bottom.polygon(m.graphite,s([[.646,.121,1.01],[.877,.111,.829],[.919,.101,-1.01],[.724,.131,-.96]]));
    bottom.polygon(m.carbon,s([[.877,.111,.829],[.919,.101,-1.01],[.891,.078,-1.05],[.856,.083,.842]]));
    bottom.polygon(m.carbon,s([[.735,.124,-.895],[.893,.112,-1.046],[.878,.206,-.995],[.800,.192,-.754]]));
    chamfered(shell,'pinnacle-flush-release',.022,.026,.108,.006,[side*.792,.556,.354],m.tub);
  }
  body.finish();inside.finish();bottom.finish();
  box(shell,'closed-carbon-underfloor',[1.26,.038,4.19],[0,.121,-.023],m.tub);
}

function nose(shell,m) {
  const nose=facets(shell,'pinnacle-low-central-nose');
  const ducts=facets(shell,'pinnacle-front-venturi-and-splitter');
  const spine=[
    [[-.370,.315,2.218],[-.247,.352,2.306],[.247,.352,2.306],[.370,.315,2.218]],
    [[-.424,.430,1.76],[-.241,.411,1.77],[.241,.411,1.77],[.424,.430,1.76]],
    [[-.498,.559,1.34],[-.255,.454,1.34],[.255,.454,1.34],[.498,.559,1.34]],
    [[-.496,.591,.98],[-.286,.499,.98],[.286,.499,.98],[.496,.591,.98]],
    [[-.546,.594,.71],[-.387,.547,.734],[.387,.547,.734],[.546,.594,.71]],
  ];
  for(let i=1;i<spine.length;i++)for(let j=1;j<4;j++){
    nose.polygon(j===2&&i===4?m.carbon:m.paint,[spine[i-1][j-1],spine[i-1][j],spine[i][j],spine[i][j-1]]);
  }
  const lip=[[-.354,.273,2.223],[-.235,.293,2.318],[.235,.293,2.318],[.354,.273,2.223]];
  for(let j=1;j<lip.length;j++)nose.polygon(m.paint,[spine[0][j-1],spine[0][j],lip[j],lip[j-1]]);
  const floor=[[-.942,.103,1.93],[-.848,.092,2.237],[-.631,.093,2.326],[-.305,.091,END],
    [.305,.091,END],[.631,.093,2.326],[.848,.092,2.237],[.942,.103,1.93]];
  ducts.polygon(m.carbon,[...floor,[.807,.111,1.731],[-.807,.111,1.731]]);
  for(let i=1;i<floor.length;i++){
    const a=floor[i-1],b=floor[i];
    ducts.polygon(m.graphite,[a,b,[b[0],b[1]-.024,b[2]],[a[0],a[1]-.024,a[2]]]);
  }
  ducts.polygon(m.void,[[-.40,.121,2.032],[.40,.121,2.032],[.312,.294,2.097],[-.312,.294,2.097]]);
  for(const side of [-1,1]){
    const q=(part,mat,points)=>part.polygon(mat,mirror(points,side));
    const mouth=[[.367,.293,2.219],[.781,.398,2.222],[.850,.112,2.235],[.476,.110,2.303]];
    const throat=[[.422,.268,1.970],[.741,.333,1.948],[.768,.129,1.943],[.489,.129,1.982]];
    for(let i=0;i<4;i++){
      const j=(i+1)%4;
      q(ducts,i===3?m.graphite:m.tub,[mouth[i],mouth[j],throat[j],throat[i]]);
    }
    q(ducts,m.void,throat);
    for(let i=1;i<spine.length;i++){
      const a=spine[i-1][3],b=spine[i][3];
      const edge=([,,z])=>{const [,,x,y]=pod(z);return [x,y,z];};
      q(nose,m.paint,[a,edge(a),edge(b),b]);
    }
    q(nose,m.tub,[[.546,.594,.71],[.609,.589,.71],[.579,.584,.443],[.516,.606,.438]]);
    q(nose,m.carbon,[[.390,.315,2.218],[.834,.376,2.218],[.848,.112,2.239],[.785,.163,2.219]]);
    q(nose,m.carbon,[[.385,.303,2.241],[.793,.382,2.234],[.838,.416,2.155],[.412,.340,2.204]]);
    q(nose,m.graphite,[[.417,.314,2.245],[.789,.391,2.235],[.813,.407,2.191],[.433,.335,2.220]]);
    q(nose,m.head,[[.433,.321,2.246],[.786,.394,2.237],[.799,.404,2.212],[.443,.333,2.225]]);
    q(ducts,m.head,[[.730,.359,2.218],[.767,.369,2.229],[.849,.113,2.247],[.813,.111,2.251]]);
    q(ducts,m.carbon,[[.848,.110,2.246],[.924,.112,2.035],[.926,.295,2.063],[.864,.248,2.216]]);
    q(ducts,m.graphite,[[.453,.101,2.307],[.475,.111,2.307],[.388,.276,2.221],[.365,.273,2.223]]);
  }
  // Two interleaved diagonals behind the splitter, clipped to each duct.
  for(const [cx,width,z,y0,y1] of [[0,.57,2.110,.132,.274],[-.598,.25,2.000,.145,.260],[.598,.25,2.000,.145,.260]]){
    const height=y1-y0;
    for(const direction of [-1,1])for(let offset=-height;offset<width+height;offset+=.024){
      const start=Math.max(0,direction===1?-offset:offset-width);
      const end=Math.min(height,direction===1?width-offset:offset);
      if(end-start<.004)continue;
      link(shell,'radiator-expanded-mesh',[cx-width/2+offset+direction*start,y0+start,z],[cx-width/2+offset+direction*end,y0+end,z],.0032,m.graphite,.0032);
    }
  }
  nose.finish();ducts.finish();
}

function engineDeck(shell,m,reduced) {
  const deck=facets(shell,'pinnacle-ventilated-v12-cover');
  const center=[
    [-2.335,.378,.612,.598],[-2.19,.390,.666,.685],[-1.86,.418,.719,.748],
    [-1.60,.451,.766,.807],[-1.29,.505,.776,.827],[-1.045,.502,.794,.837],[-.813,.507,.775,.825],
  ];
  const p=([z,w,h,c],u)=>[w*u,lerp(c,h,Math.abs(u)),z];
  for(let i=1;i<center.length;i++){
    const a=center[i-1],b=center[i];
    const patch=(mat,u,v)=>deck.polygon(mat,[p(a,u),p(a,v),p(b,v),p(b,u)]);
    const mid=(a[0]+b[0])/2;
    patch(m.carbon,-.22,.22);
    for(const side of [-1,1]){
      patch(m.paint,.22*side,.42*side);patch(m.paint,.80*side,side);
      if(mid< -1.92||mid>-.94)patch(m.tub,.42*side,.80*side);
      else{
        const q=[p(a,.42*side),p(a,.80*side),p(b,.80*side),p(b,.42*side)];
        const inner=q.map(([x,y,z])=>[x*.91,y-.104,z-.027]);
        deck.polygon(m.void,inner);
        for(const j of [0,1,2,3]){
          const n=(j+1)%4;
          deck.polygon(m.tub,[q[j],q[n],inner[n],inner[j]]);
        }
        const slats=reduced?1:2;
        for(let j=0;j<slats;j++){
          const t=(j+.55)/slats;
          const left=q[0].map((value,k)=>lerp(value,q[3][k],t));
          const right=q[1].map((value,k)=>lerp(value,q[2][k],t));
          const lip=([x,y,z])=>[x,y-.042,z-.060];
          deck.polygon(m.graphite,[left,right,lip(right),lip(left)]);
        }
      }
      const near=[a[0],b[0]].map(z=>{const [,,x,y]=pod(z);return [x*side,y,z];});
      deck.polygon(m.carbon,[p(a,side),near[0],near[1],p(b,side)]);
    }
  }
  // The louvres open onto the engine bay. The centre spine separates the two banks.
  for(const side of [-1,1]){
    chamfered(shell,'v12-cylinder-bank',.177,.135,.577,.026,[side*.160,.581,-1.448],m.graphite);
  }
  deck.finish();
}

function rearAndWing(shell,m,spec,reduced) {
  const rear=facets(shell,'pinnacle-tail-and-diffuser');
  const p=([x,y,z])=>[x,y,-END+z];
  const rearFace=(mat,q)=>rear.polygon(mat,q.map(p));
  rearFace(m.carbon,[[-.84,.632,.025],[.84,.632,.025],[.909,.524,.072],[.871,.317,.033],
    [.613,.339,.035],[-.613,.339,.035],[-.871,.317,.033],[-.909,.524,.072]]);
  rearFace(m.void,[[-.843,.124,.039],[.843,.124,.039],[.793,.410,.169],[-.793,.410,.169]]);
  rearFace(m.tub,[[-.924,.097,.056],[.924,.097,.056],[.788,.174,.539],[-.788,.174,.539]]);
  rearFace(m.graphite,[[-.905,.106,.055],[.905,.106,.055],[.892,.081,.080],[-.892,.081,.080]]);
  for(const side of [-1,1]){
    const q=(mat,poly)=>rear.polygon(mat,mirror(poly.map(p),side));
    q(m.graphite,[[.175,.562,.023],[.781,.595,.032],[.853,.550,.046],[.767,.513,.029],[.190,.523,.022]]);
    q(m.red,[[.144,.571,.020],[.771,.580,.025],[.831,.552,.028],[.755,.526,.020],[.177,.535,.018]]);
    q(m.tail,[[.157,.553,.015],[.769,.570,.020],[.804,.555,.024],[.752,.546,.018],[.176,.537,.016]]);
    q(m.tail,[[.099,.572,.018],[.128,.575,.015],[.084,.493,.013],[.060,.496,.012]]);
    q(m.reverse,[[.249,.501,.018],[.322,.505,.018],[.320,.491,.018],[.249,.487,.018]]);
    q(m.graphite,[[.256,.343,.023],[.720,.401,.030],[.853,.316,.043],[.829,.266,.045],[.723,.346,.029],[.241,.306,.022]]);
    q(m.carbon,[[.814,.151,.051],[.895,.089,.048],[.970,.130,.273],[.970,.344,.266],[.899,.260,.118]]);
    q(m.paint,[[.788,.631,.030],[.843,.632,.032],[.927,.704,.190],[.877,.712,.249]]);
    q(m.carbon,[[.842,.629,.025],[.909,.524,.072],[.909,.332,.081],[.920,.423,.168],[.920,.610,.171]]);
    q(m.tub,[[.909,.332,.081],[.871,.317,.033],[.896,.095,.057],[.970,.130,.273],[.927,.244,.265]]);
    q(m.carbon,[[.814,.629,.025],[.842,.632,.025],[.909,.524,.072],[.842,.531,.025]]);
    q(m.carbon,[[.842,.531,.025],[.909,.524,.072],[.871,.317,.033],[.896,.095,.057],[.756,.123,.025]]);
    q(m.tub,[[.756,.123,.025],[.896,.095,.057],[.924,.097,.056],[.788,.174,.539]]);
  }
  const tips=reduced?[.34,.67]:[.26,.48,.69];
  for(const side of [-1,1])for(const base of tips){
    const x=base*side;
    const fin=[[x-.011,.100,-2.318],[x-.011,.126,-1.840],[x-.011,.210,-1.858],[x-.011,.352,-2.303]];
    const other=fin.map(([x,y,z])=>[x+.023,y,z]);
    rear.polygon(m.carbon,fin);rear.polygon(m.carbon,other);
    for(let j=0;j<4;j++){
      const k=(j+1)%4;
      rear.polygon(j===3?m.graphite:m.tub,[fin[j],fin[k],other[k],other[j]]);
    }
  }
  // The high centre exhaust has a deep metallic throat between the split tail lights.
  const exhaust=[[-.073,.286,0],[.073,.286,0],[.075,.455,0],[-.075,.455,0]];
  const bore=[[-.047,.306,.025],[.047,.306,.025],[.047,.437,.025],[-.047,.437,.025]];
  const deep=bore.map(([x,y,z])=>[x*.94,y,z+.134]);
  rearFace(m.void,deep);
  for(let j=0;j<4;j++){
    const k=(j+1)%4;
    rearFace(m.titanium,[exhaust[j],exhaust[k],bore[k],bore[j]]);
    rearFace(m.carbon,[bore[j],bore[k],deep[k],deep[j]]);
  }
  if(!reduced)rearFace(m.titanium,[[-.047,.362,.022],[.047,.362,.022],[.047,.377,.022],[-.047,.377,.022]]);
  rear.finish();

  const pivot=region(shell,'pinnacle-active-wing-hinge');
  pivot.position.set(0,.985,-1.944);
  const wing=facets(pivot,'pinnacle-sealed-wing-foil');
  const rows=[
    [-.950,-.019,-.062],[-.769,-.004,-.015],[-.532,.012,.012],
    [.532,.012,.012],[.769,-.004,-.015],[.950,-.019,-.062],
  ].map(([x,y,z])=>[[x,y-.023,z+.137],[x,y+.020,z+.060],[x,y+.012,z-.175],[x,y-.013,z-.153]]);
  for(let i=1;i<rows.length;i++)for(let j=0;j<4;j++){
    const k=(j+1)%4;
    wing.polygon(j===1?m.carbon:j===0?m.graphite:m.tub,[rows[i-1][j],rows[i][j],rows[i][k],rows[i-1][k]]);
  }
  wing.polygon(m.paint,rows[0]);wing.polygon(m.paint,rows.at(-1));
  for(const side of [-1,1]){
    const q=points=>mirror(points,side);
    link(shell,'pinnacle-fixed-swan-neck-lower',[side*.471,.705,-1.747],[side*.531,.961,-1.878],.045,m.tub,.115);
    link(shell,'pinnacle-swan-neck-arm',[side*.531,.961,-1.878],[side*.559,.982,-1.949],.047,m.carbon,.060);
    const edge=[[.949,-.063,-.244],[.953,.029,-.236],[.952,.062,.068],[.948,-.015,.054]];
    const outer=edge.map(([x,y,z])=>[x+.015,y,z]);
    wing.polygon(m.carbon,q(edge));wing.polygon(m.carbon,q(outer));
    for(let i=0;i<edge.length;i++){
      const j=(i+1)%edge.length;
      wing.polygon(i===1?m.paint:m.tub,q([edge[i],edge[j],outer[j],outer[i]]));
    }
    wing.polygon(m.paint,q([[.967,.061,.069],[.968,.024,.066],[.968,-.001,-.036],[.968,.050,-.044]]));
  }
  wing.finish();
  pivot.rotation.x=THREE.MathUtils.degToRad(spec.setup?.values.wing??10);
  mergeMeshes(pivot,{recursive:true});
  return pivot;
}

function canopy(shell,m) {
  const roof=region(shell,'pinnacle-1.06m-carbon-canopy');
  const glass=region(shell,'pinnacle-canopy-glazing');
  const exterior=region(glass,'exterior-laminated-canopy');
  const inner=region(glass,'interior-front-canopy');
  glass.userData.exteriorCanopy=exterior;glass.userData.frontGlass=inner;
  const g=facets(exterior,'panoramic-canopy'),clear=facets(inner,'transparent-driver-pane');
  const roofMesh=facets(roof,'pinnacle-crown-and-headliner');
  // Each cross section controls the waist, side windows and crown separately.
  const sections=[
    [.742,.386,.551,.409,.558,.232,.570,.578],
    [.438,.516,.605,.455,.704,.246,.783,.814],
    [.115,.557,.628,.458,.837,.260,.929,.950],
    [-.170,.562,.643,.431,.983,.264,1.024,1.037],
    [-.399,.567,.653,.440,.998,.268,1.044,1.060],
    [-.659,.551,.671,.447,.921,.259,1.016,1.034],
    [-.923,.513,.719,.428,.853,.243,.904,.924],
    [-1.068,.486,.749,.403,.793,.226,.819,.836],
  ];
  const ring=([z,b,by,w,wy,c,cy,peak])=>[[-b,by,z],[-w,wy,z],[-c,cy,z],[0,peak,z],[c,cy,z],[w,wy,z],[b,by,z]];
  for(let i=1;i<sections.length;i++){
    const a=ring(sections[i-1]),b=ring(sections[i]);
    for(let j=1;j<a.length;j++){
      const q=[a[j-1],a[j],b[j],b[j-1]];
      const crown=j>1&&j<6;
      if(crown&&i>=4&&i<=5){
        if(j===3||j===4)continue;
        roofMesh.polygon(m.carbon,q);
        roofMesh.polygon(m.fabric,q.map(([x,y,z])=>[x,y-.021,z]).reverse());
      }else if(crown&&i>5)roofMesh.polygon(m.carbon,q);
      else{
        g.polygon(m.glass,q);
        if(crown&&i<=3)clear.polygon(m.clear,q);
      }
    }
  }
  for(const side of [-1,1]){
    for(let i=1;i<sections.length;i++){
      const a=ring(sections[i-1]),b=ring(sections[i]);
      const p=a[6],q=b[6];
      const point=([x,y,z])=>[x+.061,y-.034,z];
      roofMesh.polygon(m.carbon,mirror([p,q,point(q),point(p)],side));
    }
    for(let i=1;i<=3;i++){
      const a=ring(sections[i-1])[5],b=ring(sections[i])[5];
      link(shell,'pinnacle-wrapped-windscreen-pillar',[side*a[0],a[1],a[2]],
        [side*b[0],b[1],b[2]],.020,m.carbon,.026);
    }
    link(shell,'pinnacle-rear-canopy-spar',[side*.555,.668,-.756],[side*.455,.933,-.615],.025,m.carbon,.039);
  }
  for(const station of [3,5]){
    const row=ring(sections[station]);
    for(let i=2;i<=5;i++)link(roof,'targa-crossmember',row[i-1],row[i],.024,m.carbon,.032);
  }
  const wiper=region(shell,'windscreen-wiper-pivot');
  wiper.position.set(.187,.594,.715);
  wiper.userData.native_cockpit_role='wiper_left';
  link(wiper,'wiper-alloy-arm',[0,0,0],[-.142,.040,-.062],.008,m.tub);
  link(wiper,'silicone-wiper-blade',[-.348,.043,-.081],[.074,.037,-.051],.010,m.void,.012);
  g.finish();clear.finish();roofMesh.finish();
  return {roof,glass};
}

function cockpit(shell,m,layout,reduced) {
  const cabin=region(shell,'pinnacle-carbon-cockpit-2plus0');
  const lod=new THREE.LOD(),trim=new THREE.Group();
  lod.addLevel(trim,0);lod.addLevel(new THREE.Group(),15,.10);cabin.add(lod);
  box(cabin,'pinnacle-sealed-cabin-floor',[1.124,.051,1.65],[0,.175,-.203],m.tub);
  box(cabin,'pinnacle-forward-bulkhead',[1.105,.436,.064],[0,.381,.590],m.carbon);
  box(cabin,'pinnacle-v12-firewall',[1.063,.529,.084],[0,.439,-.999],m.carbon);
  const doors=facets(cabin,'tapered-carbon-door-tub');
  const seats=[];
  for(const side of [-1,1]){
    const q=(mat,p)=>doors.polygon(mat,mirror(p,side));
    q(m.carbon,[[.555,.175,.611],[.563,.175,-1.028],[.556,.646,-.937],[.561,.627,.477]]);
    q(m.graphite,[[.555,.602,.471],[.551,.626,-.779],[.500,.479,-.745],[.489,.464,.402]]);
    q(m.tub,[[.489,.464,.402],[.500,.479,-.745],[.459,.391,-.673],[.450,.392,.291]]);
    q(m.accent,[[.485,.470,.394],[.495,.486,-.749],[.491,.479,-.752],[.481,.461,.386]]);
    chamfered(cabin,'pinnacle-door-release',.026,.027,.094,.008,[side*.494,.516,.244],m.titanium);
    link(cabin,'pinnacle-rear-interior-hoop',[side*.511,.651,-.892],[side*.377,.905,-.740],.027,m.tub,.037);
    const x=side*.281,seat=region(cabin,'pinnacle-bucket-seat-'+side);
    chamfered(seat,'reclined-bucket-bottom',.402,.097,.483,.031,[x,.268,-.355],m.fabric);
    const back=chamfered(seat,'reclined-carbon-seat-back',.376,.432,.092,.035,[x,.479,-.625],m.fabric);
    back.rotation.x=-.30;
    chamfered(seat,'low-integrated-headrest',.205,.143,.114,.021,[x,.735,-.699],m.tub);
    for(const n of [-1,1]){
      link(seat,'shoulder-support',[x+n*.164,.327,-.547],[x+n*.154,.662,-.650],.061,m.graphite,.068);
      link(seat,'lower-support',[x+n*.164,.317,-.166],[x+n*.175,.328,-.561],.056,m.tub,.068);
      link(seat,'stitched-teal-edge',[x+n*.138,.358,-.535],[x+n*.136,.645,-.645],.010,m.accent,.009);
      if(!reduced){
        link(trim,'four-point-harness',[x+n*.066,.680,-.628],[x+n*.035,.321,-.504],.026,m.tub,.009);
        chamfered(trim,'harness-buckle',.030,.021,.020,.004,[x+n*.035,.338,-.497],m.titanium);
      }
    }
    mergeMeshes(seat,{recursive:true});seats.push(seat);
  }
  doors.finish();

  const dash=facets(cabin,'pinnacle-sculpted-instrument-rail');
  const rail=[[-.542,.681,.411],[-.374,.697,.356],[-.143,.718,.325],[.064,.732,.325],[.169,.756,.303],[.418,.763,.304],[.542,.701,.440]];
  const cap=([x,y,z])=>[x,y+.012,z+.169];
  const low=([x,y,z])=>[x,y-.097,z+.018];
  for(let i=1;i<rail.length;i++){
    const a=rail[i-1],b=rail[i];
    dash.polygon(m.graphite,[a,b,cap(b),cap(a)]);
    dash.polygon(m.carbon,[a,low(a),low(b),b]);
    dash.polygon(m.accent,[a,b,[b[0],b[1]-.010,b[2]-.001],[a[0],a[1]-.010,a[2]-.001]]);
  }
  dash.finish();
  const {cluster}=layout;
  chamfered(cabin,'low-instrument-shroud',.304,.105,.130,.021,cluster.binnacle,m.tub);
  const panel=(name,w,h,point)=>{
    const data=drawTexture(384,100,()=>{});
    const mesh=new THREE.Mesh(new THREE.PlaneGeometry(w,h),new THREE.MeshBasicMaterial({map:data.texture,toneMapped:false}));
    mesh.name=name;mesh.position.fromArray(point);mesh.rotation.y=Math.PI;cabin.add(mesh);
    return {...data,label:'PINNACLE / V12',accent:'#5be6ce',lastUpdate:-Infinity};
  };
  const display=panel('cockpit-instrument-display',.250,.068,cluster.position);
  const data=panel('pinnacle-aero-display',.222,.061,[-.299,.659,.322]);
  display.updateExtra=car=>{
    const wing=Math.round((car.wingAngle??10)*2)/2,throttle=Math.round((car.throttle??0)*20)*5;
    if(wing===data.wing&&throttle===data.throttle)return;
    data.wing=wing;data.throttle=throttle;
    const {context:ctx,canvas,texture}=data;
    ctx.fillStyle='#111827';ctx.fillRect(0,0,canvas.width,canvas.height);
    ctx.fillStyle='#74e3d6';ctx.font='bold 23px sans-serif';ctx.fillText('AERO  '+wing.toFixed(1)+'°',15,29);
    ctx.fillStyle='#d8e5e9';ctx.font='bold 20px sans-serif';ctx.fillText('V12  /  THROTTLE  '+throttle+'%',15,62);
    ctx.fillStyle='#1bc7b0';ctx.fillRect(15,76,throttle*3.51,6);
    texture.needsUpdate=true;
  };
  cabin.userData.cockpitDisplay=display;
  updateCockpitDisplay(display,{speed:0,gear:1,revFrac:0});
  const console=chamfered(cabin,'low-central-carbon-spine',.193,.157,.974,.026,[0,.345,-.165],m.carbon);
  console.rotation.x=-.23;
  const fittings=buildPinnacleCabinTrim(cabin,m);
  const wheel=pinnacleWheel(layout.wheel,m,reduced);
  cabin.add(wheel);cabin.userData.steering=wheel;cabin.userData.eye={...layout.eye};
  const [x,y,z]=layout.wheel.position;
  link(cabin,'pinnacle-steering-column',[x,y,z+.025],[x,y-.057,.493],.039,m.carbon);
  const rearMirror=buildInteriorMirror({position:[0,.977,-.120],mount:[0,1.033,-.174],width:.156,height:.044,glassWidth:.146,glassHeight:.036});
  aimMirror(rearMirror.group,rearMirror.surface,'mirror_center',layout,0);
  rearMirror.group.userData.mirror_size=[.146,.036];cabin.add(rearMirror.group);
  const screens=['cockpit-instrument-display','pinnacle-aero-display'].map(name=>cabin.getObjectByName(name));
  mergeMeshes(cabin,{recursive:true,exclude:[...seats,wheel,lod,rearMirror.group,fittings,...screens]});
  mergeMeshes(trim,{recursive:true});
  const driver=region(cabin,'pinnacle-driver');
  driver.userData.native_role='driver_figure';
  const helmet=new THREE.Mesh(new THREE.IcosahedronGeometry(.083,reduced?0:1),m.fabric);
  helmet.position.set(.282,.899,-.551);driver.add(helmet);
  chamfered(driver,'driver-suit',.261,.245,.167,.032,[.282,.683,-.516],m.carbon);
  cabin.userData.driver=driver;cabin.userData.driverBody=driver;
  return {cabin,lod,rearMirror};
}

function turbineRim(r,width,_style,_spokes,color,side,detail){
  const reduced=detail==='reduced';
  const root=new THREE.Group();
  const silver=material(0xaab3bf,'forged-titanium-silver',.34,.56);
  const graphite=material(0x46505f,'rim-recess',.46,.40);
  const centre=material(color,'teal-centre-lock',.37,.34);
  const ring=new THREE.LatheGeometry([
    new THREE.Vector2(r*.86,-width*.42),new THREE.Vector2(r*.96,-width*.42),new THREE.Vector2(r,-width*.38),
    new THREE.Vector2(r,width*.39),new THREE.Vector2(r*.971,width*.46),new THREE.Vector2(r*.924,width*.46),
    new THREE.Vector2(r*.884,width*.40),
  ],reduced?22:40);
  ring.rotateZ(-Math.PI/2);
  if(side<0)ring.rotateY(Math.PI);
  const rim=new THREE.Mesh(ring,silver);root.add(rim);
  const blades=facets(root,'pinnacle-seven-forged-spokes');
  const polar=(rho,angle,depth)=>[side*width*depth,r*rho*Math.cos(angle),r*rho*Math.sin(angle)];
  for(let i=0;i<7;i++){
    const a=i*2*Math.PI/7;
    const front=[polar(.193,a-.36,.403),polar(.88,a-.100,.415),polar(.942,a+.096,.412),
      polar(.79,a+.237,.392),polar(.20,a+.35,.392)];
    const back=front.map(([x,y,z])=>[x-side*.025,y,z]);
    blades.polygon(silver,front);
    for(let j=0;j<5;j++){
      const n=(j+1)%5;
      blades.polygon(graphite,[front[j],back[j],back[n],front[n]]);
    }
  }
  blades.finish();
  const hub=new THREE.Mesh(new THREE.CylinderGeometry(r*.207,r*.204,width*.092,reduced?9:15),graphite);
  const lock=new THREE.Mesh(new THREE.CylinderGeometry(r*.139,r*.168,width*.061,reduced?8:12),centre);
  for(const [object,at] of [[hub,.391],[lock,.449]]){
    object.rotation.z=-side*Math.PI/2;object.position.x=side*width*at;root.add(object);
  }
  mergeMeshes(root,{recursive:true});
  return root;
}

export function buildPinnacleV12(spec,common,{detail,number=1,showroom=false,authoring=false}={}){
  const reduced=detail==='reduced'||getArtMobile();
  const layout=getCockpitLayout(spec);
  const root=new THREE.Group(),shell=region(root,'pinnacle-independent-carbon-monocoque');
  if(authoring)root.userData.preserveEditableParts=true;
  const mats={
    paint:material(spec.color,'teal-gloss',.36,.17),
    accent:material(0x14b8a6,'teal-interior',.58),
    carbon:material(0x18191b,'satin-carbon',.57,.13),
    tub:material(0x0f172a,'carbon-monocoque',.48,.13),
    graphite:material(0x5c6574,'graphite-edge',.54,.19),
    void:material(0x0b0e15,'duct-shadow',.89),
    titanium:material(0x9ca3af,'brushed-titanium',.34,.49),
    fabric:material(0x29282a,'cockpit-technical-fabric',.88),
    red:common.redlight,tail:common.tailEmitter,reverse:common.reverseLens,head:common.headlightEmitter,
    glass:new THREE.MeshStandardMaterial({name:'pinnacle-smoked-glass',color:0x30435c,opacity:.58,roughness:.21,
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
    clear:new THREE.MeshBasicMaterial({name:'low-distortion-cockpit-pane',color:0xb0cbd7,opacity:.017,
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
  };
  for(const mat of [mats.red,mats.tail,mats.reverse,mats.head])mat.side=THREE.DoubleSide;
  mats.fabric.emissive.set(0x131e29);mats.fabric.emissiveIntensity=.32;
  common.paint=mats.paint;
  wheelPods(shell,mats,spec,reduced,number);
  nose(shell,mats);
  engineDeck(shell,mats,reduced);
  const {roof,glass}=canopy(shell,mats);
  const activeWing=rearAndWing(shell,mats,spec,reduced);
  const {cabin,lod,rearMirror}=cockpit(shell,mats,layout,reduced);
  const housings=[],mirrors=[{mesh:rearMirror.surface,region:"centre"}];
  for(const side of [-1,1]){
    const key=side===1?'left':'right',pos=layout.mirrors[key];
    link(shell,'pinnacle-slim-mirror-stalk',[side*.671,.633,.438],[pos[0]-side*.046,pos[1]-.022,pos[2]+.045],.023,mats.carbon,.039);
    const {group,surface}=buildSideMirror({side,position:pos,material:mats.carbon,frameMaterial:mats.tub,yaw:.26});
    aimMirror(group,surface,"mirror_"+key,layout,side);
    shell.add(group);housings.push(group);mirrors.push({mesh:surface,region:key});
  }
  mergeMeshes(shell,{recursive:true,exclude:[cabin,roof,glass,activeWing,...housings]});
  const wheels=[];
  for(const front of [true,false])for(const side of [-1,1]){
    const pivot=region(root,'pinnacle-wheel-upright');
    const x=side*(front?spec.body.track:1.67)*.5,z=spec.phys.wb*(front?.5:-.5);
    const assembly=wheelAssembly({r:spec.body.wheelR,width:front?.245:.282,dir:side,rimRatio:.805,
      hubColor:0x14b8a6,caliper:0x11bab9,discColor:0x565155,buildRim:turbineRim,
      detail:reduced?'reduced':'full',surfaceDetail:showroom&&!reduced});
    pivot.position.set(x,spec.body.wheelR,z);pivot.add(assembly);
    pivot.userData={front,hx:x,hz:z,spin:assembly.userData.spin,discMat:assembly.userData.discMat};
    wheels.push(pivot);
  }
  return {group:root,shell,cabin,greenhouse:glass,wheels,shellY:0,activeWing,visualLOD:lod,mirrorSurfaces:mirrors,
    roofPanel:roof,exteriorMirrors:[],handlesNumberDecals:true};
}
