import * as THREE from '../../vendor/three.module.js';
import { getArtMobile, mergeMeshes, updateCockpitDisplay, wheelAssembly } from '../carart.js';
import { getCockpitLayout } from '../cockpit-layout.js';
import { box, chamfered, drawTexture, facets, link, material, region } from './mesh-parts.js';
import { buildInteriorMirror } from './interior-mirror.js';
import { buildSideMirror } from './side-mirror.js';

const END=2.28, AXLE=1.34, WHEEL=.36, CUT=.425, SILL=.158;
const {lerp}=THREE.MathUtils;
const sides=[1,-1];

// Longitudinal stations from the technical side view: centre height, painted shoulder,
// crown height, and aero extension. The black arch lips are wider than the painted skin.
const sections=[
  [2.239,.323,.776,.372,.871],[2.11,.373,.851,.458,.920],[1.93,.438,.881,.561,.948],
  [1.72,.486,.913,.720,.981],[1.51,.504,.920,.804,1.001],[1.34,.519,.920,.830,1.005],
  [1.13,.537,.911,.805,.999],[.92,.557,.877,.720,.953],[.75,.591,.834,.648,.896],
  [.61,.622,.805,.649,.851],[.32,.637,.788,.654,.825],[-.20,.662,.802,.668,.843],
  [-.58,.684,.837,.703,.874],[-.865,.698,.894,.745,.934],[-1.10,.712,.916,.799,.987],
  [-1.34,.720,.920,.820,1.004],[-1.57,.702,.915,.791,.998],[-1.80,.675,.892,.716,.968],
  [-2.05,.643,.866,.648,.927],[-2.235,.609,.826,.612,.884],
];

function mirrored(points,side){
  return side===1?points:points.map(([x,y,z])=>[-x,y,z]).reverse();
}

function panels(mesh,mat,points){
  for(const side of sides)mesh.polygon(mat,mirrored(points,side));
}

function bridge(mesh,mat,edge,inside,symmetric=false,closed=true){
  const polygon=symmetric?points=>panels(mesh,mat,points):points=>mesh.polygon(mat,points);
  const count=closed?edge.length:edge.length-1;
  for(let i=0;i<count;i++){
    const next=(i+1)%edge.length;
    polygon([edge[i],edge[next],inside[next],inside[i]]);
  }
}

function section(z){
  const i=sections.findIndex(row=>row[0]<=z);
  if(i<=0)return sections[0];
  const a=sections[i-1],b=sections[i],t=(z-a[0])/(b[0]-a[0]);
  return [z,...a.slice(1).map((value,j)=>lerp(value,b[j+1],t))];
}

function sidePaint(side,paint,number,reduced){
  const {texture}=drawTexture(reduced?512:1024,reduced?128:256,(ctx,w,h)=>{
    const x=z=>(.5-side*z/(2*END))*w,y=v=>(.84-v)/.71*h;
    const polygon=(fill,points)=>{
      ctx.fillStyle=fill;ctx.beginPath();
      points.forEach(([z,v],i)=>i?ctx.lineTo(x(z),y(v)):ctx.moveTo(x(z),y(v)));
      ctx.closePath();ctx.fill();
    };
    ctx.fillStyle='#'+paint.getHexString();ctx.fillRect(0,0,w,h);
    polygon('#d1d3c5',[[1.22,.554],[.77,.571],[-1.37,.688],[-1.83,.677],[-1.18,.608],[.75,.477],[1.37,.470]]);
    polygon('#535951',[[1.98,.317],[.90,.361],[.65,.456],[-1.52,.626],[-1.89,.558],[-1.04,.328],[.73,.229],[1.93,.225]]);
    polygon('#242a2a',[[1.90,.280],[.83,.288],[.52,.391],[-1.28,.544],[-1.65,.465],[-1.00,.286],[.77,.201],[1.90,.207]]);
    polygon('#'+paint.getHexString(),[[.54,.283],[-1.08,.382],[-1.48,.410],[-1.11,.345],[.54,.260]]);
    ctx.beginPath();
    for(const [i,[z,v]] of [[.687,.615],[.748,.548],[.643,.324],[.554,.243],[-.577,.305],[-.700,.483],[-.611,.668]].entries()){
      if(i)ctx.lineTo(x(z),y(v));else ctx.moveTo(x(z),y(v));
    }
    ctx.strokeStyle='#333934';ctx.lineWidth=1.6*w/1024;ctx.stroke();
    const text=(label,z,v,size,weight='bold')=>{
      ctx.fillStyle='#f6f7ed';ctx.textAlign='center';ctx.font=weight+' '+Math.round(size*w/1024)+'px Arial';ctx.fillText(label,x(z),y(v));
    };
    text('APEX',-.29,.348,30,'italic 900');
    if(!number)return;
    polygon('#bfc4b5',[[.526,.574],[.120,.604],[.069,.242],[.465,.213]]);
    polygon('#151918',[[.507,.560],[.137,.588],[.091,.257],[.450,.230]]);
    text(String(number),.307,.310,74,'italic 900');
    text('FACTORY SERIES',.290,.262,10);
  });
  const mat=material(0xffffff,'apex-door-livery-'+side,.43,.18);
  mat.map=texture;
  return mat;
}

