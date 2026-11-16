import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
const catalog=JSON.parse(await fs.readFile(new URL('../../games/apex-grand-prix-godot/data/catalog.json',import.meta.url)));
test('native content retains every vehicle, venue, event and starting economy',()=>{
 assert.equal(catalog.cars.length,10);assert.equal(catalog.tracks.length,4);assert.equal(catalog.career.CAREER_EVENTS.length,15);
 assert.equal(catalog.career.LEAGUES.length,5);assert.equal(catalog.default_profile.credits,900);assert.deepEqual(catalog.default_profile.ownedCars,['aurora']);
 for(const car of catalog.cars){assert.ok(car.schema.length>20);assert.ok(car.powertrain.mass>500);assert.equal(Object.keys(car.components).length,7);assert.equal(car.setup.carId,car.id);}
});
test('native track samples preserve finite coordinates, racing lines and metre lengths',()=>{
 for(const track of catalog.tracks){assert.equal(track.px.length,track.n);assert.equal(track.length,track.n*track.ds);for(const key of ['px','py','pz','tx','tz','rx','rz','lineOffset','lineCurv','speedLimit']){assert.equal(track[key].length,track.n);assert.ok(track[key].every(Number.isFinite));}}
});
