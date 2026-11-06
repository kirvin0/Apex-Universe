import * as THREE from '../vendor/three.module.js';
import { MirrorTraffic } from './mirror-traffic.js';
import { getCockpitLayout } from './cockpit-layout.js';

/** One panoramic rear render shared by registered mirrors, cropped and horizontally reflected.
 * Model contract: userData.mirrorSurfaces = [{mesh,region:'left'|'centre'|'right'}].
 * No WebGL hooks or recursive reflection passes. The owner renders this before its main view.
 */
export class RearViewMirrors {
  constructor(renderer,{mobile=false}={}) {
    this.renderer=renderer;
    this.mobile=mobile;
    const hdr=renderer.extensions?.has('EXT_color_buffer_float');
    this.target=new THREE.WebGLRenderTarget(mobile?384:768,mobile?128:256,{depthBuffer:true,stencilBuffer:false,type:hdr?THREE.HalfFloatType:THREE.UnsignedByteType});
    this.target.texture.name='live-rear-panorama';
    this.target.texture.userData.apexShared=true;
    this.target.texture.generateMipmaps=false;
    this.camera=new THREE.PerspectiveCamera(48,3,.08,350);
    this.interval=1000/(mobile?30:60);this.lastUpdate=-Infinity;this.vehicle=null;
    this.worldPosition=new THREE.Vector3();this.direction=new THREE.Vector3();this.worldUp=new THREE.Vector3();this.look=new THREE.Vector3();this.orientation=new THREE.Quaternion();
    this.bound=[];this.passes=0;this.stats={samples:0,totalCpuMs:0,lastCpuMs:0,drawCalls:0,triangles:0,trafficCars:0};
    this.visibleFrustum=new THREE.Frustum();this.viewMatrix=new THREE.Matrix4();
    this.savedViewport=new THREE.Vector4();this.savedScissor=new THREE.Vector4();this.trafficVisibility=[];
  }
  bind(vehicle) {
    if(this.vehicle===vehicle)return;
    this.unbind();this.vehicle=vehicle;this.lastUpdate=-Infinity;
    const config=vehicle?.userData?.cockpitLayout?.rear || getCockpitLayout(vehicle.userData.spec).rear;
    this.config=config;const size=this.mobile?config.mobileResolution:config.resolution;this.target.setSize(...size);
    this.camera.aspect=size[0]/size[1];this.camera.fov=2*Math.atan(Math.tan(config.horizontalFov*Math.PI/360)/this.camera.aspect)*180/Math.PI;
    this.camera.near=config.near;this.camera.far=config.far;this.camera.updateProjectionMatrix();
    this.interval=1000/(this.mobile?config.mobileHz:config.hz);
    for(const descriptor of vehicle?.userData?.mirrorSurfaces||[]) {
      const mesh=descriptor.mesh,uv=mesh.geometry.attributes.uv;
      if(!uv)continue;
      const originalUV=uv.array.slice(),material=mesh.material;
      const crop=descriptor.crop || config.crops[descriptor.region] || config.crops.centre;
      // Match the physical glass aspect with a vertical crop as well. Stretching a narrow
      // panorama crop over the full-height UV would make following cars twice as wide.
      const dimensions=mesh.geometry.parameters;
      const aspect=descriptor.aspect || (dimensions?.width && dimensions?.height
        ? dimensions.width*Math.abs(mesh.scale.x)/(dimensions.height*Math.abs(mesh.scale.y)) : this.camera.aspect);
      const verticalSpan=Math.min(1,(crop[1]-crop[0])*this.camera.aspect/aspect);
      for(let i=0;i<uv.count;i++) {
        uv.setX(i,crop[1]-(crop[1]-crop[0])*originalUV[i*2]);
        uv.setY(i,.5+(originalUV[i*2+1]-.5)*verticalSpan);
      }
      uv.needsUpdate=true;
      this.bound.push({mesh,originalUV,map:material.map,color:material.color.clone(),toneMapped:material.toneMapped});
      material.map=this.target.texture;material.color.set(0xffffff);material.toneMapped=true;material.needsUpdate=true;
    }
  }
  update(scene,vehicle,{now=performance.now(),prepareView,restoreView,traffic,viewCamera,exclude}={}) {
    this.bind(vehicle);
    // Permit normal RAF timing jitter; comparing against a strict 16.667 ms threshold
    // otherwise turns a 60 Hz mirror into a visibly irregular 30–40 Hz one.
    const elapsed=now-this.lastUpdate,tolerance=Math.min(.75,this.interval*.045);
    if(!this.bound.length||elapsed+tolerance<this.interval)return false;
    if(viewCamera){
      viewCamera.updateMatrixWorld(true);
      for(const b of this.bound)b.mesh.updateWorldMatrix(true,false);
      this.viewMatrix.multiplyMatrices(viewCamera.projectionMatrix,viewCamera.matrixWorldInverse);this.visibleFrustum.setFromProjectionMatrix(this.viewMatrix);
      if(!this.bound.some(b=>b.mesh.visible&&this.visibleFrustum.intersectsObject(b.mesh)))return false;
    }
    const cpuStart=performance.now();
    const renderer=this.renderer,previousTarget=renderer.getRenderTarget();
    const viewport=renderer.getViewport(this.savedViewport),scissor=renderer.getScissor(this.savedScissor);
    const scissorTest=renderer.getScissorTest(),autoClear=renderer.autoClear,shadowUpdate=renderer.shadowMap.autoUpdate,shadowNeedsUpdate=renderer.shadowMap.needsUpdate,xr=renderer.xr.enabled;
    const wasVisible=vehicle.visible;
    vehicle.updateWorldMatrix(true,false);vehicle.getWorldQuaternion(this.orientation);
    // Chassis-mounted camera behind the rear glass, independent of mouse-look and wheel steering.
    this.worldPosition.fromArray(this.config.position).applyMatrix4(vehicle.matrixWorld);
    this.direction.fromArray(this.config.direction).applyQuaternion(this.orientation).normalize();
    this.worldUp.set(0,1,0).applyQuaternion(this.orientation);
    this.camera.position.copy(this.worldPosition);this.camera.up.copy(this.worldUp);this.look.copy(this.worldPosition).add(this.direction);this.camera.lookAt(this.look);
    this.camera.updateMatrixWorld(true);
    const trafficVisibility=this.trafficVisibility;trafficVisibility.length=0;
    try {
      prepareView?.(this.camera);
      // Near-camera dust sprites can fill the whole reflection with an opaque-looking sheet.
      // Keep these optional effects out of the inexpensive rear camera, then restore the main view.
      for(const node of exclude||[]){if(node.visible){trafficVisibility.push([node,true]);node.visible=false;}}
      if(traffic){this.trafficProxy??=new MirrorTraffic();if(this.trafficProxy.group.parent!==scene)scene.add(this.trafficProxy.group);this.trafficProxy.update(traffic,vehicle,this.camera);for(const car of traffic){trafficVisibility.push([car.mesh,car.mesh.visible]);car.mesh.visible=false;}this.trafficProxy.group.visible=true;}
      vehicle.visible=false;
      renderer.xr.enabled=false;renderer.shadowMap.autoUpdate=false;renderer.shadowMap.needsUpdate=false;renderer.autoClear=true;
      renderer.setRenderTarget(this.target);renderer.setViewport(0,0,this.target.width,this.target.height);renderer.setScissorTest(false);
      const previousCalls=renderer.info?.render.calls||0,previousTriangles=renderer.info?.render.triangles||0;
      renderer.clear();renderer.render(scene,this.camera);
      const renderInfo=renderer.info?.render;
      this.stats.drawCalls=(renderInfo?.calls||0)-(renderer.info?.autoReset===false?previousCalls:0);
      this.stats.triangles=(renderInfo?.triangles||0)-(renderer.info?.autoReset===false?previousTriangles:0);
      this.stats.trafficCars=this.trafficProxy?.visibleCars||0;
      this.stats.lastCpuMs=performance.now()-cpuStart;this.stats.totalCpuMs+=this.stats.lastCpuMs;this.stats.samples++;
      this.lastUpdate=now-(Number.isFinite(elapsed)?Math.max(0,elapsed-this.interval)%this.interval:0);this.passes++;return true;
    } finally {
      vehicle.visible=wasVisible;
      if(this.trafficProxy)this.trafficProxy.group.visible=false;
      for(const [mesh,visible] of trafficVisibility)mesh.visible=visible;
      renderer.setRenderTarget(previousTarget);renderer.setViewport(viewport);renderer.setScissor(scissor);renderer.setScissorTest(scissorTest);
      renderer.autoClear=autoClear;renderer.shadowMap.autoUpdate=shadowUpdate;renderer.shadowMap.needsUpdate=shadowNeedsUpdate;renderer.xr.enabled=xr;
      restoreView?.();
    }
  }
  unbind() {
    for(const b of this.bound){const uv=b.mesh.geometry.attributes.uv;uv.array.set(b.originalUV);uv.needsUpdate=true;b.mesh.material.map=b.map;b.mesh.material.color.copy(b.color);b.mesh.material.toneMapped=b.toneMapped;b.mesh.material.needsUpdate=true;}
    this.bound=[];this.vehicle=null;
  }
  dispose(){this.unbind();this.trafficProxy?.dispose();this.target.dispose();}
}