function chassis(shell,mats,number,reduced){
  const frame=region(shell,'gtr-coque-and-quarter-panels');
  const bonnet=region(shell,'gtr-twin-stripe-bonnet-and-fenders');
  const body=facets(frame,'gtr-faceted-side-panels');
  const hood=facets(bonnet,'gtr-central-nose-and-shoulders');
  const paints=sides.map(side=>sidePaint(side,mats.paint.color,number,reduced));
  const stations=new Set([...sections.map(s=>s[0]),-.94,-1.99]);
  const cuts=reduced?8:12;
  for(const axle of [-AXLE,AXLE])for(let i=0;i<=cuts;i++){
    stations.add(axle+CUT*Math.cos(i*Math.PI/cuts));
  }
  const rows=[...stations].sort((a,b)=>b-a).filter((z,i,a)=>i===0||a[i-1]-z>.001).map(z=>{
    const [,y,w,crown,x]=section(z), wheel=Math.abs(Math.abs(z)-AXLE);
    const arch=wheel<CUT+.001?WHEEL+Math.sqrt(Math.max(0,CUT**2-wheel**2)):SILL;
    const liner=Math.min(arch,y-.045);
    const belt=Math.max(arch+.011,crown-.109);
    const inner=z>.60?.466:.575;
    const rise=z<-.85&&z>-2.05?.004:0;
    return {z,top:[[0,y,z],[.032,y,z],[.159,y-.005,z],[.178,y-.006,z],[.187,y-.007,z],
      [inner,y-.017,z],[w-.162,crown-.068,z],[w-.111,crown-.016,z],
      [w-.079,crown,z],[w-.049,crown-.001,z],[w,crown-.045+rise,z]],
      lip:[x,crown-.098,z],belt:[x-.008,belt,z],crease:[x-.035,lerp(arch,belt,.33),z],
      hem:[x-.073,arch,z],liner:[Math.min(w-.065,.668),liner,z]};
  });
  for(let i=1;i<rows.length;i++){
    const a=rows[i-1],b=rows[i],z=(a.z+b.z)*.5;
    const cabin=z<.61&&z>-.865;
    const engine=z<-.94&&z>-1.99;
    for(let j=1;j<a.top.length;j++){
      if((cabin&&j<=6)||(engine&&j<=5))continue;
      const stripe=j===2||j===4;
      const blackArch=j===8&&((z>.91&&z<1.92)||(z<-1.05&&z>-1.79));
      const mat=blackArch?mats.carbon:stripe?mats.ivory:mats.paint;
      panels(z>=.61?hood:body,mat,[a.top[j-1],a.top[j],b.top[j],b.top[j-1]]);
    }
    const flare=Math.abs(Math.abs(z)-AXLE)<.47;
    panels(body,flare?mats.carbon:mats.paint,[a.top.at(-1),a.lip,b.lip,b.top.at(-1)]);
    panels(body,mats.paint,[a.lip,a.belt,b.belt,b.lip]);
    for(const side of sides){
      const openIntake=a.z===-.58&&b.z===-.865;
      const upper=[a.belt,a.crease,b.crease,b.belt],lower=[a.crease,a.hem,b.hem,b.crease];
      for(const contour of openIntake?[lower]:[upper,lower]){
        const points=mirrored(contour,side);
        body.polygon(paints[side===1?0:1],points,points.map(([,y,z])=>[.5-side*z/(2*END),(y-.13)/.71]));
      }
    }
    panels(body,mats.carbon,[a.hem,a.liner,b.liner,b.hem]);
    panels(body,mats.deep,[a.liner,[.571,SILL,a.z],[.571,SILL,b.z],b.liner]);
  }
  const from=rows.find(r=>r.z===-.58),to=rows.find(r=>r.z===-.865);
  const mouth=[from.belt,from.crease,to.crease,to.belt];
  const throat=mouth.map(([x,y,z],i)=>[x-(i<2?.052:.115),lerp(y,.500,.16),lerp(z,-.779,.12)]);
  bridge(body,mats.carbon,mouth,throat,true);
  panels(body,mats.deep,throat);
  for(let i=0;i<(reduced?2:4);i++){
    const z=-.641-i*.045;
    panels(body,mats.graphite,[[.824,.638,z],[.804,.484,z-.018],[.787,.476,z-.032],[.806,.644,z-.017]]);
  }

  const under=facets(frame,'gtr-flat-floor-and-sills');
  const floor=[[-.62,.091,2.10],[.62,.091,2.10],[.666,.091,.82],[.752,.091,.72],[.770,.091,-.88],
    [.653,.091,-1.38],[.659,.104,-1.89],[-.659,.104,-1.89],[-.653,.091,-1.38],[-.770,.091,-.88],
    [-.752,.091,.72],[-.666,.091,.82]];
  const floorTop=floor.map(([x,y,z])=>[x,y+.061,z]);
  under.polygon(mats.carbon,floor.slice().reverse());
  under.polygon(mats.deep,floorTop);
  bridge(under,mats.carbon,floor,floorTop);
  panels(under,mats.carbon,[[0,.099,2.067],[.608,.103,2.067],[.568,.087,2.251],[0,.084,2.253]]);
  panels(under,mats.graphite,[[.014,.088,1.842],[.499,.088,1.842],[.568,.088,1.206],
    [.552,.088,.859],[.013,.088,.851]]);
  panels(under,mats.graphite,[[.014,.088,.793],[.561,.088,.780],[.600,.088,.527],[.590,.088,-.766],
    [.507,.088,-.901],[.014,.088,-.901]]);
  panels(under,mats.graphite,[[.014,.088,-.954],[.512,.088,-.954],[.543,.088,-1.506],
    [.518,.098,-1.775],[.014,.098,-1.775]]);
  const rocker=[[.716,.187,.790],[.853,.181,.761],[.902,.147,.414],[.923,.135,-.748],
    [.876,.168,-.931],[.758,.210,-.753],[.730,.215,.544]];
  const rockerLow=rocker.map(([x,y,z])=>[x-.015,y-.056,z]);
  panels(under,mats.graphite,rocker);
  bridge(under,mats.carbon,rocker,rockerLow,true);
  panels(under,mats.carbon,[[.79,.209,.620],[.831,.207,.289],[.876,.198,-.665],[.842,.225,-.774],[.792,.235,-.524]]);
  body.finish();hood.finish();under.finish();
  return {frame,bonnet};
}

function frontAero(shell,mats,reduced){
  const bumper=region(shell,'gtr-front-fascia-and-splitter');
  const nose=facets(bumper,'gtr-nose-splitter-and-ducts');
  const grille=[[-.586,.161,2.271],[.586,.161,2.271],[.536,.247,2.269],[.456,.317,2.274],
    [-.456,.317,2.274],[-.536,.247,2.269]];
  const grilleRear=grille.map(([x,y])=>[x*.94,lerp(y,.242,.08),2.126]);
  bridge(nose,mats.deep,grille,grilleRear);
  nose.polygon(mats.screen,grilleRear,grilleRear.map(([x,y])=>[x*2+.5,y*11]));
  const bonnetEdge=[
    [0,.323,2.239],[.032,.323,2.239],[.159,.318,2.239],[.178,.317,2.239],[.187,.316,2.239],
    [.466,.306,2.239],[.614,.304,2.239],[.665,.356,2.239],[.697,.372,2.239],
    [.727,.371,2.239],[.776,.327,2.239],[.871,.274,2.239]
  ];
  const crest=[
    [0,.317,2.274],[.032,.317,2.274],[.159,.317,2.274],[.178,.317,2.274],[.187,.317,2.274],
    grille[3],[.566,.338,2.269],[.645,.349,2.256],[.703,.351,2.246],
    [.742,.344,2.241],[.817,.332,2.231],[.879,.274,2.223]
  ];
  for(let i=1;i<bonnetEdge.length;i++){
    panels(nose,i===2||i===4?mats.ivory:mats.paint,[bonnetEdge[i-1],bonnetEdge[i],crest[i],crest[i-1]]);
  }
  const lamp=[[.525,.258,2.269],[.813,.261,2.235],[.825,.307,2.232],[.509,.311,2.275]];
  const led=[[.535,.271,2.269],[.798,.274,2.237],[.807,.296,2.235],[.528,.299,2.273]];
  bridge(nose,mats.deep,lamp,led,true);
  panels(nose,mats.head,led);
  panels(nose,mats.paint,[crest[5],crest[6],crest[7],crest[8],lamp[3]]);
  panels(nose,mats.paint,[crest[8],crest[9],crest[10],lamp[2],lamp[3]]);
  panels(nose,mats.paint,[crest[10],crest[11],lamp[1],lamp[2]]);
  panels(nose,mats.paint,[grille[3],lamp[3],lamp[0],grille[2]]);

  const vent=[[.651,.144,2.240],[.848,.145,2.218],[.863,.208,2.213],[.636,.211,2.244]];
  const well=vent.map(([x,y,z])=>[lerp(x,.755,.12),lerp(y,.181,.18),z-.087]);
  bridge(nose,mats.carbon,vent,well,true);
  panels(nose,mats.deep,well);
  panels(nose,mats.paint,[grille[2],lamp[0],lamp[1],vent[2],vent[3]]);
  panels(nose,mats.paint,[grille[1],grille[2],vent[3],vent[0],[.626,.144,2.247]]);
  panels(nose,mats.paint,[lamp[1],crest[11],[.895,.233,2.150],vent[2]]);
  panels(nose,mats.carbon,[vent[1],vent[2],[.895,.233,2.150],[.940,.138,2.076]]);
  panels(nose,mats.paint,[[.879,.274,2.223],[.871,.274,2.239],[.920,.360,2.110],[.895,.233,2.150]]);
  panels(nose,mats.carbon,[[0,.158,2.268],grille[1],[.626,.144,2.247],vent[0],vent[1],
    [.941,.136,2.076],[.946,.117,2.150],[.832,.105,2.253],[0,.108,2.280]]);
  panels(nose,mats.carbon,[[.940,.138,2.076],[.895,.233,2.150],[.920,.360,2.110],[.933,.180,2.030]]);
  const lip=[[0,.107,END],[.567,.104,END],[.828,.104,2.258],[.961,.116,2.167],[1.005,.142,1.975],
    [.950,.133,1.915],[.851,.131,2.016],[.602,.145,2.134],[0,.153,2.144]];
  const lower=lip.map(([x,y,z])=>[x,y-.045,z]);
  panels(nose,mats.graphite,lip);
  panels(nose,mats.carbon,lower.slice().reverse());
  bridge(nose,mats.carbon,lip,lower,true,false);
  panels(nose,mats.graphite,[[.546,.108,2.274],[.606,.115,2.271],[.504,.304,2.255],[.468,.308,2.257]]);
  panels(nose,mats.graphite,[[.903,.119,2.212],[.935,.127,2.183],[.952,.255,2.086],[.920,.211,2.109]]);
  if(!reduced){
    for(const x of [.686,.827]){
      link(bumper,'front-splitter-stay',[x,.116,2.224],[x-.031,.231,2.197],.009,mats.silver);
    }
    const caps=[[.899,.230,2.080],[.959,.230,1.974],[.954,.209,1.940],[.892,.205,2.059]];
    panels(nose,mats.graphite,caps);
    panels(nose,mats.carbon,caps.map(([x,y,z])=>[x,y-.018,z]).reverse());
  }
  nose.finish();
  return bumper;
}

