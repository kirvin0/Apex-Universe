import { voltConsole, voltSeat } from './volt-cabin.js';
import { aimMirror } from './mirror-aim.js';
import * as THREE from '../../vendor/three.module.js';
import { wheelAssembly, updateCockpitDisplay, mergeMeshes, getArtMobile } from '../carart.js';
import { createElectricState, electricDemand } from '../electric-drive.js';
import { drivetrain } from '../tuning.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { region, facets, drawTexture, material, box, link, chamfered } from './mesh-parts.js';
import { buildSideMirror } from './side-mirror.js';
import { buildInteriorMirror } from './interior-mirror.js';
import { buildSteeringWheel } from './steering-wheel.js';

const AXLE=1.39, END=2.24, ARCH=.402;
const {lerp}=THREE.MathUtils;
const frontZ=x=>END-.122*Math.abs(x);
const rearZ=x=>-END+.078*Math.abs(x);
const endZ=(z,x)=>z===PANELS.at(-1)[0]?frontZ(x)-.052:z;
const reflect=(points,side)=>side>0?points:points.map(([x,y,z])=>[-x,y,z]).reverse();

// z, widest crease, belt height, sill width, hood/deck crown.
const PANELS=[
  [-2.195,.838,.910,.783,.927],[-1.98,.909,.958,.838,.952],[-1.68,.948,1.000,.871,.962],
  [-1.39,.960,1.005,.875,.957],[-1.06,.925,.979,.839,.946],[-.78,.884,.955,.803,.934],
  [-.35,.872,.942,.794,.919],[.21,.868,.935,.785,.911],[.66,.891,.930,.797,.907],
  [.86,.920,.931,.838,.905],[1.12,.947,.924,.869,.885],[1.39,.958,.914,.878,.849],
  [1.66,.930,.846,.857,.792],[1.94,.886,.747,.805,.718],[2.153,.805,.666,.770,.681],
];
const BOLT=[[-.28,.10],[.13,.49],[.06,.16],[.37,.16],[-.13,-.48],[-.05,-.12],[-.34,-.12]];
function section(z){
  const i=PANELS.findIndex(row=>row[0]>=z);
  if(i<=0)return PANELS[i===0?0:PANELS.length-1].slice(1);
  const a=PANELS[i-1],b=PANELS[i],t=(z-a[0])/(b[0]-a[0]);
  return a.slice(1).map((v,k)=>lerp(v,b[k+1],t));
}
function paintSide(spec,side,number,reduced){
  return drawTexture(reduced?512:1024,reduced?128:256,(ctx,w,h)=>{
    const x=z=>(END-z)/(2*END)*w,y=v=>(1.2-v)/1.2*h;
    const poly=(color,points)=>{
      ctx.beginPath();points.forEach(([z,v],i)=>i?ctx.lineTo(x(z),y(v)):ctx.moveTo(x(z),y(v)));
      ctx.closePath();ctx.fillStyle=color;ctx.fill();
    };
    ctx.fillStyle='#'+spec.color.toString(16).padStart(6,'0');ctx.fillRect(0,0,w,h);
    poly('#0e5f5e',[[1.06,.627],[.64,.677],[-1.15,.797],[-1.50,.668],[-.95,.590],[.91,.489]]);
    poly('#1a3a3f',[[1.08,.529],[.53,.595],[-1.17,.723],[-1.32,.615],[-1.12,.371],[.75,.262]]);
    poly('#d4e9e7',[[.21,.534],[-1.18,.640],[-.972,.470],[.14,.378]]);
    poly('#94ffe8',[[.92,.269],[.54,.299],[-.98,.410],[-.99,.397],[.50,.283],[.92,.258]]);
    ctx.strokeStyle='#31635f';ctx.lineWidth=Math.max(.7,h/205);
    for(const seam of [[[.713,.93],[.698,.726],[.650,.528],[.554,.261]],
      [[-.439,.952],[-.420,.760],[-.449,.536],[-.512,.239]],
      [[-1.159,.986],[-1.125,.801],[-1.062,.632],[-.976,.386]]]){
      ctx.beginPath();seam.forEach(([z,v],i)=>i?ctx.lineTo(x(z),y(v)):ctx.moveTo(x(z),y(v)));ctx.stroke();
    }
    ctx.save();ctx.translate(x(.30),y(.584));ctx.scale(side*w/1024,h/256);
    ctx.beginPath();ctx.moveTo(-39,-51);ctx.lineTo(38,-61);ctx.lineTo(35,44);ctx.lineTo(-42,56);ctx.closePath();
    ctx.fillStyle='#111b22';ctx.fill();ctx.strokeStyle='#c8f6ee';ctx.lineWidth=3;ctx.stroke();
    ctx.fillStyle='#f1f7f7';ctx.textAlign='center';ctx.font='italic 900 83px Arial';ctx.fillText(String(number),0,28);
    ctx.font='bold 8px Arial';ctx.fillText('FACTORY SERIES',0,43);ctx.restore();
    ctx.save();ctx.translate(x(-.52),y(.519));ctx.scale(side*w/1024,h/256);
    ctx.font='italic 900 29px Arial';ctx.textAlign='center';ctx.fillStyle='#132b32';ctx.fillText('APEX',0,0);ctx.restore();
  }).texture;
}

