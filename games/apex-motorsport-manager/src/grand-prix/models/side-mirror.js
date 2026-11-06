import * as THREE from '../../../vendor/three.module.js';

// Compact convex mirror housing. +Z is the aerodynamic nose; the glass faces rearward.
// Kept separate from the vehicle builder so later models can reuse the part with their own anchors.
export function buildSideMirror({side,position,material,frameMaterial=material,yaw=.24}) {
  const group=new THREE.Group();group.name=side>0?'left-door-mirror':'right-door-mirror';
  group.position.fromArray(position);group.rotation.y=side*yaw;
  const outline=[[-.094,-.018],[-.072,-.038],[.062,-.036],[.092,-.016],[.095,.020],[.068,.039],[-.067,.041],[-.095,.022]];
  const positions=[],indices=[];
  const rings=[[1,0],[.95,.026],[.75,.062],[.38,.078]];
  for(const [scale,z] of rings)for(const [x,y] of outline)positions.push(x*scale,y*scale,z);
  for(let j=0;j<rings.length-1;j++)for(let i=0;i<outline.length;i++){
    const a=j*8+i,b=j*8+(i+1)%8;indices.push(a,b,b+8,a,b+8,a+8);
  }
  for(let i=1;i<7;i++)indices.push(24,24+i,24+i+1);
  const geometry=new THREE.BufferGeometry();geometry.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));geometry.setIndex(indices);geometry.computeVertexNormals();
  const housing=new THREE.Mesh(geometry,material);housing.name='aero-mirror-case';housing.castShadow=true;housing.receiveShadow=true;group.add(housing);
  const border=new THREE.Shape(outline.map(([x,y])=>new THREE.Vector2(x,y)));
  border.holes.push(new THREE.Path(outline.map(([x,y])=>new THREE.Vector2(x*.87,y*.80)).reverse()));
  const frame=new THREE.Mesh(new THREE.ExtrudeGeometry(border,{depth:.008,bevelEnabled:false}),frameMaterial);frame.name='mirror-glass-bezel';group.add(frame);
  const glassPos=[],uv=[],glassIndices=[];
  for(const [x,y] of outline){glassPos.push(x*.875,y*.805,.002);uv.push((.095-x)/.19,(y+.038)/.079);}
  // Match the UV basis of a rear-facing PlaneGeometry: +X is the driver's left.
  for(let i=1;i<7;i++)glassIndices.push(0,i+1,i);
  const glassGeometry=new THREE.BufferGeometry();glassGeometry.setAttribute('position',new THREE.Float32BufferAttribute(glassPos,3));glassGeometry.setAttribute('uv',new THREE.Float32BufferAttribute(uv,2));glassGeometry.setIndex(glassIndices);glassGeometry.computeVertexNormals();
  glassGeometry.parameters={width:.19*.875,height:.079*.805};
  const surface=new THREE.Mesh(glassGeometry,new THREE.MeshBasicMaterial({color:0x607383}));surface.name=side>0?'mirror-left-surface':'mirror-right-surface';group.add(surface);
  return {group,surface};
}
