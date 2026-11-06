import * as THREE from '../../../vendor/three.module.js';

function roundedPad(w,h,r) {
  const s=new THREE.Shape(),x=w/2,y=h/2;
  s.moveTo(-x+r,-y);s.lineTo(x-r,-y);s.quadraticCurveTo(x,-y,x,-y+r);
  s.lineTo(x,y-r);s.quadraticCurveTo(x,y,x-r,y);s.lineTo(-x+r,y);
  s.quadraticCurveTo(-x,y,-x,y-r);s.lineTo(-x,-y+r);s.quadraticCurveTo(-x,-y,-x+r,-y);
  return s;
}

/** A car-sized round three-spoke wheel, with an airbag pad rather than a screen on its hub. */
export function buildSteeringWheel(layout,{reduced=false,badge='apex'}={}) {
  const group=new THREE.Group();group.name='road-car-steering-wheel';
  group.position.fromArray(layout.position);group.rotation.x=layout.rake;
  const rubber=new THREE.MeshStandardMaterial({color:0x20252c,roughness:.87});
  const padMaterial=new THREE.MeshStandardMaterial({color:0x2b3139,roughness:.78});
  const metal=new THREE.MeshStandardMaterial({color:0x727d89,roughness:.48,metalness:.24});
  const buttonMaterial=new THREE.MeshStandardMaterial({color:0x151a20,roughness:.75});
  const rim=new THREE.Mesh(new THREE.TorusGeometry(layout.width/2-layout.rimThickness,layout.rimThickness,reduced?8:10,reduced?40:64),rubber);
  rim.name='round-steering-rim';rim.castShadow=true;group.add(rim);
  const plate=(name,points,material,depth=.014)=>{
    const shape=new THREE.Shape(points.map(p=>new THREE.Vector2(...p)));
    const geometry=new THREE.ExtrudeGeometry(shape,{depth,bevelEnabled:false,steps:1});geometry.translate(0,0,-depth/2);
    const mesh=new THREE.Mesh(geometry,material);mesh.name=name;mesh.castShadow=true;group.add(mesh);return mesh;
  };
  const tip=layout.width/2-.018;
  for(const side of [-1,1]){
    plate('swept-side-spoke',[[side*.045,.021],[side*tip,-.006],[side*(tip-.005),-.038],[side*.045,-.027]],metal);
    for(let i=0;i<2;i++){
      const button=new THREE.Mesh(new THREE.BoxGeometry(.015,.009,.005),buttonMaterial);
      button.name='wheel-control-button';button.position.set(side*(.074+i*.022),-.009-i*.004,-.010);group.add(button);
    }
  }
  plate('lower-steering-spoke',[[-.027,-.032],[.027,-.032],[.022,-tip],[-.022,-tip]],metal);
  const padGeometry=new THREE.ExtrudeGeometry(roundedPad(.124,.092,.025),{depth:.027,curveSegments:reduced?2:3,bevelEnabled:true,bevelSize:.003,bevelThickness:.003,bevelSegments:1,steps:1});
  padGeometry.translate(0,-.009,-.030);
  const pad=new THREE.Mesh(padGeometry,padMaterial);pad.name='rounded-airbag-pad';pad.castShadow=true;group.add(pad);
  if(badge==='triangle'){
    const geometry=new THREE.BufferGeometry();geometry.setAttribute('position',new THREE.Float32BufferAttribute([-.022,.007,-.034,.022,.007,-.034,0,-.024,-.034],3));geometry.setIndex([0,1,2]);geometry.computeVertexNormals();
    const mark=new THREE.Mesh(geometry,metal);mark.name='wheel-factory-badge';group.add(mark);
  }else{
    const canvas=document.createElement('canvas');canvas.width=256;canvas.height=64;const ctx=canvas.getContext('2d');
    ctx.clearRect(0,0,256,64);ctx.fillStyle='#b9c2cb';ctx.font='bold 42px sans-serif';ctx.textAlign='center';ctx.fillText('APEX',128,47);
    const map=new THREE.CanvasTexture(canvas);map.colorSpace=THREE.SRGBColorSpace;
    const mark=new THREE.Mesh(new THREE.PlaneGeometry(.067,.017),new THREE.MeshBasicMaterial({map,transparent:true,depthWrite:false}));mark.name='wheel-embossed-brand';mark.rotation.y=Math.PI;mark.position.set(0,-.008,-.034);group.add(mark);
  }
  return group;
}