function flankAndHood(shell,m,spec,reduced,number){
  const skin=facets(shell,'volt-shaped-doors-and-arches');
  const hood=facets(shell,'volt-shaped-closed-hood');
  const cuts=new Set(PANELS.map(row=>row[0]));
  const count=reduced?10:18;
  for(const axle of [-AXLE,AXLE]){
    for(let i=0;i<=count;i++)cuts.add(axle+ARCH*Math.cos(i*Math.PI/count));
    cuts.add(axle-ARCH-.006);cuts.add(axle+ARCH+.006);
  }
  const stations=[...cuts].sort((a,b)=>a-b);
  const onArch=z=>Math.abs(Math.abs(z)-AXLE)<=ARCH+1e-8;
  function rails(z){
    const [w,y,sill]=section(z),dx=Math.abs(Math.abs(z)-AXLE);
    const arch=onArch(z);
    const edge=arch?.348+Math.sqrt(Math.max(0,ARCH*ARCH-dx*dx)):.207;
    const darkLip=[arch?w-.009:sill,edge,z];
    const points=[darkLip,[darkLip[0]-.023,edge+(arch?.050:0),z],[w,Math.max(edge+.063,y-.125),z],[w-.043,y,z]];
    return points.map(([x,y,z])=>[x,y,endZ(z,x)]);

  }
  for(const side of [-1,1]){
    const print=material(0xffffff,'volt-door-livery',.48,.12);
    print.map=paintSide(spec,side,number,reduced);
    const face=(m,q)=>skin.polygon(m,reflect(q,side));
    const graphic=points=>{
      const q=reflect(points,side);
      skin.polygon(print,q,q.map(([,y,z])=>[(END-z)/(END*2),y/1.2]));
    };
    for(let i=1;i<stations.length;i++){
      const a=rails(stations[i-1]),b=rails(stations[i]),z=(a[0][2]+b[0][2])*.5;
      const band=[a[1],b[1],b[2],a[2]];
      if(z> -1.33&&z<1.24)graphic(band);else face(m.paint,band);

      if(onArch(z))face(m.arch,[a[0],b[0],b[1],a[1]]);
      const inside=([,y,z])=>[.664,y-.016,z];
      face(m.black,[a[0],inside(a[0]),inside(b[0]),b[0]]);
      if(onArch(z))face(m.black,[inside(a[0]),[.664,.197,a[0][2]],[.664,.197,b[0][2]],inside(b[0])]);
    }
    const pos=[],idx=[],steps=8;
    for(const [row,z] of stations.entries()){
      const [, , low,high]=rails(z);
      for(let j=0;j<=steps;j++){
        const a=j/steps*Math.PI/2;
        pos.push(side*lerp(high[0],low[0],Math.cos(a)),lerp(low[1],high[1],Math.sin(a)),lerp(low[2],high[2],j/steps));
        if(row && j){
          const b=row*(steps+1)+j,t=b-steps-1;
          idx.push(...(side===1?[t-1,b,b-1,t-1,t,b]:[t-1,b-1,b,t-1,b,t]));
        }
      }
    }
    const panel=new THREE.BufferGeometry();
    panel.setAttribute('position',new THREE.Float32BufferAttribute(pos,3));panel.setIndex(idx);panel.computeVertexNormals();
    const shoulder=new THREE.Mesh(panel,m.paint);shoulder.name='rolled-fender-and-shoulder';shoulder.castShadow=true;shell.add(shoulder);
    const rocker=[[.807,.204,.991],[.827,.222,-.986],[.899,.151,-1.047],[.869,.143,1.044]];
    face(m.graphite,rocker);
    face(m.black,[rocker[3],rocker[2],[.876,.108,-1.049],[.845,.110,1.047]]);
    face(m.glow,[[.822,.226,.646],[.849,.243,-.890],[.853,.238,-.911],[.825,.220,.649]]);
    for(const z of [.583,-.697]){
      const [width,belt]=section(z);
      chamfered(shell,'flush-volt-door-release',.020,.022,.117,.005,[side*(width-.012),belt-.104,z],m.deep);
    }
  }

  const edge=z=>[section(z)[0]-.043,section(z)[1],z];
  const hoodPoint=(z,u)=>{
    const [w,belt,,mid]=section(z);
    const at=Math.abs(u);
    const y=at<.58?lerp(mid,mid+.012,at/.58):lerp(mid+.012,belt,(at-.58)/.42);
    const x=u*(w-.043);
    return [x,y,endZ(z,x)];
  };
  for(let i=1;i<PANELS.length;i++){
    const a=PANELS[i-1][0],b=PANELS[i][0];
    if(a>=.66||b<=-1.98){
      const bands=[-1,-.81,-.57,-.22,.22,.57,.81,1];
      for(let j=1;j<bands.length;j++){
        const u=bands[j-1],v=bands[j],x=Math.abs((u+v)*.5);
        const panel=x>.57&&x<.81&&a>=.66&&b<=1.12?m.deep:m.paint;
        hood.polygon(panel,[hoodPoint(a,u),hoodPoint(a,v),hoodPoint(b,v),hoodPoint(b,u)]);
      }
    }else for(const side of [-1,1]){
      const rail=z=>[lerp(.695,.723,(z+1.98)/2.64),section(z)[1]+.005,z];
      hood.polygon(m.paint,reflect([edge(a),rail(a),rail(b),edge(b)],side));
    }
  }
  for(const side of [-1,1])for(let i=0;i<5;i++){
    const z=.744+i*.068;const a=hoodPoint(z,side*.59),b=hoodPoint(z,side*.78);
    a[1]+=.005;b[1]+=.005;link(shell,'bonnet-heat-exchanger-louvre',a,b,.008,m.graphite,.012);
  }
  const emblem=BOLT.map(([x,z])=>{
    const at=1.83-z*.274;
    const [,, ,mid]=section(at);
    return [x*.279,mid+.009,at];
  });
  for(const tri of THREE.ShapeUtils.triangulateShape(BOLT.map(p=>new THREE.Vector2(...p)),[])){
    hood.polygon(m.emblem,tri.map(i=>emblem[i]));
  }
  skin.finish();hood.finish();
  box(shell,'sealed-flat-battery-undertray',[1.32,.046,4.005],[0,.143,-.025],m.black);
}