function tailAero(shell,mats,reduced){
  const bumper=region(shell,'gtr-tail-and-six-channel-diffuser');
  const tail=facets(bumper,'gtr-tail-skin-and-aero-channels');
  const fascia=[[-.833,.426,-2.242],[.833,.426,-2.242],[.870,.506,-2.219],[.809,.590,-2.253],
    [-.809,.590,-2.253],[-.870,.506,-2.219]];
  tail.polygon(mats.carbon,fascia);
  panels(tail,mats.paint,[[0,.609,-2.235],[.826,.567,-2.235],[.809,.590,-2.254],[0,.590,-2.254]]);
  panels(tail,mats.carbon,[[.826,.567,-2.235],[.884,.514,-2.235],[.858,.298,-2.224],
    [.831,.239,-2.241],[.831,.426,-2.242],[.870,.506,-2.219]]);
  panels(tail,mats.paint,[[.856,.603,-2.065],[.878,.566,-2.129],[.884,.514,-2.235],[.826,.567,-2.235]]);
  const lamp=[[.069,.485,-2.247],[.789,.483,-2.248],[.814,.545,-2.256],[.069,.547,-2.259]];
  const red=[[.078,.511,-2.254],[.778,.510,-2.255],[.788,.529,-2.259],[.078,.531,-2.262]];
  bridge(tail,mats.red,lamp,red,true);
  panels(tail,mats.tail,red);
  const backing=[[-.809,.425,-2.121],[.809,.425,-2.121],[.800,.170,-2.175],[-.800,.170,-2.175]];
  tail.polygon(mats.deep,backing);
  panels(tail,mats.graphite,[[0,.416,-2.261],[.823,.416,-2.252],[.823,.374,-2.265],[.256,.378,-2.259],
    [.248,.436,-2.236],[0,.435,-2.236]]);
  const diffuser=[[0,.154,-END],[.842,.153,-END],[.903,.113,-2.163],[.753,.085,-1.860],[.624,.089,-1.673],[0,.086,-1.610]];
  const bottom=diffuser.map(([x,y,z])=>[x,y-.024,z]);
  panels(tail,mats.graphite,diffuser);
  panels(tail,mats.carbon,bottom.slice().reverse());
  bridge(tail,mats.carbon,diffuser,bottom,true,false);
  for(const x of (reduced?[.258,.610,.807]:[.224,.413,.617,.813])){
    const rail=[[x,.155,-2.276],[x-.028,.103,-1.748],[x-.017,.224,-1.873],[x+.005,.355,-2.180]];
    const opposite=rail.map(([x,y,z])=>[x+.024,y,z]);
    panels(tail,mats.carbon,rail);
    panels(tail,mats.carbon,opposite.slice().reverse());
    bridge(tail,mats.graphite,rail,opposite,true);
  }
  panels(tail,mats.graphite,[[.819,.156,-2.280],[.886,.121,-2.17],[.898,.342,-2.136],[.854,.383,-2.223]]);
  const flange=[[-.236,.274,-2.264],[.236,.274,-2.264],[.235,.432,-2.262],[-.235,.432,-2.262]];
  tail.polygon(mats.deep,flange.map(([x,y])=>[x,y,-2.143]));
  const count=reduced?10:16;
  for(const x of [-.106,.106]){
    const points=(r,z)=>Array.from({length:count},(_,i)=>{
      const angle=i*Math.PI*2/count;return [x+r*Math.cos(angle),.350+r*Math.sin(angle),z];
    });
    const outside=points(.068,-2.275),rim=points(.055,-2.276), bore=points(.050,-2.164);
    bridge(tail,mats.graphite,points(.069,-2.186),outside);
    bridge(tail,mats.silver,outside,rim);
    bridge(tail,mats.pipe,rim,bore);
    tail.polygon(mats.deep,bore);
  }
  tail.polygon(mats.reverse,[[-.048,.453,-2.254],[.048,.453,-2.254],[.048,.462,-2.254],[-.048,.462,-2.254]]);
  tail.finish();
  return bumper;
}

