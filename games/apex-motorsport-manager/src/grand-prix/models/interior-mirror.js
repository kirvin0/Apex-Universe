import * as THREE from '../../../vendor/three.module.js';

function outline(w,h,r){const s=new THREE.Shape(),x=w/2,y=h/2;s.moveTo(-x+r,-y);s.lineTo(x-r,-y);s.quadraticCurveTo(x,-y,x,-y+r);s.lineTo(x,y-r);s.quadraticCurveTo(x,y,x-r,y);s.lineTo(-x+r,y);s.quadraticCurveTo(-x,y,-x,y-r);s.lineTo(-x,-y+r);s.quadraticCurveTo(-x,-y,-x+r,-y);return s;}

/** The glass, casing and short ceiling mount share the same anchor and dimensions. */
export function buildInteriorMirror({position,mount,width=.224,height=.064,glassWidth=.210,glassHeight=.050}){
  const group=new THREE.Group();group.name='cabin-rearview-mirror';group.position.fromArray(position);
  const trim=new THREE.MeshStandardMaterial({color:0x20262d,roughness:.72});
  const caseGeometry=new THREE.ExtrudeGeometry(outline(width,height,.010),{depth:.018,curveSegments:3,bevelEnabled:true,bevelSize:.002,bevelThickness:.002,bevelSegments:1,steps:1});
  const housing=new THREE.Mesh(caseGeometry,trim);housing.name='compact-rearview-mirror-case';housing.castShadow=true;group.add(housing);
  const geometry=new THREE.ShapeGeometry(outline(glassWidth,glassHeight,.005),3),uv=geometry.attributes.uv,pos=geometry.attributes.position;
  for(let i=0;i<uv.count;i++)uv.setXY(i,(pos.getX(i)+glassWidth/2)/glassWidth,(pos.getY(i)+glassHeight/2)/glassHeight);
  geometry.parameters={width:glassWidth,height:glassHeight};
  const surface=new THREE.Mesh(geometry,new THREE.MeshBasicMaterial({color:0x607383}));surface.name='mirror-centre-surface';surface.rotation.y=Math.PI;surface.position.z=-.0045;group.add(surface);
  const a=new THREE.Vector3(0,height/2-.002,.010),b=new THREE.Vector3(...mount).sub(new THREE.Vector3(...position)),delta=b.clone().sub(a);
  const stem=new THREE.Mesh(new THREE.CylinderGeometry(.0055,.0065,delta.length(),6),trim);stem.name='short-ceiling-mirror-stem';stem.position.copy(a).add(b).multiplyScalar(.5);stem.quaternion.setFromUnitVectors(new THREE.Vector3(0,1,0),delta.normalize());group.add(stem);
  return {group,surface};
}