function fascias(shell,m){
  const nose=facets(shell,'closed-ev-fascia-and-recessed-lamps');
  const tail=facets(shell,'volt-tailgate-and-closed-diffuser');
  const front=(x,y,depth=0)=>[x,y,frontZ(x)+depth];
  const rear=(x,y,depth=0)=>[x,y,rearZ(x)-depth];
  const frontSkin=(mat,points)=>nose.polygon(mat,points.map(p=>front(...p)));
  // Centre nose is shut. Only the low cooling duct and outboard brake ducts are open.
  const top=[0,.22,.57,.81,1].map(u=>[u*.762,u<.58?lerp(.681,.693,u/.58):lerp(.693,.666,(u-.58)/.42)]);
  for(const side of [-1,1]){
    for(let i=1;i<top.length;i++){
      const [x,y]=top[i-1],[u,v]=top[i];
      nose.polygon(m.paint,reflect([[x,y,frontZ(x)-.052],[u,v,frontZ(u)-.052],front(u,.622),front(x,.622)],side));
    }
    nose.polygon(m.paint,reflect([[0,.622],[.762,.622],[.837,.531],[.702,.425],[.535,.333],[0,.333]].map(p=>front(...p)),side));
    nose.polygon(m.deep,reflect([[0,.566,.004],[.355,.566,.004],[.382,.550,.005],[0,.550,.005]].map(p=>front(...p)),side));
  }
  const mouth=[[-.535,.333],[.535,.333],[.643,.177],[-.643,.177]];
  const recessed=mouth.map(([x,y])=>[x*.88,lerp(y,.249,.18),-.085]);
  for(const side of [-1,1]){
    const a=recessed[1],b=recessed[2];
    nose.polygon(m.black,reflect([[0,a[1],a[2]],a,b,[0,b[1],b[2]]].map(p=>front(...p)),side));
  }
  for(let i=0;i<4;i++){
    const j=(i+1)%4;frontSkin(m.arch,[mouth[i],mouth[j],recessed[j],recessed[i]]);
  }
  for(let row=0;row<4;row++){
    const y=.186+row*.031;
    for(let col=-15;col<=15;col++){
      const x=col*.035+(row%2)*.0175;
      if(Math.abs(x)>.54-row*.018)continue;
      const a=front(x-.0175,y,-.069),b=front(x,y+.018,-.069),c=front(x+.0175,y,-.069);
      link(shell,'radiator-diamond-lattice',a,b,.0028,m.graphite);
      link(shell,'radiator-diamond-lattice',b,c,.0028,m.graphite);
    }
  }
  const lip=[[-.904,.134,2.039],[-.780,.125,2.150],[-.542,.124,2.230],[.542,.124,2.230],
    [.780,.125,2.150],[.904,.134,2.039]];
  nose.polygon(m.graphite,[...lip,[.842,.157,1.914],[-.842,.157,1.914]]);
  for(let i=1;i<lip.length;i++){
    const a=lip[i-1],b=lip[i];
    nose.polygon(m.black,[a,b,[b[0],b[1]-.032,b[2]],[a[0],a[1]-.032,a[2]]]);
  }

  const endPanel=(mat,p,side)=>tail.polygon(mat,reflect(p.map(q=>rear(...q)),side));
  for(const side of [-1,1]){
    endPanel(m.arch,[[0,.447],[.806,.447],[.899,.330],[.836,.166],[0,.166]],side);
    endPanel(m.paint,[[0,.925],[.813,.925],[.884,.755],[.889,.539],[.799,.430],[0,.430]],side);
    endPanel(m.deep,[[0,.800,.006],[.847,.800,.006],[.869,.718,.010],[.707,.621,.012],[0,.621,.012]],side);
    endPanel(m.red,[[0,.795,.012],[.748,.795,.012],[.773,.758,.014],[0,.758,.014]],side);
    endPanel(m.tail,[[0,.781,.018],[.736,.781,.018],[.754,.766,.019],[0,.766,.019]],side);
    endPanel(m.black,[[0,.319,.010],[.652,.319,.010],[.751,.165,.028],[0,.165,.028]],side);
    endPanel(m.graphite,[[0,.184,.008],[.793,.184,.008],[.806,.130],[0,.130]],side);
    endPanel(m.deep,[[0,.297,.020],[.20,.297,.020],[.18,.191,.026],[0,.191,.026]],side);
  }
  for(const side of [-1,1]){
    const f=(mat,p)=>nose.polygon(mat,reflect(p.map(q=>front(...q)),side));
    const t=(mat,p)=>tail.polygon(mat,reflect(p.map(q=>rear(...q)),side));
    f(m.black,[[.294,.572,.005],[.762,.649,.008],[.788,.579,.012],[.714,.542,.008],[.325,.541,.010]]);
    f(m.graphite,[[.322,.560,.012],[.748,.628,.015],[.757,.591,.015],[.710,.563,.013],[.336,.551,.014]]);
    f(m.head,[[.348,.569,.017],[.741,.618,.021],[.739,.595,.021],[.373,.553,.018]]);
    f(m.paint,[[.535,.333],[.702,.425],[.837,.531],[.880,.390,-.029],[.822,.181,-.010],[.643,.177]]);
    f(m.deep,[[.714,.404,.014],[.797,.412,.014],[.860,.202,.010],[.794,.176,.013]]);
    f(m.black,[[.731,.383,.020],[.782,.397,.020],[.839,.209,.021],[.800,.193,.024]]);
    f(m.head,[[.738,.378,.025],[.763,.386,.025],[.831,.210,.027],[.804,.201,.027]]);
    nose.polygon(m.paint,reflect([[.762,.666,endZ(2.153,.762)],front(.762,.622),front(.837,.531),[.805,.541,endZ(2.153,.805)]],side));
    nose.polygon(m.paint,reflect([[.805,.541,endZ(2.153,.805)],front(.837,.531),front(.822,.181,-.010),[.770,.207,endZ(2.153,.770)]],side));
    t(m.red,[[.747,.796,.011],[.835,.779,.016],[.865,.714,.016],[.744,.709,.016]]);
    t(m.tail,[[.733,.782,.018],[.820,.765,.020],[.844,.721,.020],[.745,.722,.020],[.734,.734,.020],[.818,.735,.021],[.796,.754,.021],[.747,.767,.020]]);
    t(m.reverse,[[.689,.708,.018],[.750,.709,.018],[.745,.693,.019],[.689,.692,.020]]);
    t(m.graphite,[[.270,.348,.010],[.696,.355,.020],[.807,.215,.017],[.751,.188,.020],[.659,.307,.026],[.266,.309,.024]]);
    t(m.deep,[[.298,.289,.026],[.647,.292,.026],[.717,.197,.026],[.310,.194,.027]]);
    tail.polygon(m.paint,reflect([[0,.927,-2.195],[.795,.910,-2.195],rear(.813,.925),rear(0,.925)],side));
    tail.polygon(m.paint,reflect([[.795,.910,-2.195],rear(.813,.925),rear(.884,.755),[.838,.785,-2.195]],side));
    tail.polygon(m.paint,reflect([[.838,.785,-2.195],rear(.884,.755),rear(.889,.539),[.838,.530,-2.195]],side));
    tail.polygon(m.arch,reflect([[.838,.530,-2.195],rear(.889,.539),rear(.836,.166),[.783,.207,-2.195]],side));
  }
  const badge=drawTexture(192,64,(ctx,w,h)=>{
    ctx.fillStyle='#e1f5ef';ctx.font='italic 900 44px Arial';ctx.textAlign='center';ctx.fillText('APEX',w/2,46);
  }).texture;
  const logo=new THREE.Mesh(new THREE.PlaneGeometry(.235,.078),new THREE.MeshBasicMaterial({map:badge,transparent:true,depthWrite:false}));
  logo.rotation.y=Math.PI;logo.position.set(0,.683,-2.255);shell.add(logo);
  nose.finish();tail.finish();
}