function greenhouse(shell,mats){
  const roof=region(shell,'gtr-roof-and-cabin-frame');
  const canopy=region(shell,'gtr-laminated-cockpit-glass');
  const glass=facets(canopy,'gtr-wraparound-glass');
  const panel=facets(roof,'gtr-angular-cockpit-frame');
  const windBottom=[[0,.639,.631],[.628,.633,.656]];
  const windTop=[[0,1.084,.024],[.476,1.049,-.043]];
  const rearTop=[[0,1.085,-.493],[.463,1.052,-.533]];
  const rearBottom=[[0,.706,-.946],[.566,.702,-.940]];
  panels(glass,mats.glass,[windBottom[0],windBottom[1],windTop[1],windTop[0]]);
  panels(glass,mats.glass,[rearTop[0],rearTop[1],rearBottom[1],rearBottom[0]]);
  const frontSide=[[.648,.653,.603],[.492,1.033,-.071],[.508,1.048,-.403],[.693,.682,-.447]];
  const rearSide=[[.695,.681,-.474],[.511,1.046,-.433],[.468,1.033,-.554],[.622,.707,-.851]];
  panels(glass,mats.glass,frontSide);
  panels(glass,mats.glass,rearSide);
  const canopyRows=[
    [[0,1.105,.039],[.252,1.101,.023],[.465,1.080,-.015],[.504,1.061,-.062]],
    [[0,1.120,-.249],[.252,1.115,-.249],[.480,1.092,-.248],[.525,1.069,-.247]],
    [[0,1.104,-.498],[.252,1.101,-.510],[.468,1.078,-.540],[.502,1.057,-.559]],
  ];
  for(let i=1;i<canopyRows.length;i++){
    const a=canopyRows[i-1],b=canopyRows[i];
    for(let j=1;j<a.length;j++){
      panels(panel,j===1?mats.carbon:mats.paint,[a[j-1],a[j],b[j],b[j-1]]);
      const ceiling=([x,y,z])=>[x,y-.029,z];
      panels(panel,mats.fabric,[ceiling(a[j-1]),ceiling(b[j-1]),ceiling(b[j]),ceiling(a[j])]);
    }
  }
  panels(panel,mats.carbon,[windTop[0],windTop[1],canopyRows[0][2],canopyRows[0][0]]);
  panels(panel,mats.carbon,[rearTop[0],rearTop[1],canopyRows[2][2],canopyRows[2][0]]);
  panels(panel,mats.carbon,[[.628,.633,.656],[.673,.654,.630],[.504,1.061,-.062],[.476,1.049,-.043]]);
  panels(panel,mats.graphite,[[.628,.633,.656],[.476,1.049,-.043],[.456,1.039,-.050],[.605,.622,.647]]);
  panels(panel,mats.carbon,[[.695,.681,-.474],[.693,.682,-.447],[.508,1.048,-.403],[.511,1.046,-.433]]);
  panels(panel,mats.carbon,[[.472,1.063,-.541],[.502,1.057,-.559],[.667,.718,-.869],[.622,.707,-.851],[.566,.702,-.940]]);
  panels(panel,mats.carbon,[[.622,.707,-.851],[.695,.681,-.474],[.699,.660,-.471],[.675,.689,-.856]]);
  panels(panel,mats.carbon,[[.648,.653,.603],[.693,.682,-.447],[.700,.656,-.447],[.665,.634,.619]]);
  panels(panel,mats.carbon,[[0,.639,.631],[.628,.633,.656],[.669,.641,.615],[0,.634,.607]]);
  panels(panel,mats.carbon,[[0,.706,-.946],[.566,.702,-.940],[.623,.701,-.908],[0,.690,-.895]]);
  glass.finish();panel.finish();
  canopy.userData.exteriorCanopy=canopy.children[0];
  canopy.userData.frontGlass=canopy.children[0];
  return {roof,canopy};
}

function powerUnit(shell,mats,reduced){
  const bay=region(shell,'gtr-twin-turbo-v8-power-unit');
  const cover=region(shell,'gtr-engine-inspection-cover');
  const surfaces=facets(bay,'gtr-insulated-engine-bay');
  const outline=[[0,.701,-.94],[.575,.681,-.94],[.575,.699,-1.34],[.575,.631,-1.99],[0,.648,-1.99]];
  const inner=[[0,.675,-.969],[.491,.674,-1.012],[.493,.698,-1.34],[.426,.641,-1.872],[0,.640,-1.909]];
  bridge(surfaces,mats.carbon,outline,inner,true,false);
  const lower=inner.map(([x,y,z])=>[x*.93,y-.278,z]);
  bridge(surfaces,mats.deep,inner,lower,true,false);
  panels(surfaces,mats.deep,lower);
  surfaces.finish();
  const lid=facets(cover,'gtr-tinted-engine-cover');
  const hinge=inner[0],tail=inner.at(-1);
  const rails=[[0,.032,mats.paint],[.032,.159,mats.ivory],[.159,.178,mats.paint],[.178,.187,mats.ivory],[.187,.211,mats.paint]];
  const frontAt=x=>[x,hinge[1]+.002,lerp(hinge[2],inner[1][2],x/.491)];
  const rearAt=x=>[x,tail[1]+.002,lerp(tail[2],inner[3][2],x/.426)];
  for(const [x0,x1,mat] of rails)panels(lid,mat,[frontAt(x0),frontAt(x1),rearAt(x1),rearAt(x0)]);
  panels(lid,mats.engineGlass,[frontAt(.211),inner[1],inner[2],inner[3],rearAt(.211)]);
  lid.finish();
  const block=chamfered(bay,'v8-aluminium-block',.728,.187,.679,.033,[0,.442,-1.387],mats.pipe);
  block.rotation.x=.024;
  const plenum=chamfered(bay,'gt-r-plenum-cover',.319,.083,.565,.029,[0,.595,-1.367],mats.carbon);
  plenum.rotation.x=.025;
  for(const side of sides){
    const x=.220*side;
    const head=chamfered(bay,'angled-four-cylinder-head',.147,.128,.496,.024,[x,.546,-1.355],mats.graphite);
    head.rotation.z=side*-.30;
    const cap=chamfered(bay,'valve-cover',.125,.034,.448,.020,[x,.612,-1.356],mats.silver);
    cap.rotation.z=side*-.30;
    const turbo=new THREE.Mesh(new THREE.CylinderGeometry(.086,.071,.106,reduced?9:15),mats.pipe);
    turbo.rotation.z=Math.PI/2;turbo.position.set(side*.385,.496,-1.565);bay.add(turbo);
    link(bay,'boost-pipe',[side*.383,.508,-1.563],[side*.398,.545,-1.258],.076,mats.graphite);
    link(bay,'charge-pipe-bend',[side*.398,.545,-1.258],[side*.277,.558,-1.093],.078,mats.graphite);
    link(bay,'turbo-to-rear-exhaust',[side*.385,.476,-1.620],[side*.186,.438,-1.864],.056,mats.pipe);
    if(!reduced){
      for(const z of [-1.345,-1.444,-1.524]){
        const clamp=chamfered(bay,'charge-pipe-alloy-coupler',.094,.088,.020,.014,[side*.393,.536,z],mats.silver);
        clamp.rotation.x=-.13;
      }
      for(let i=0;i<4;i++){
        chamfered(bay,'valve-cover-cooling-fin',.087,.014,.017,.003,[x,.636,-1.193-i*.102],mats.graphite);
      }
    }
  }
  const badge=wordMark('GT-R',192,48,'#e5e7dd');
  const label=new THREE.Mesh(new THREE.PlaneGeometry(.190,.048),badge);
  label.name='gt-r-engine-plenum-lettering';label.rotation.x=-Math.PI/2;label.rotateZ(Math.PI);label.position.set(0,.639,-1.37);bay.add(label);
  return {bay,cover};
}

