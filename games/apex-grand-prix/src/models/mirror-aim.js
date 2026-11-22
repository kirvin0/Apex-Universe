import * as THREE from '../../vendor/three.module.js';

// Aim the glass halfway between the driver and the rear lane.
export function aimMirror(group,surface,role,layout,side){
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