function canopy(shell,m){
  const roof=region(shell,'volt-extended-panoramic-roof');
  const glazing=region(shell,'volt-glazing');
  const outside=region(glazing,'volt-tinted-outer-glass');
  const inside=region(glazing,'volt-clear-inner-windscreen');
  glazing.userData.exteriorCanopy=outside;glazing.userData.frontGlass=inside;
  const cap=facets(roof,'roof-and-closed-headliner');
  const glass=facets(outside,'tinted-volt-window');
  const driver=facets(inside,'clear-volt-windshield');
  const frame=facets(shell,'volt-floating-roof-pillars');
  const front=[.723,.935,.66], top=[.579,1.433,-.082];
  const rearTop=[.588,1.386,-1.687], rearBase=[.683,.964,-2.107];
  const a=[[-front[0],front[1],front[2]],front,top,[-top[0],top[1],top[2]]];
  glass.polygon(m.glass,a);driver.polygon(m.clear,a);
  glass.polygon(m.glass,[rearTop,[-rearTop[0],rearTop[1],rearTop[2]],[-rearBase[0],rearBase[1],rearBase[2]],rearBase]);
  for(const [x,role] of [[.41,'wiper_left'],[-.19,'wiper_right']]){
    const pivot=region(shell,'volt-'+role);
    pivot.position.set(x,.951,.649);
    pivot.userData.native_cockpit_role=role;
    link(pivot,'wiper-arm',[0,0,0],[-.16,.041,-.061],.009,m.graphite);
    link(pivot,'wiper-blade',[-.37,.050,-.075],[.06,.038,-.057],.010,m.graphite,.012);
  }
  const rows=[
    [top[2],top[0],top[1],1.462],[-.370,.622,1.476,1.502],[-.81,.644,1.479,1.506],
    [-1.250,.629,1.456,1.484],[-1.487,.606,1.429,1.457],[rearTop[2],rearTop[0],rearTop[1],1.412],
  ];
  const at=([z,w,e,h],u)=>[w*u,lerp(h,e,Math.abs(u)**2.2),z];
  const bands=[-1,-.85,-.42,0,.42,.85,1];
  for(let i=1;i<rows.length;i++){
    const a=rows[i-1],b=rows[i];
    for(let j=1;j<bands.length;j++){
      const u=bands[j-1],v=bands[j];
      cap.polygon(j===1||j===6?m.paint:m.arch,[at(a,u),at(a,v),at(b,v),at(b,u)]);
    }
    const liner=(r,u)=>{const [x,y,z]=at(r,u);return [x,y-.024,z];};
    cap.polygon(m.fabric,[liner(a,-1),liner(a,1),liner(b,1),liner(b,-1)]);
    for(const side of [-1,1])cap.polygon(m.deep,[at(a,side),at(b,side),liner(b,side),liner(a,side)]);
  }
  for(const side of [-1,1]){
    const q=(m,p)=>frame.polygon(m,reflect(p,side));
    const w=(p)=>glass.polygon(m.glass,reflect(p,side));
    const centreTop=[.627,1.465,-.488],centreBase=[.718,.963,-.455];
    const rearDoorTop=[.630,1.445,-1.186],rearDoorBase=[.706,.987,-1.218];
    const quarterTop=[.609,1.416,-1.505],quarterBase=[.706,1.006,-1.713];
    w([front,top,centreTop,centreBase]);w([centreBase,centreTop,rearDoorTop,rearDoorBase]);
    w([rearDoorBase,rearDoorTop,quarterTop,quarterBase]);
    q(m.deep,[quarterBase,quarterTop,rearTop,rearBase]);
    q(m.paint,[[.704,.989,-1.627],quarterBase,rearBase,[.803,.926,-2.166],[.795,.908,-1.98]]);
    for(const [name,a,b,w] of [['a',front,top,.034],['b',centreBase,centreTop,.043],
      ['c',rearDoorBase,rearDoorTop,.030]]){
      link(shell,'volt-'+name+'-pillar',[side*a[0],a[1],a[2]],[side*b[0],b[1],b[2]],w,m.deep,.035);
    }
    link(shell,'volt-window-seal',[side*.723,.933,.66],[side*.707,1.001,-1.714],.018,m.black,.023);
    const supports=[[side*.502,1.465,-.22],[side*.524,1.500,-.38],[side*.532,1.512,-.85],[side*.507,1.481,-1.37],[side*.478,1.445,-1.55]];
    const guide=new THREE.CatmullRomCurve3(supports.map(([x,y,z],i)=>new THREE.Vector3(x,y+(i===0||i===4?.006:.042),z)));
    const bar=new THREE.Mesh(new THREE.TubeGeometry(guide,30,.014,10,false),m.graphite);
    bar.name='satin-longitudinal-roof-rail';roof.add(bar);
    for(const i of [0,2,4]){
      const [x,y,z]=supports[i];
      link(roof,'roof-rail-foot',[x,y-.030,z],[x,y+(i===2?.044:.006),z],.032,m.black,.063);
    }
  }
  const spoiler=facets(shell,'volt-tailgate-spoiler');
  const sections=[
    [-.777,1.380,-1.643],[-.638,1.410,-1.691],[-.411,1.425,-1.727],
    [.411,1.425,-1.727],[.638,1.410,-1.691],[.777,1.380,-1.643],
  ].map(([x,y,z])=>[[x,y,z],[x,y+.022,z-.109],[x,y-.001,z-.347],[x,y-.040,z-.310]]);
  for(let i=1;i<sections.length;i++)for(let j=0;j<4;j++){
    const k=(j+1)%4;
    spoiler.polygon(j===1?m.arch:j===2?m.deep:m.black,[sections[i-1][j],sections[i][j],sections[i][k],sections[i-1][k]]);
  }
  spoiler.polygon(m.deep,sections[0]);spoiler.polygon(m.deep,sections.at(-1));
  for(const side of [-1,1]){
    link(shell,'volt-spoiler-pedestal',[side*.475,1.334,-1.701],[side*.572,1.398,-1.858],.063,m.black,.092);
    spoiler.polygon(m.glow,reflect([[.075,1.407,-2.075],[.586,1.391,-2.064],[.690,1.372,-2.036],
      [.689,1.362,-2.034],[.582,1.380,-2.061],[.075,1.397,-2.072]],side));
  }
  cap.finish();frame.finish();glass.finish();driver.finish();spoiler.finish();
  return {roof,glazing};
}