function rearFoil(shell,mats){
  const wing=region(shell,'gtr-setup-controlled-wing');
  wing.position.set(0,1.063,-1.968);
  const aero=facets(wing,'gtr-airfoil');
  const profile=(x,z)=>[
    [x,.011,z+.131],[x,.030,z+.071],[x,.024,z-.034],[x,.013,z-.182],
    [x,-.006,z-.185],[x,-.019,z+.033],[x,-.010,z+.110]
  ];
  const centre=profile(0,0), shoulder=profile(.64,0),tip=profile(.960,.022);
  bridge(aero,mats.carbon,centre,shoulder,true);
  bridge(aero,mats.carbon,shoulder,tip,true);
  const tipCap=[[.963,-.016,.168],[.963,.040,.142],[.963,.033,-.162],[.963,-.055,-.166],[.963,-.045,.063]];
  const outside=tipCap.map(([x,y,z])=>[x+.028,y,z]);
  panels(aero,mats.carbon,tipCap.slice().reverse());
  panels(aero,mats.graphite,outside);
  bridge(aero,mats.carbon,tipCap,outside,true);
  panels(aero,mats.paint,[[.993,.028,.143],[.993,.022,-.142],[.993,.008,-.149],[.993,.013,.151]]);
  aero.finish();
  const supports=facets(shell,'gtr-twin-wing-pylons');
  const upright=[[.570,.654,-1.800],[.561,.671,-1.693],[.668,1.080,-1.911],[.702,1.072,-1.985],[.643,.791,-1.865]];
  const outsidePylon=upright.map(([x,y,z])=>[x+.047,y,z]);
  panels(supports,mats.graphite,upright);
  panels(supports,mats.carbon,outsidePylon.slice().reverse());
  bridge(supports,mats.carbon,upright,outsidePylon,true);
  supports.finish();
  for(const side of sides){
    chamfered(shell,'wing-reinforced-mount',.113,.037,.198,.019,[side*.603,.675,-1.757],mats.graphite);
    if(shell.userData.preserveEditableParts) {
      for(const offset of [-.066,.066]) {
        const collar=new THREE.Mesh(new THREE.CylinderGeometry(.020,.024,.007,16),mats.titanium || mats.silver);
        collar.name='pylon-load-spreader';collar.position.set(side*.603,.695,-1.757+offset);shell.add(collar);
        const nut=new THREE.Mesh(new THREE.CylinderGeometry(.011,.011,.010,6),mats.graphite);
        nut.name='pylon-locknut';nut.position.copy(collar.position);nut.position.y+=.007;shell.add(nut);
      }
    }
    link(shell,'wing-lateral-reinforcement',[side*.622,.707,-1.766],[side*.698,.929,-1.883],.021,mats.graphite);
  }
  mergeMeshes(wing,{recursive:true});
  return wing;
}

function wordMark(label,width,height,color){
  const {texture}=drawTexture(width,height,(ctx,w,h)=>{
    ctx.fillStyle=color;ctx.textAlign='center';ctx.font='italic 900 '+Math.floor(h*.72)+'px Arial';
    ctx.fillText(label,w*.5,h*.78);
  });
  return new THREE.MeshBasicMaterial({map:texture,transparent:true,depthWrite:false,toneMapped:false});
}

function steeringWheel(layout,mats,reduced){
  const steering=new THREE.Group();
  steering.name='gtr-flat-bottom-race-wheel';
  steering.position.fromArray(layout.position);steering.rotation.x=layout.rake;
  const hub=facets(steering,'gtr-wheel-rim');
  const outer=[[-.100,.115],[-.047,.154],[.047,.154],[.100,.115],[.151,.042],[.152,-.061],[.110,-.128],
    [.070,-.150],[-.070,-.150],[-.110,-.128],[-.152,-.061],[-.151,.042]];
  const lip=(loop,depth)=>loop.map(([x,y])=>[x,y,depth]);
  const inner=outer.map(([x,y])=>[x*.80,y*.82]);
  bridge(hub,mats.fabric,lip(outer,-.012),lip(inner,-.012));
  bridge(hub,mats.graphite,lip(outer,-.012),lip(outer,.015));
  bridge(hub,mats.carbon,lip(inner,.015),lip(inner,-.012));
  bridge(hub,mats.carbon,lip(inner,.015),lip(outer,.015));
  const spoke=[[.039,.005,-.009],[.132,.023,-.009],[.128,-.023,-.014],[.043,-.027,-.015]];
  panels(hub,mats.graphite,spoke);
  hub.polygon(mats.harness,[[-.040,-.124,-.018],[.040,-.124,-.018],[.040,-.140,-.018],[-.040,-.140,-.018]]);
  panels(hub,mats.harness,[[.031,-.032,-.018],[.050,-.032,-.018],[.040,-.125,-.018],[.025,-.125,-.018]]);
  hub.finish();
  chamfered(steering,'gtr-wheel-boss',.113,.079,.029,.021,[0,-.007,-.022],mats.carbon);
  box(steering,'gtr-wheel-centre-mark',[.015,.016,.013],[0,.146,-.013],mats.harness);
  if(!reduced){
    for(const side of sides)for(const y of [-.008,-.024]){
      box(steering,'steering-wheel-control',[.012,.010,.008],[side*.089,y,-.015],mats.deep);
    }
  }
  const emblem=new THREE.Mesh(new THREE.PlaneGeometry(.065,.018),wordMark('APEX',128,32,'#ecefe2'));
  emblem.rotation.y=Math.PI;emblem.position.set(0,-.004,-.037);steering.add(emblem);
  mergeMeshes(steering,{recursive:true});
  return steering;
}

