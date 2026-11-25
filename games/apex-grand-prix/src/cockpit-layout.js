import * as THREE from '../vendor/three.module.js';
// Shared driver-layout contract. New models author a layout in metres; legacy models are
// adopted from their existing geometry without changing their seating or instruments.
const rearDefaults={position:[0,1.04,-2.13],direction:[0,.015,-1],horizontalFov:80,near:.15,far:90,resolution:[640,192],mobileResolution:[384,128],hz:30,mobileHz:30,
  // A rear-facing camera's image-right is vehicle +X, i.e. the driver's LEFT.
  // Side views overlap the centre so a following car does not disappear between glasses.
  crops:{left:[.38,1],centre:[.18,.82],right:[0,.62]}};
export const COCKPIT_LAYOUTS={nord:{eye:{x:.35,y:1.10,z:-.48},eyeRelief:.10,lookPitch:-.025,wheel:{position:[.35,.750,.13],rake:.30,width:.35,rimThickness:.018},cluster:{position:[.35,.95,.303],binnacle:[.35,.95,.40]},mirrors:{left:[1.03,.965,.375],right:[-1.03,.965,.375],centre:[0,1.245,-.085]},mirrorMount:[0,1.290,-.070],rear:{...rearDefaults,position:[0,1.02,-2.14]}}};
COCKPIT_LAYOUTS.aurora={
  eye:{x:.35,y:1.15,z:-.32},eyeRelief:.10,lookPitch:-.025,
  wheel:{position:[.35,.79,.29],rake:.30,width:.35,rimThickness:.018},
  cluster:{position:[.35,1.00,.494],binnacle:[.35,1.00,.59]},
  mirrors:{left:[1.025,.982,.60],right:[-1.025,.982,.60],centre:[.04,1.300,.14]},mirrorMount:[.04,1.345,.17],
  rear:{...rearDefaults,position:[0,1.08,-2.12]}
};
COCKPIT_LAYOUTS.veloce={
  eye:{x:.345,y:1.107,z:-.37},eyeRelief:.10,lookPitch:-.035,
  hood:{x:0,y:.89,z:1.49},chaseOffset:.30,keepRoof:true,
  wheel:{position:[.345,.777,.186],rake:.28,width:.35,rimThickness:.018},
  cluster:{position:[.345,.969,.365],binnacle:[.345,.967,.464]},
  mirrors:{left:[.987,.918,.527],right:[-.987,.918,.527],centre:[.015,1.219,.282]},
  mirrorMount:[.015,1.284,.211],
  rear:{...rearDefaults,position:[0,1.03,-2.35]}
};
COCKPIT_LAYOUTS.kerbside={
  eye:{x:.344,y:1.337,z:-.336},eyeRelief:.105,lookPitch:-.05,
  hood:{x:0,y:1.104,z:1.46},chaseOffset:.19,keepRoof:true,
  wheel:{position:[.344,.979,.207],rake:.29,width:.355,rimThickness:.018},
  cluster:{position:[.344,1.180,.389],binnacle:[.344,1.178,.496]},
  mirrors:{left:[.973,1.104,.636],right:[-.973,1.104,.636],centre:[.017,1.444,.322]},
  mirrorMount:[.017,1.510,.222],
  rear:{...rearDefaults,position:[0,1.29,-2.18]}
};
COCKPIT_LAYOUTS.tempest={
  eye:{x:.344,y:.989,z:-.335},eyeRelief:.105,lookPitch:-.039,
  hood:{x:0,y:.734,z:1.505},chaseOffset:.32,keepRoof:true,
  wheel:{position:[.344,.655,.180],rake:.30,width:.333,rimThickness:.017},
  cluster:{position:[.344,.858,.351],binnacle:[.344,.858,.446]},
  mirrors:{left:[1.004,.842,.583],right:[-1.004,.842,.583],centre:[.024,1.071,.209]},
  mirrorMount:[.024,1.129,.086],
  rear:{...rearDefaults,position:[0,.985,-2.35]}
};
COCKPIT_LAYOUTS.cinder={
  eye:{x:.344,y:1.146,z:-.426},eyeRelief:.069,lookPitch:-.037,
  hood:{x:0,y:1.039,z:1.020},chaseOffset:.26,keepRoof:true,
  wheel:{position:[.344,.812,.123],rake:.30,width:.352,rimThickness:.018},
  cluster:{position:[.344,1.008,.304],binnacle:[.344,1.008,.388]},
  mirrors:{left:[.951,.925,.448],right:[-.951,.925,.448],centre:[.018,1.210,-.010]},
  mirrorMount:[.018,1.263,-.109],
  rear:{...rearDefaults,position:[0,1.107,-2.448]}
};
COCKPIT_LAYOUTS.pinnacle={
  eye:{x:.282,y:.923,z:-.335},eyeRelief:.073,lookPitch:-.035,
  hood:{x:0,y:.812,z:1.135},chaseOffset:.37,keepRoof:true,
  wheel:{position:[.282,.620,.091],rake:.31,width:.320,rimThickness:.016},
  cluster:{position:[.282,.750,.221],binnacle:[.282,.749,.295]},
  mirrors:{left:[.852,.797,.452],right:[-.852,.797,.452]},
  rear:{...rearDefaults,position:[0,1.04,-2.38]}
};
COCKPIT_LAYOUTS.volt={
  eye:{x:.348,y:1.342,z:-.384},eyeRelief:.067,lookPitch:-.041,
  hood:{x:0,y:1.107,z:1.05},chaseOffset:.26,keepRoof:true,
  wheel:{position:[.348,.926,.087],rake:.29,width:.348,rimThickness:.018},
  cluster:{position:[.348,1.060,.221],binnacle:[.348,1.059,.275]},
  mirrors:{left:[.972,.993,.409],right:[-.972,.993,.409],centre:[.017,1.361,.105]},
  mirrorMount:[.017,1.429,-.089],
  rear:{...rearDefaults,position:[0,1.286,-2.253]}
};
COCKPIT_LAYOUTS.stratos={
  eye:{x:.300,y:1.051,z:-.370},eyeRelief:.087,lookPitch:-.037,
  hood:{x:0,y:.813,z:1.134},chaseOffset:.30,keepRoof:true,
  wheel:{position:[.300,.733,.115],rake:.32,width:.327,rimThickness:.016},
  cluster:{position:[.300,.923,.318],binnacle:[.300,.923,.395]},
  mirrors:{left:[.790,.828,.500],right:[-.790,.828,.500]},
  rear:{...rearDefaults,position:[0,.980,-2.10]}
};
COCKPIT_LAYOUTS['apex-gt']={
  eye:{x:.308,y:.993,z:-.366},eyeRelief:.072,lookPitch:-.034,
  hood:{x:0,y:.848,z:1.31},chaseOffset:.33,keepRoof:true,
  wheel:{position:[.308,.684,.110],rake:.31,width:.305,rimThickness:.017},
  cluster:{position:[.308,.866,.335],binnacle:[.308,.866,.410]},
  mirrors:{left:[.890,.799,.606],right:[-.890,.799,.606],centre:[.012,1.009,.110]},
  mirrorMount:[.012,1.082,.030],
  rear:{...rearDefaults,position:[0,.980,-2.30],horizontalFov:76}
};
export function getCockpitLayout(spec){return COCKPIT_LAYOUTS[spec.id]||{eyeRelief:.18,rear:{...rearDefaults,position:[0,1.04,-spec.body.L*.46]}};}
export function attachCockpitLayout(spec,art){
  const configured=getCockpitLayout(spec),wheel=art.cabin?.userData.steering,screen=art.group.getObjectByName('cockpit-instrument-display');
  let instrumentPosition=null;if(screen){art.group.updateMatrixWorld(true);instrumentPosition=art.shell.worldToLocal(screen.getWorldPosition(new THREE.Vector3())).toArray();}
  return {...configured,eye:configured.eye||{...art.cabin?.userData.eye},wheel:configured.wheel||{position:wheel?.position.toArray(),rake:wheel?.rotation.x},mirrors:configured.mirrors||{},cluster:configured.cluster||{position:instrumentPosition,source:'authored-model'}};
}