function displays(cabin,m,layout,spec){
  const screen=(name,w,h,point)=>{
    const data=drawTexture(512,164,()=>{});
    const mesh=new THREE.Mesh(new THREE.PlaneGeometry(w,h),new THREE.MeshBasicMaterial({map:data.texture,toneMapped:false}));
    mesh.rotation.y=Math.PI;mesh.position.fromArray(point);mesh.name=name;cabin.add(mesh);
    return {...data,lastUpdate:-Infinity};
  };
  const left=screen('cockpit-instrument-display',.303,.104,layout.cluster.position);
  const right=screen('volt-energy-display',.282,.127,[-.397,.952,.271]);
  left.draw=car=>{
    const {soc=1,driveKw=0,limitKw=0,regenKw=0,packC=29}=car.electric??{};
    const speed=Math.round(Math.abs(car.speed??0)*3.6),mode=car.reverse||car.forwardSpeed<-.5?'R':'D';
    const pct=(soc*100).toFixed(1),power=Math.round(driveKw),recover=Math.round(regenKw),limit=Math.round(limitKw),temp=Math.round(packC);
    const key=[speed,mode,pct,power,recover,limit,temp].join('/');
    if(left.key===key)return;
    left.key=key;left.lastSpeed=speed;left.lastGear=mode;left.lastSoc=+pct;left.lastRegen=recover;
    const draw=(data,callback)=>{
      const x=data.context;x.fillStyle='#09171e';x.fillRect(0,0,512,164);callback(x);data.texture.needsUpdate=true;
    };
    draw(left,x=>{
      x.fillStyle='#94ffe8';x.font='bold 21px sans-serif';x.fillText('VOLT / AWD',22,34);
      x.fillStyle='#f0f7fa';x.font='bold 82px sans-serif';x.fillText(String(speed),20,119);
      x.font='bold 27px sans-serif';x.fillText('km/h',220,119);
      x.fillStyle='#94ffe8';x.font='bold 55px sans-serif';x.fillText(mode,394,92);
      x.fillStyle='#225258';x.fillRect(22,134,465,10);
      x.fillStyle=recover?'#69d6c1':'#d3e9e6';x.fillRect(22,134,465*Math.min(1,recover?recover/145:power/Math.max(1,limit)),10);
    });
    draw(right,x=>{
      x.fillStyle='#94ffe8';x.font='bold 25px sans-serif';x.fillText('82 kWh   '+pct+'%',19,35);
      x.fillStyle='#28615f';x.fillRect(20,49,466,10);x.fillStyle='#8df4dc';x.fillRect(20,49,466*soc,10);
      x.fillStyle='#e4f5f1';x.font='bold 23px sans-serif';x.fillText('DRAW '+power+' kW     LIMIT '+limit+' kW',19,95);
      x.fillStyle='#94ffe8';x.fillText('REGEN '+recover+' kW     PACK '+temp+' °C',19,134);
    });
  };
  cabin.userData.cockpitDisplay=left;
  chamfered(cabin,'low-volt-driver-display-housing',.350,.143,.100,.024,layout.cluster.binnacle,m.black);
  chamfered(cabin,'volt-energy-display-housing',.316,.157,.093,.021,[-.397,.952,.322],m.black);
  const hood=facets(cabin,'volt-stitched-instrument-cowl');
  const rail=[[.150,1.011],[.159,1.112],[.208,1.146],[.477,1.146],[.530,1.111],[.545,1.006]];
  for(let i=1;i<rail.length;i++){
    const [x0,y0]=rail[i-1],[x1,y1]=rail[i];
    hood.polygon(m.fabric,[[x0,y0,.217],[x1,y1,.217],[x1,y1-.032,.413],[x0,y0-.032,.413]]);
    link(cabin,'binnacle-edge-stitch',[x0,y0,.216],[x1,y1,.216],.0014,m.mint);
  }
  hood.finish();
  const preview=createElectricState(spec.batteryKwh),motor=drivetrain(spec,spec.setup);
  electricDemand(preview,motor,0,0,0,spec.setup?.values??{},false);
  updateCockpitDisplay(left,{speed:0,electric:preview});
  return [cabin.getObjectByName('cockpit-instrument-display'),cabin.getObjectByName('volt-energy-display')];
}