function racingCabin(shell,mats,layout,reduced,mirrors){
  const cabin=region(shell,'gtr-racing-cockpit-2plus0');
  const lod=new THREE.LOD(),detail=new THREE.Group();
  lod.addLevel(detail,0);lod.addLevel(new THREE.Group(),20,.12);cabin.add(lod);
  box(cabin,'sealed-gtr-cabin-floor',[1.330,.061,1.542],[0,.190,-.125],mats.deep);
  box(cabin,'sealed-gtr-engine-firewall',[1.291,.538,.084],[0,.444,-.863],mats.carbon);
  box(cabin,'sealed-gtr-front-footwell',[1.274,.402,.074],[0,.395,.604],mats.carbon);
  chamfered(cabin,'rear-bulkhead-crossmember',1.238,.065,.132,.021,[0,.724,-.809],mats.graphite);
  const liners=facets(cabin,'gtr-formed-door-cards');
  panels(liners,mats.fabric,[[.624,.216,.636],[.645,.624,.618],[.718,.671,-.704],[.651,.218,-.876]]);
  panels(liners,mats.graphite,[[.645,.569,.540],[.683,.594,-.631],[.628,.426,-.547],[.586,.397,.457]]);
  panels(liners,mats.harness,[[.631,.540,.458],[.667,.566,-.510],[.650,.543,-.490],[.616,.520,.433]]);
  liners.finish();
  for(const side of sides){
    link(cabin,'door-pull-strap',[side*.622,.565,.213],[side*.650,.580,-.019],.021,mats.harness,.012);
    link(cabin,'roll-cage-main-hoop',[side*.631,.239,-.775],[side*.444,1.038,-.552],.033,mats.graphite,.038);
    link(cabin,'roll-cage-rear-diagonal',[side*.445,1.030,-.556],[side*.635,.645,-.820],.026,mats.carbon);
  }
  link(cabin,'roll-cage-harness-bar',[-.605,.755,-.791],[.605,.755,-.791],.035,mats.graphite);

  const seats=[];
  for(const side of sides){
    const seat=region(cabin,'gtr-carbon-bucket-'+side),x=.308*side;
    seats.push(seat);
    const back=chamfered(seat,'bucket-laminated-back',.386,.495,.093,.043,[x,.540,-.602],mats.fabric);
    back.rotation.x=.24;
    chamfered(seat,'seat-cushion',.389,.100,.451,.027,[x,.290,-.337],mats.fabric);
    chamfered(seat,'head-restraint',.231,.179,.106,.029,[x,.832,-.667],mats.carbon);
    for(const offset of [-.162,.162]){
      link(seat,'shaped-hip-support',[x+offset,.363,-.118],[x+offset*1.13,.442,-.534],.062,mats.graphite,.060);
      link(seat,'restrained-shoulder-support',[x+offset,.461,-.502],[x+offset*.98,.736,-.602],.064,mats.carbon,.060);
      link(seat,'yellow-shoulder-harness',[x+offset*.43,.399,-.580],[x+offset*.51,.765,-.492],.027,mats.harness,.010);
      if(!reduced){
        link(detail,'yellow-lap-belt',[x+offset,.398,-.423],[x+offset*.16,.350,-.317],.024,mats.harness,.010);
        chamfered(detail,'harness-adjuster',.037,.046,.012,.006,[x+offset*.48,.598,-.524],mats.silver);
      }
    }
    chamfered(seat,'harness-latch',.060,.022,.051,.008,[x,.359,-.327],mats.silver);
    mergeMeshes(seat,{recursive:true});
  }
  const dash=facets(cabin,'gtr-layered-dash');
  const rail=[[-.618,.710,.584],[-.468,.748,.504],[-.242,.733,.454],[-.075,.754,.449],
    [.063,.759,.439],[.447,.758,.465],[.600,.705,.570]];
  for(let i=1;i<rail.length;i++){
    const a=rail[i-1],b=rail[i];
    const forward=([x,y,z])=>[x,y-.039,z+.150], below=([x,y,z])=>[x,y-.121,z+.038];
    dash.polygon(mats.graphite,[a,b,forward(b),forward(a)]);
    dash.polygon(mats.carbon,[a,below(a),below(b),b]);
  }
  dash.finish();
  for(const side of sides){
    const x=side*.518;
    chamfered(cabin,'outboard-dash-air-vent',.112,.050,.032,.007,[x,.704,.515],mats.deep);
    for(const y of [.694,.706,.718]){
      box(detail,'dash-vent-vane',[.084,.004,.009],[x,y,.496],mats.graphite);
    }
  }
  const addDisplay=(name,width,height,position,draw)=>{
    const data=drawTexture(384,96,draw);
    const screen=new THREE.Mesh(new THREE.PlaneGeometry(width,height),new THREE.MeshBasicMaterial({map:data.texture,toneMapped:false}));
    screen.name=name;screen.rotation.y=Math.PI;screen.position.fromArray(position);cabin.add(screen);
    return {...data,accent:'#e6ef60',label:'APEX GT-R  /  TRACK',lastUpdate:-Infinity};
  };
  chamfered(cabin,'gtr-instrument-pod-base',.306,.108,.167,.027,[.308,.798,.425],mats.graphite);
  chamfered(cabin,'gtr-integrated-binnacle',.321,.097,.143,.021,layout.cluster.binnacle,mats.carbon);
  const cluster=addDisplay('cockpit-instrument-display',.275,.069,layout.cluster.position,()=>{});
  cabin.userData.cockpitDisplay=cluster;
  chamfered(cabin,'gtr-center-console-bezel',.225,.098,.065,.014,[-.084,.754,.461],mats.carbon);
  const secondary=addDisplay('gtr-telemetry-display',.196,.076,[-.084,.755,.426],()=>{});
  cluster.updateExtra=car=>{
    const throttle=Math.round((car.throttle??0)*20)*5;
    const brake=Math.round((car.brake??0)*20)*5;
    const warning=car.overRev?'SHIFT':car.offTrack>.1?'LIMITS':'TRACK';
    const key=[throttle,brake,warning].join('/');
    if(secondary.key===key)return;
    secondary.key=key;
    const {context:c,canvas,texture}=secondary;
    c.fillStyle='#121815';c.fillRect(0,0,canvas.width,canvas.height);
    c.fillStyle=warning==='TRACK'?'#e3eaaa':'#ff9b59';c.font='bold 23px Arial';c.fillText(warning,14,26);
    c.fillStyle='#d6e4d0';c.font='bold 19px Arial';c.fillText('THROTTLE '+throttle+'%    BRAKE '+brake+'%',14,57);
    c.fillStyle='#a7c162';c.fillRect(14,73,throttle*1.56,7);
    c.fillStyle='#b85c46';c.fillRect(202,73,brake*1.62,7);
    texture.needsUpdate=true;
  };
  updateCockpitDisplay(cluster,{speed:0,gear:1,revFrac:780/8200});
  chamfered(cabin,'angled-transmission-tunnel',.214,.248,1.014,.028,[0,.341,-.044],mats.carbon);
  chamfered(cabin,'selector-gate',.112,.038,.150,.010,[0,.482,.120],mats.silver);
  link(cabin,'sequential-gear-selector',[0,.497,.119],[0,.594,.105],.027,mats.graphite);
  chamfered(cabin,'sequential-gear-grip',.055,.044,.050,.014,[0,.597,.104],mats.graphite);
  for(let i=0;i<3;i++){
    const x=-.146+i*.052;
    chamfered(detail,'console-switch',.033,.024,.017,.005,[x,.661,.441],i===0?mats.harness:mats.silver);
  }
  for(const [i,x] of [.233,.319,.409].entries()){
    link(detail,'pedal-hinge',[x,.419,.575],[x,.298,.517],.014,mats.carbon);
    chamfered(detail,'alloy-pedal',i===2?.040:.052,.068,.016,.006,[x,.300,.509],mats.silver);
  }
  const steering=steeringWheel(layout.wheel,mats,reduced);
  cabin.add(steering);cabin.userData.steering=steering;cabin.userData.eye={...layout.eye};
  const [wx,wy,wz]=layout.wheel.position;
  link(cabin,'steering-shaft',[wx,wy,wz+.019],[wx,wy-.055,.479],.049,mats.carbon);
  const interiorMirror=buildInteriorMirror({position:layout.mirrors.centre,mount:layout.mirrorMount,
    width:.199,height:.050,glassWidth:.181,glassHeight:.039});
  cabin.add(interiorMirror.group);
  mirrors.push({mesh:interiorMirror.surface,region:'centre'});
  mergeMeshes(detail,{recursive:true});
  mergeMeshes(cabin,{recursive:true,exclude:[steering,lod,...seats,interiorMirror.group,cabin.getObjectByName('cockpit-instrument-display')]});
  const driver=region(cabin,'gtr-helmet-and-racing-suit');
  const helmet=new THREE.Mesh(new THREE.IcosahedronGeometry(.087,reduced?0:1),mats.graphite);
  helmet.position.set(.308,.988,-.442);driver.add(helmet);
  chamfered(driver,'tinted-helmet-visor',.134,.047,.023,.008,[.308,1.002,-.362],mats.deep);
  chamfered(driver,'driver-suit',.260,.255,.165,.034,[.308,.772,-.468],mats.fabric);
  link(driver,'neck-restraint',[.308,.875,-.449],[.308,.923,-.445],.090,mats.deep);
  cabin.userData.driver=driver;cabin.userData.driverBody=driver;
  return {cabin,lod};
}

