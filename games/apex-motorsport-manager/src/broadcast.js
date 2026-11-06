import * as THREE from '../vendor/three.module.js';
import {buildCarModel} from './grand-prix/cars.js';
import {setArtQuality} from './grand-prix/carart.js';

let renderer, scene, camera, cars = [], sceneKey = '';

export function dispose3d() {
  if (!renderer) return;
  const geometries = new Set(), materials = new Set(), maps = new Set();
  scene?.traverse(node => {
    if (node.geometry) geometries.add(node.geometry);
    if (node.isInstancedMesh) node.dispose();
    for (const material of Array.isArray(node.material) ? node.material : [node.material]) {
      if (!material) continue;
      materials.add(material);
      for (const value of Object.values(material)) {
        if (value?.isTexture && !value.userData.apexShared) maps.add(value);
      }
    }
    if (node.customDepthMaterial) materials.add(node.customDepthMaterial);
  });
  for (const resource of [...geometries, ...materials, ...maps]) resource.dispose();
  renderer.dispose();
  renderer = null;
  cars = [];
  sceneKey = '';
}

function createScene(canvas, key) {
  dispose3d();
  renderer = new THREE.WebGLRenderer({canvas, antialias:true});
  renderer.setPixelRatio(Math.min(devicePixelRatio, 1.35));
  sceneKey = key;
  scene = new THREE.Scene();
  scene.background = new THREE.Color(0x142526);
  scene.add(new THREE.HemisphereLight(0xdaeee8,0x425550,2.1));
  const keyLight = new THREE.DirectionalLight(0xfff3de,2.4);
  keyLight.position.set(4,8,5);
  scene.add(keyLight);
  camera = new THREE.PerspectiveCamera(43,1,.1,3500);
}

function frame(canvas) {
  const width = canvas.clientWidth, height = canvas.clientHeight;
  if (!width || !height) return;
  if (camera.aspect !== width/height || canvas.width !== Math.floor(width * renderer.getPixelRatio())) {
    renderer.setSize(width,height,false);
    camera.aspect = width/height;
    camera.updateProjectionMatrix();
  }
  renderer.render(scene,camera);
}

function roadGeometry(coords) {
  const positions = [], indices = [];
  for (let i=0; i<coords.length; i++) {
    const point=coords[i], before=coords[(i+coords.length-1)%coords.length], after=coords[(i+1)%coords.length];
    const direction=new THREE.Vector2(after[0]-before[0],after[1]-before[1]).normalize();
    for(const side of [-1,1]) positions.push(point[0]-direction.y*7*side,0,point[1]+direction.x*7*side);
    const a=i*2, b=((i+1)%coords.length)*2;
    indices.push(a,b,a+1,a+1,b,b+1);
  }
  const geometry=new THREE.BufferGeometry();
  geometry.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));
  geometry.setIndex(indices);
  geometry.computeVertexNormals();
  return geometry;
}

export function draw3d(canvas,race,angle='follow') {
  if (!canvas) return;
  const key='race:'+race.track.id;
  if (!renderer||sceneKey!==key||renderer.domElement!==canvas) {
    createScene(canvas,key);
    const road=new THREE.Mesh(roadGeometry(race.track.coords),new THREE.MeshStandardMaterial({color:0x525c61,side:THREE.DoubleSide}));
    scene.add(road);
    const ground=new THREE.Mesh(new THREE.PlaneGeometry(2400,2400),new THREE.MeshStandardMaterial({color:0x344f41}));
    ground.rotation.x=-Math.PI/2;
    ground.position.y=-.3;
    scene.add(ground);
    setArtQuality('low',false,true);
    for (const [index,participant] of race.participants.entries()) {
      const spec=participant.player ? {...participant.spec,color:new THREE.Color(race.teamColor??'#d6f183').getHex()} : participant.spec;
      const car=buildCarModel(spec,index+1,{detail:'reduced'});
      scene.add(car);
      cars.push(car);
    }
  }
  race.participants.forEach((participant,index)=>{
    const length=race.track.length;
    const distance=((participant.distance%length)+length)%length;
    const section=Math.max(0,race.track.segments.findLastIndex(segment=>segment.start<=distance));
    const segment=race.track.segments[section], a=race.track.coords[section], b=race.track.coords[(section+1)%race.track.coords.length];
    const progress=(distance-segment.start)/segment.length;
    const lane=participant.pit?9:participant.passingUntil>race.clock?-2:1;
    cars[index].position.set(a[0]+(b[0]-a[0])*progress-(b[1]-a[1])*lane/segment.length,.02,a[1]+(b[1]-a[1])*progress+(b[0]-a[0])*lane/segment.length);
    cars[index].rotation.y=Math.atan2(b[0]-a[0],b[1]-a[1]);
  });
  const index=angle==='leader'?race.participants.findIndex(p=>p.position===1):0;
  const focus=cars[Math.max(0,index)], target=focus.position, heading=focus.rotation.y;
  const height=angle==='overhead'?80:9;
  const distance=angle==='overhead'?4:19;
  camera.position.set(target.x-Math.sin(heading)*distance+4,height,target.z-Math.cos(heading)*distance+4);
  camera.lookAt(target.x+Math.sin(heading)*12,.6,target.z+Math.cos(heading)*12);
  frame(canvas);
}

export function drawGarage(canvas,spec,colour,angle,zoom) {
  const key='garage:'+spec.id+colour;
  if(!renderer||sceneKey!==key||renderer.domElement!==canvas) {
    createScene(canvas,key);
    setArtQuality('medium',false,canvas.clientWidth<500);
    const car=buildCarModel({...spec,color:new THREE.Color(colour).getHex()},1,{showroom:true});
    scene.add(car);
    const platform=new THREE.Mesh(new THREE.CylinderGeometry(3.8,3.8,.14,40),new THREE.MeshStandardMaterial({color:0x203336}));
    platform.position.y=-.08;
    scene.add(platform);
  }
  camera.position.set(Math.sin(angle)*zoom,2,Math.cos(angle)*zoom);
  camera.lookAt(0,.58,0);
  frame(canvas);
}