function cockpit(shell,m,layout,reduced,mirrors,spec){
  const cabin=region(shell,'volt-electric-cockpit-2plus2');
  const lod=new THREE.LOD(),trim=new THREE.Group();
  lod.addLevel(trim,0);lod.addLevel(new THREE.Group(),16,.10);cabin.add(lod);
  box(cabin,'closed-battery-platform-floor',[1.412,.062,2.547],[0,.286,-.575],m.black);
  box(cabin,'volt-front-bulkhead',[1.430,.649,.066],[0,.605,.659],m.black);
  box(cabin,'volt-rear-bulkhead',[1.396,.590,.086],[0,.575,-1.825],m.arch);
  box(cabin,'hatch-parcel-shelf',[1.351,.045,.242],[0,.891,-1.874],m.fabric);
  const liner=facets(cabin,'volt-continuous-inner-door-liner');
  const seats=[];
  for(const side of [-1,1]){
    const q=(m,p)=>liner.polygon(m,reflect(p,side));
    q(m.deep,[[.705,.294,.677],[.705,.297,-1.860],[.709,.973,-1.858],[.728,.938,.669]]);
    q(m.fabric,[[.715,.906,.561],[.700,.928,-1.734],[.646,.665,-1.675],[.655,.648,.449]]);
    q(m.arch,[[.657,.666,.461],[.650,.690,-1.673],[.599,.556,-1.612],[.603,.563,.360]]);
    q(m.glow,[[.660,.699,.417],[.656,.724,-1.663],[.654,.716,-1.667],[.657,.691,.413]]);
    chamfered(cabin,'volt-inner-door-pull',.025,.033,.128,.007,[side*.656,.768,.321],m.alloy);
    link(cabin,'volt-interior-windshield-pillar',[side*.701,.936,.645],[side*.563,1.404,-.081],.034,m.fabric,.040);
    link(cabin,'volt-interior-central-pillar',[side*.702,.943,-.452],[side*.609,1.448,-.488],.045,m.fabric,.045);
    for(const row of [0,1]){
      const x=side*.348,z=row===0?-.380:-1.347,y=row===0?.430:.451;
      const seat=region(cabin,row?'volt-rear-seat-'+side:'volt-front-seat-'+side);
      voltSeat(seat,x,y,z,row===1,m);
      if(!reduced)link(trim,'volt-shoulder-belt',[side*.655,y+.60,z-.31],[x-side*.168,y+.040,z-.11],.027,m.black,.009);
      mergeMeshes(seat,{recursive:true});seats.push(seat);
    }
  }
  liner.finish();
  const dash=facets(cabin,'volt-floating-dash-with-mint-inlay');
  const rail=[[-.705,1.057,.421],[-.520,1.077,.349],[-.229,1.086,.318],[.066,1.082,.302],[.226,1.106,.296],[.447,1.106,.296],[.705,1.061,.448]];
  for(let i=1;i<rail.length;i++){
    const a=rail[i-1],b=rail[i];
    const top=([x,y,z])=>[x,y+.013,z+.189];
    const under=([x,y,z])=>[x,y-.168,z+.019];
    const inset=([x,y,z])=>[x,y-.019,z-.001];
    dash.polygon(m.fabric,[a,b,top(b),top(a)]);dash.polygon(m.arch,[a,under(a),under(b),b]);
    dash.polygon(m.glow,[a,b,inset(b),inset(a)]);
  }
  dash.finish();
  const screens=displays(cabin,m,layout,spec);
  const bridge=chamfered(cabin,'volt-raised-console-bridge',.244,.206,.965,.035,[0,.580,-.143],m.arch);
  bridge.rotation.x=-.17;
  const controls=voltConsole(cabin,m);
  const steering=buildSteeringWheel(layout.wheel,{reduced});
  const badge=steering.getObjectByName('wheel-embossed-brand');
  if(badge)badge.removeFromParent();
  const shape=new THREE.Shape(BOLT.map(([x,y])=>new THREE.Vector2(x*.043,y*.043)));
  const emblem=new THREE.Mesh(new THREE.ShapeGeometry(shape),m.emblem);
  emblem.name='lightning-wheel-badge';emblem.rotation.y=Math.PI;emblem.position.set(0,-.006,-.035);steering.add(emblem);
  for(const node of steering.children){
    if(node.name==='round-steering-rim'){
      const position=node.geometry.attributes.position;
      for(let i=0;i<position.count;i++){
        const y=position.getY(i);if(y<-.106)position.setY(i,-.106+(y+.106)*.55);
      }
      node.geometry.computeVertexNormals();
    }
  }
  box(steering,'mint-centre-mark',[.019,.012,.018],[0,layout.wheel.width*.5-.007,-.011],m.mint);
  cabin.add(steering);cabin.userData.steering=steering;cabin.userData.eye={...layout.eye};
  const [x,y,z]=layout.wheel.position;
  link(cabin,'volt-steering-column',[x,y,z+.024],[x,y-.041,.518],.045,m.arch);
  const mirror=buildInteriorMirror({position:layout.mirrors.centre,mount:layout.mirrorMount,width:.196,height:.053,glassWidth:.181,glassHeight:.042});
  aimMirror(mirror.group,mirror.surface,'mirror_center',layout,0);
  mirror.group.userData.mirror_size=[.181,.042];
  cabin.add(mirror.group);mirrors.push({mesh:mirror.surface,region:'centre'});
  mergeMeshes(cabin,{recursive:true,exclude:[...seats,...screens,controls,steering,lod,mirror.group]});
  mergeMeshes(trim,{recursive:true});
  const driver=region(cabin,'volt-driver');
  driver.userData.native_role='driver_figure';
  const helmet=new THREE.Mesh(new THREE.IcosahedronGeometry(.085,reduced?0:1),m.arch);
  helmet.position.set(.348,1.199,-.585);driver.add(helmet);
  chamfered(driver,'volt-driver-suit',.272,.257,.159,.026,[.348,1.007,-.553],m.fabric);
  cabin.userData.driver=driver;cabin.userData.driverBody=driver;
  return {cabin,lod};
}