function forgedRim(radius,width,side,level,mats){
  const group=new THREE.Group();
  const mesh=facets(group,'gtr-tapered-five-spoke-wheel');
  const point=(r,a,x)=>[side*x*width,r*radius*Math.cos(a),r*radius*Math.sin(a)];
  const slices=level==='full'?32:16;
  for(let i=0;i<slices;i++){
    const a=i*2*Math.PI/slices,b=(i+1)*2*Math.PI/slices;
    mesh.polygon(mats.silver,[point(.937,a,.395),point(.937,b,.395),point(1,b,.381),point(1,a,.381)]);
    mesh.polygon(mats.graphite,[point(.881,a,.278),point(.881,b,.278),point(.937,b,.395),point(.937,a,.395)]);
    mesh.polygon(mats.carbon,[point(1,a,.381),point(1,b,.381),point(1,b,-.430),point(1,a,-.430)]);
  }
  for(let i=0;i<5;i++){
    const angle=i*2*Math.PI/5;
    const face=[
      point(.223,angle-.270,.255),point(.682,angle-.243,.337),point(.945,angle-.185,.383),
      point(.954,angle+.200,.384),point(.771,angle+.197,.319),point(.223,angle+.229,.257)
    ];
    const ridge=[
      point(.244,angle-.088,.301),point(.932,angle-.075,.398),
      point(.934,angle+.103,.397),point(.241,angle+.092,.306)
    ];
    bridge(mesh,mats.graphite,face,face.map(([x,y,z])=>[x-side*.018,y,z]));
    mesh.polygon(mats.silver,[face[0],face[1],face[2],ridge[1],ridge[0]]);
    mesh.polygon(mats.silver,ridge);
    mesh.polygon(mats.silver,[ridge[3],ridge[2],face[3],face[4],face[5]]);
    mesh.polygon(mats.silver,[face[2],face[3],ridge[2],ridge[1]]);
    if(level==='full'){
      const lug=new THREE.Mesh(new THREE.CylinderGeometry(.008,.009,.010,6),mats.deep);
      lug.rotation.z=Math.PI/2;lug.position.fromArray(point(.189,angle+.58,.406));group.add(lug);
    }
  }
  const base=new THREE.Mesh(new THREE.CylinderGeometry(radius*.275,radius*.285,width*.128,14),mats.graphite);
  base.rotation.z=Math.PI/2;base.position.x=width*.308*side;group.add(base);
  const nut=new THREE.Mesh(new THREE.CylinderGeometry(radius*.099,radius*.129,width*.061,10),mats.harness);
  nut.rotation.z=Math.PI/2;nut.position.x=width*.385*side;group.add(nut);
  mesh.finish();mergeMeshes(group,{recursive:true});
  return group;
}

function fixedCaliper(radius,width,side,mats){
  const part=new THREE.Group();
  part.name='gtr-fixed-red-caliper';
  const body=facets(part,'gtr-cast-red-brake-caliper');
  const point=(r,a,depth)=>[side*depth*width,r*radius*Math.cos(a),r*radius*Math.sin(a)];
  const angles=[.61,.80,1.04,1.32,1.53];
  for(let i=1;i<angles.length;i++){
    const a=angles[i-1],b=angles[i];
    const face=[point(.55,a,.205),point(.680,a,.205),point(.680,b,.205),point(.55,b,.205)];
    const back=face.map(([x,y,z])=>[x-side*.060,y,z]);
    body.polygon(mats.brake,face);
    bridge(body,mats.brake,face,back);
  }
  body.finish();
  return part;
}

function farSilhouette(){
  const positions=[],colors=[];
  function shape(points,shade){
    for(let i=1;i<points.length-1;i++){
      for(const j of [0,i,i+1]){
        positions.push(...points[j]);
        colors.push(shade,shade,shade);
      }
    }
  }
  const rows=[
    [2.263,.321,.858,.314],[1.93,.438,.948,.561],[1.34,.519,1.005,.830],[.90,.558,.950,.712],
    [.59,.626,.844,.650],[-.73,.691,.892,.718],[-1.34,.720,1.004,.820],[-1.79,.676,.970,.718],[-2.26,.609,.877,.582]
  ].map(([z,y,x,c])=>[[0,y,z],[.20,y-.006,z],[x-.148,c,z],[x,c-.092,z],[x-.059,.160,z]]);
  for(const side of sides){
    const face=(points,shade)=>shape(mirrored(points,side),shade);
    for(let i=1;i<rows.length;i++)for(let j=1;j<rows[i].length;j++){
      const a=rows[i-1],b=rows[i];
      face([a[j-1],a[j],b[j],b[j-1]],j===4?.47:j===3?.84:1);
    }
    for(const row of [rows[0],rows.at(-1)])face([...row,[0,.160,row[0][2]]],.25);
    face([[0,.620,.626],[.650,.630,.647],[.481,1.062,-.031],[0,1.105,.028]],.11);
    face([[.650,.630,.647],[.481,1.062,-.031],[.476,1.075,-.501],[.674,.694,-.859]],.16);
    face([[0,1.105,.028],[.481,1.062,-.031],[.476,1.075,-.501],[0,1.119,-.489]],.47);
    face([[0,1.119,-.489],[.476,1.075,-.501],[.674,.694,-.859],[0,.709,-.944]],.20);
    face([[.554,.660,-1.702],[.616,.657,-1.798],[.736,1.056,-1.977],[.678,1.082,-1.909]],.18);
    face([[0,1.090,-1.845],[.969,1.074,-1.826],[.969,1.072,-2.133],[0,1.071,-2.150]],.17);
    face([[.985,1.106,-1.832],[.985,1.095,-2.139],[.985,1.020,-2.139],[.985,1.027,-1.821]],.14);
    face([[0,.101,END],[.961,.107,2.15],[.884,.118,1.971],[0,.119,2.064]],.14);
  }
  const g=new THREE.BufferGeometry();
  g.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));
  g.setAttribute('color',new THREE.Float32BufferAttribute(colors,3));g.computeVertexNormals();
  g.userData.proxyLamps={head:.304,tail:.521};
  return g;
}

