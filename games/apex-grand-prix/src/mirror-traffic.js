import * as THREE from '../vendor/three.module.js';

// Rear-view-only traffic: four instanced draws, no interiors, tyre shading or shadows.
export class MirrorTraffic {
  constructor(capacity=32){
    this.capacity=capacity;this.group=new THREE.Group();this.group.name='mirror-only-traffic';this.group.visible=false;
    const positions=[],indices=[];const sections=[[.5,.42,.46],[.35,.5,.57],[0,.5,.60],[-.4,.5,.58],[-.5,.44,.48]];
    for(const [z,w,h] of sections)positions.push(-w,.12,z,w,.12,z,w,h,z,-w,h,z);
    for(let j=0;j<sections.length-1;j++)for(let i=0;i<4;i++){const a=j*4+i,b=j*4+(i+1)%4;indices.push(a,b,b+4,a,b+4,a+4);}indices.push(0,3,2,0,2,1,16,17,18,16,18,19);
    for(let i=0;i<indices.length;i+=3){const t=indices[i+1];indices[i+1]=indices[i+2];indices[i+2]=t;}
    const bodyGeo=new THREE.BufferGeometry();bodyGeo.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));bodyGeo.setIndex(indices);bodyGeo.computeVertexNormals();
    const cabinGeo=new THREE.CylinderGeometry(.38,.48,.38,4,1,false,Math.PI/4);cabinGeo.scale(1,.9,.85);cabinGeo.translate(0,.77,-.08);
    const wheelGeo=new THREE.CylinderGeometry(1,1,1,8);wheelGeo.rotateZ(Math.PI/2);
    this.body=new THREE.InstancedMesh(bodyGeo,new THREE.MeshLambertMaterial({color:0xffffff}),capacity);
    this.cabin=new THREE.InstancedMesh(cabinGeo,new THREE.MeshLambertMaterial({color:0x253440}),capacity);
    this.wheels=new THREE.InstancedMesh(wheelGeo,new THREE.MeshBasicMaterial({color:0x11151a}),capacity*4);
    const detailPos=[],detailColors=[];const panel=(x0,x1,y0,y1,z,color)=>{const c=new THREE.Color(color);for(const p of [[x0,y0,z],[x1,y0,z],[x1,y1,z],[x0,y0,z],[x1,y1,z],[x0,y1,z]]){detailPos.push(...p);detailColors.push(c.r,c.g,c.b);}};
    panel(-.30,.30,.23,.36,.502,0x11151a);for(const side of [-1,1]){panel(side*.28-.09,side*.28+.09,.39,.43,.503,0xe5e6d2);panel(side*.28-.09,side*.28+.09,.38,.42,-.503,0xc92820);}
    const detailGeo=new THREE.BufferGeometry();detailGeo.setAttribute('position',new THREE.Float32BufferAttribute(detailPos,3));detailGeo.setAttribute('color',new THREE.Float32BufferAttribute(detailColors,3));detailGeo.computeVertexNormals();
    this.details=new THREE.InstancedMesh(detailGeo,new THREE.MeshBasicMaterial({vertexColors:true,side:THREE.DoubleSide}),capacity);
    for(const mesh of [this.body,this.cabin,this.wheels,this.details]){mesh.frustumCulled=false;mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);this.group.add(mesh);}
    this.pose=new THREE.Object3D();this.part=new THREE.Object3D();this.rootMatrix=new THREE.Matrix4();this.result=new THREE.Matrix4();this.frustum=new THREE.Frustum();this.view=new THREE.Matrix4();this.sphere=new THREE.Sphere();this.color=new THREE.Color();
    this.visibleCars=0;
  }
  update(cars,owner,camera){
    this.view.multiplyMatrices(camera.projectionMatrix,camera.matrixWorldInverse);this.frustum.setFromProjectionMatrix(this.view);let count=0;
    for(const car of cars){if(count>=this.capacity)break;if(car.mesh===owner)continue;
      this.sphere.center.copy(car.pos);this.sphere.center.y+=.6;this.sphere.radius=Math.max(2.5,car.spec.body.L*.6);
      if(!this.frustum.intersectsSphere(this.sphere))continue;
      this.pose.position.copy(car.pos);this.pose.rotation.set(0,-car.yaw,0);this.pose.scale.set(1,1,1);this.pose.updateMatrix();this.rootMatrix.copy(this.pose.matrix);
      const b=car.spec.body,height=Math.max(1.05,b.H+b.wheelR*2);
      this.part.position.set(0,0,0);this.part.rotation.set(0,0,0);this.part.scale.set(b.W,height,b.L);this.part.updateMatrix();this.result.multiplyMatrices(this.rootMatrix,this.part.matrix);
      this.body.setMatrixAt(count,this.result);this.cabin.setMatrixAt(count,this.result);this.details.setMatrixAt(count,this.result);this.body.setColorAt(count,this.color.set(car.color??car.spec.color));
      let wheel=0;for(const z of [car.spec.phys.wb/2,-car.spec.phys.wb/2])for(const side of [-1,1]){this.part.position.set(side*b.track/2,b.wheelR,z);this.part.scale.set(.24,b.wheelR,b.wheelR);this.part.updateMatrix();this.result.multiplyMatrices(this.rootMatrix,this.part.matrix);this.wheels.setMatrixAt(count*4+wheel++,this.result);}
      count++;
    }
    this.visibleCars=count;this.body.count=this.cabin.count=this.details.count=count;this.wheels.count=count*4;
    for(const mesh of [this.body,this.cabin,this.wheels,this.details])mesh.instanceMatrix.needsUpdate=true;if(this.body.instanceColor)this.body.instanceColor.needsUpdate=true;
  }
  dispose(){this.group.removeFromParent();for(const m of [this.body,this.cabin,this.wheels,this.details]){m.dispose();m.geometry.dispose();m.material.dispose();}}
}