function aeroDisc(r,width,_style,_spokes,_color,side,detail){
  const reduced=detail==='reduced';
  const g=new THREE.Group();
  const dark=material(0x232e38,'volt-aero-disc-recess',.52,.46);
  const metal=material(0x8a979f,'volt-aero-disc-satin',.40,.56);
  const mint=material(0x94ffe8,'volt-disc-mint',.48,.24);
  const barrel=new THREE.Mesh(new THREE.LatheGeometry([[.86,-.38],[.98,-.38],[1,.36],[.976,.468],[.914,.467],[.865,.36]].map(([k,t])=>new THREE.Vector2(r*k,width*t)),reduced?28:56),dark);
  barrel.name='open-aero-rim-barrel';barrel.rotation.z=-side*Math.PI/2;g.add(barrel);
  const disc=facets(g,'five-closed-volt-aero-sectors');
  const at=(ratio,angle,d)=>[side*width*d,r*ratio*Math.cos(angle),r*ratio*Math.sin(angle)];
  for(let i=0;i<5;i++){
    const a=i*Math.PI*2/5;
    const outer=[-.285,-.11,.04,.17,.26].map(t=>at(.946,a+t,.461));
    const sector=[at(.202,a-.49,.432),...outer,at(.217,a+.20,.440)];
    disc.polygon(dark,sector);
    for(let j=0;j<sector.length;j++){
      const n=(j+1)%sector.length;
      const under=([,y,z])=>[side*width*.418,y,z];
      disc.polygon(dark,[sector[j],sector[n],under(sector[n]),under(sector[j])]);
    }
    disc.polygon(metal,[at(.24,a+.175,.454),at(.946,a+.245,.465),at(.946,a+.266,.465),at(.24,a+.207,.454)]);
  }
  const hub=new THREE.Mesh(new THREE.CylinderGeometry(r*.247,r*.272,width*.093,reduced?10:16),dark);
  hub.rotation.z=-side*Math.PI/2;hub.position.x=side*width*.439;g.add(hub);
  const outline=BOLT.map(([y,z])=>new THREE.Vector2(y,z));
  for(const tri of THREE.ShapeUtils.triangulateShape(outline,[])){
    disc.polygon(mint,tri.map(i=>[side*width*.490,outline[i].x*r*.28,outline[i].y*r*.28]));
  }
  disc.finish();
  mergeMeshes(g,{recursive:true});
  return g;
}