// Merge identical attribute tuples within each authored opaque buffer. Retain all hard
// edges and mapped UV seams, while reusing the vertices of the two triangles in a panel.
function compactAuthoredBuffers(group,mats){
  const authored=new Set(Object.values(mats));
  group.traverse(node=>{
    const mesh=node.geometry;
    if(!node.isMesh||!authored.has(node.material)||node.material.transparent)return;
    const {position,normal,uv}=mesh.attributes;
    if(!normal||position.count<20)return;
    const attributes=Object.entries(mesh.attributes);
    const keyAttributes=node.material.map&&uv?[position,normal,uv]:[position,normal];
    const map=new Map(), remap=new Uint16Array(position.count), sources=[];
    for(let i=0;i<position.count;i++){
      let key='';
      for(const attr of keyAttributes){
        const offset=i*attr.itemSize;
        for(let j=0;j<attr.itemSize;j++)key+=Math.round(attr.array[offset+j]*100000)+'/';
      }
      let index=map.get(key);
      if(index===undefined){index=sources.length;map.set(key,index);sources.push(i);}
      remap[i]=index;
    }
    if(sources.length===position.count)return;
    const old=mesh.index;
    const indices=new Uint16Array(old?.count??position.count);
    for(let i=0;i<indices.length;i++)indices[i]=remap[old?old.getX(i):i];
    for(const [name,attr] of attributes){
      const size=attr.itemSize,array=new attr.array.constructor(sources.length*size);
      for(let i=0;i<sources.length;i++){
        const offset=sources[i]*size;
        for(let j=0;j<size;j++)array[i*size+j]=attr.array[offset+j];
      }
      mesh.setAttribute(name,new THREE.BufferAttribute(array,size,attr.normalized));
    }
    mesh.setIndex(new THREE.BufferAttribute(indices,1));
  });
}

export function buildApexGTR(spec,common,{detail,showroom=false,authoring=false,number=1}={}){
  const reduced=detail==='reduced'||getArtMobile();
  const layout=getCockpitLayout(spec), group=new THREE.Group();
  const shell=region(group,'gtr-independent-aero-track-special');
  if(authoring) shell.userData.preserveEditableParts=true;
  const screenMap=drawTexture(96,48,(ctx,w,h)=>{
    ctx.fillStyle='#0c1012';ctx.fillRect(0,0,w,h);
    ctx.strokeStyle='#434a49';ctx.lineWidth=1.25;ctx.beginPath();
    for(let x=-h;x<w+h;x+=6){
      ctx.moveTo(x,0);ctx.lineTo(x+h,h);ctx.moveTo(x,h);ctx.lineTo(x+h,0);
    }
    ctx.stroke();
  }).texture;
  screenMap.wrapS=screenMap.wrapT=THREE.RepeatWrapping;
  const tint=(name,color,opacity)=>new THREE.MeshStandardMaterial({
    name,color,opacity,transparent:true,depthWrite:false,forceSinglePass:true,roughness:.24,side:THREE.DoubleSide,
  });
  const mats={
    paint:material(spec.color,'gtr-factory-lime-paint',.39,.14),
    ivory:material(0xf0f1dd,'gtr-off-white-twin-stripe',.45,.08),
    carbon:material(0x212729,'gtr-satin-carbon',.55,.14),
    graphite:material(0x444e51,'gtr-machined-graphite',.54,.18),
    deep:material(0x101618,'gtr-duct-interior',.87),
    fabric:material(0x363b41,'gtr-grip-fabric',.83),
    silver:material(0xb5bec9,'gtr-satin-aluminium',.38,.49),
    pipe:material(0x687178,'gtr-titanium',.50,.48),
    brake:material(0xc83226,'gtr-red-brake-casting',.44,.20),
    harness:material(0xdbe247,'gtr-yellow-safety-webbing',.63,.05),
    screen:material(0xffffff,'gtr-recessed-metal-screen',.72),
    glass:tint('gtr-laminated-smoke',0x405365,.34),
    engineGlass:tint('gtr-engine-inspection-window',0x37454f,.30),
    head:common.headlightEmitter,tail:common.tailEmitter,red:common.redlight,reverse:common.reverseLens,
  };
  mats.screen.map=screenMap;
  for(const lamp of [mats.head,mats.tail,mats.red,mats.reverse])lamp.side=THREE.DoubleSide;
  common.paint=mats.paint;
  const {frame,bonnet}=chassis(shell,mats,number,reduced);
  const front=frontAero(shell,mats,reduced),rear=tailAero(shell,mats,reduced);
  const {roof,canopy}=greenhouse(shell,mats);
  const {bay,cover}=powerUnit(shell,mats,reduced);
  const wing=rearFoil(shell,mats);
  const mirrors=[],cases=[];
  const {cabin,lod}=racingCabin(shell,mats,layout,reduced,mirrors);
  for(const side of sides){
    const key=side===1?'left':'right',position=layout.mirrors[key];
    link(shell,'swept-mirror-pylon',[side*.697,.652,.558],
      [position[0]-side*.040,position[1]-.022,position[2]+.033],.030,mats.carbon,.044);
    const {group:mirror,surface}=buildSideMirror({side,position,material:mats.graphite,frameMaterial:mats.deep,yaw:.22});
    shell.add(mirror);cases.push(mirror);mirrors.push({mesh:surface,region:key});
  }
  for(const part of [frame,bonnet,front,rear,bay])mergeMeshes(part,{recursive:true});
  mergeMeshes(shell,{recursive:true,exclude:[frame,bonnet,front,rear,bay,cover,roof,canopy,wing,cabin,...cases]});
  const wheels=[];
  for(const isFront of [true,false])for(const side of sides){
    const pivot=region(group,'gtr-wheel-and-upright');
    const x=side*spec.body.track*.5,z=(isFront?1:-1)*spec.phys.wb*.5;
    const assembly=wheelAssembly({r:spec.body.wheelR,width:isFront?.232:.250,dir:side,
      discColor:0x989fa9,detail:reduced?'reduced':'full',surfaceDetail:false,rimRatio:.804,
      radialSegments:reduced?30:showroom?64:46,buildCaliper:(r,w,dir)=>fixedCaliper(r,w,dir,mats),
      buildRim:(r,w,_style,_count,_accent,dir,level)=>forgedRim(r,w,dir,level,mats)});
    pivot.position.set(x,spec.body.wheelR,z);pivot.add(assembly);
    pivot.userData={front:isFront,hx:x,hz:z,spin:assembly.userData.spin,discMat:assembly.userData.discMat};
    wheels.push(pivot);
  }
  compactAuthoredBuffers(group,mats);
  return {group,shell,cabin,greenhouse:canopy,wheels,shellY:0,visualLOD:lod,mirrorSurfaces:mirrors,
    roofPanel:roof,activeWing:wing,farSilhouette,exteriorMirrors:[],handlesNumberDecals:true};
}