export function buildVoltERS(spec,common,{detail,number=1,showroom=false,authoring=false}={}){
  const reduced=detail==='reduced'||getArtMobile(),layout=getCockpitLayout(spec);
  const root=new THREE.Group(),shell=region(root,'volt-independent-electric-hatch');
  if(authoring)root.userData.preserveEditableParts=true;
  const m={
    paint:material(spec.color,'volt-mint-paint',.39,.14),
    deep:material(0x0e5f5e,'volt-deep-teal',.57,.17),
    arch:material(0x1a3039,'volt-moulded-arch',.63,.12),
    graphite:material(0x485360,'volt-graphite',.51,.22),
    black:material(0x10181d,'volt-matte-black',.75),
    fabric:material(0x292b2e,'volt-technical-fabric',.86),
    alloy:material(0x9daeb9,'volt-alloy',.38,.47),
    mint:material(0x18b9bd,'volt-mint-trim',.51),
    glow:material(0x31ddd8,'volt-mint-accent',.57),
    emblem:material(0xe2fff6,'volt-bolt-emblem',.48,.32),
    red:common.redlight,tail:common.tailEmitter,reverse:common.reverseLens,head:common.headlightEmitter,
    glass:new THREE.MeshStandardMaterial({name:'volt-neutral-tinted-glass',color:0x253449,opacity:.57,roughness:.21,
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
    clear:new THREE.MeshBasicMaterial({name:'volt-clear-windscreen',color:0x9ac7c9,opacity:.020,
      transparent:true,depthWrite:false,side:THREE.DoubleSide,forceSinglePass:true}),
  };
  for(const mat of [m.red,m.tail,m.reverse,m.head])mat.side=THREE.DoubleSide;
  m.glow.emissive.set(0x48d7bd);m.glow.emissiveIntensity=.59;
  m.fabric.emissive.set(0x101922);m.fabric.emissiveIntensity=.21;
  common.paint=m.paint;
  flankAndHood(shell,m,spec,reduced,number);
  fascias(shell,m);
  const {roof,glazing}=canopy(shell,m);
  const housings=[],mirrors=[];
  const {cabin,lod}=cockpit(shell,m,layout,reduced,mirrors,spec);
  for(const side of [-1,1]){
    const key=side>0?'left':'right',pos=layout.mirrors[key];
    link(shell,'short-volt-door-mirror-stalk',[side*.830,.893,.408],
      [pos[0]-side*.049,pos[1]-.027,pos[2]+.036],.033,m.black,.047);
    const {group,surface}=buildSideMirror({side,position:pos,material:m.paint,frameMaterial:m.black,yaw:.21});
    aimMirror(group,surface,'mirror_'+key,layout,side);
    shell.add(group);housings.push(group);mirrors.push({mesh:surface,region:key});
  }
  mergeMeshes(shell,{recursive:true,exclude:[cabin,roof,glazing,...housings]});
  const wheels=[];
  for(const front of [true,false])for(const side of [-1,1]){
    const pivot=region(root,'volt-wheel-upright');
    const x=side*spec.body.track/2,z=spec.phys.wb*(front?.5:-.5);
    const assembly=wheelAssembly({r:spec.body.wheelR,width:front?.231:.249,dir:side,rimRatio:.833,
      buildRim:aeroDisc,caliper:0x72b6a9,detail:reduced?'reduced':'full',surfaceDetail:showroom&&!reduced});
    pivot.position.set(x,spec.body.wheelR,z);pivot.add(assembly);
    pivot.userData={front,hx:x,hz:z,spin:assembly.userData.spin,discMat:assembly.userData.discMat};
    wheels.push(pivot);
  }
  return {group:root,shell,cabin,greenhouse:glazing,wheels,shellY:0,visualLOD:lod,mirrorSurfaces:mirrors,
    roofPanel:roof,exteriorMirrors:[],handlesNumberDecals:true};
}
