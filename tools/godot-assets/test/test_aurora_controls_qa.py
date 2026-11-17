"""Real Blender fixtures for cross-part failures missed by per-mesh QA."""
import sys, unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
try:
    import bpy
except ImportError:
    bpy=None

@unittest.skipUnless(bpy,'Requires actual Blender evaluated geometry')
class ControlAssemblyTests(unittest.TestCase):
    def setUp(self):
        self.previous=bpy.context.window.scene
        self.scene=bpy.data.scenes.new('Control_clearance_fixture')
        bpy.context.window.scene=self.scene

    def tearDown(self):
        bpy.context.window.scene=self.previous
        for obj in list(self.scene.objects):bpy.data.objects.remove(obj,do_unlink=True)
        bpy.data.scenes.remove(self.scene)

    def empty(self,name,position,**props):
        obj=bpy.data.objects.new(name,None);self.scene.collection.objects.link(obj)
        obj.location=(position[0],-position[2],position[1])
        for key,value in props.items():obj[key]=value
        return obj

    def sheet(self,name,points,parent=None):
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata([(x,-z,y)for x,y,z in points],[],[(0,1,2,3)])
        obj=bpy.data.objects.new(name,mesh);self.scene.collection.objects.link(obj)
        obj.parent=parent;obj['qa_role']='interior_sheet';obj['qa_open_surface']=True
        return obj

    def pedal(self):
        pivot=self.empty('Fixture throttle',(.28,.49,.48),native_cockpit_role='pedal_throttle',cockpit_travel=-.25)
        pad=self.sheet('Drilled pedal pad',[(-.02,-.145,-.0345),(.02,-.145,-.0345),(.02,-.10,-.0345),(-.02,-.10,-.0345)],pivot)
        floor=self.sheet('Continuous cabin floor sills wheelhouses and bulkheads',[(0,.274,0),(1,.274,0),(1,.274,1),(0,.274,1)])
        return pad,floor

    def audit(self):
        from aurora_controls_qa import audit_controls
        self.scene.view_layers[0].update()
        return audit_controls(self.scene)

    def test_safe_pad_has_thirteen_unobstructed_poses(self):
        self.pedal();report=self.audit();row=report['pedals'][0]
        self.assertEqual(row['poses'],13)
        self.assertFalse(row['collisions'])
        self.assertGreater(row['pad_floor_clearance_m'],.01)

    def test_lost_pedal_roles_cannot_silently_skip_an_authored_cabin(self):
        self.empty('Authored cockpit',(0,0,0),vehicle_cabin={'schema_version':1})
        report=self.audit()
        self.assertEqual(report['status'],'complete')
        self.assertFalse(report['ok'])
        self.assertEqual(sum(e['code']=='missing_cabin_control'for e in report['errors']),10)

    def test_pedal_wholly_inside_a_closed_beam_is_blocked(self):
        self.pedal()
        bpy.ops.mesh.primitive_cube_add(size=1,location=(.28,-.45,.36))
        beam=bpy.context.object;beam.name='Closed obstruction';beam.scale=(.2,.2,.2)
        report=self.audit()
        self.assertTrue(report['pedals'][0]['collisions'],'Containment must fail even when surfaces never cross')
        self.assertTrue(any(e['code']=='blocked_pedal_sweep'for e in report['errors']))

    def test_floor_penetration_blocks_the_production_source_gate(self):
        pad,_=self.pedal();pad.location.z=-.12
        from blender_asset_qa import audit_scene
        self.scene.view_layers[0].update();report=audit_scene(self.scene)
        self.assertFalse(report['ok'])
        self.assertTrue(any(e['code']=='pedal_floor_clearance' and e.get('stage')=='control_assembly'for e in report['errors']))

    def test_beam_intersection_is_found_in_the_actual_swept_mesh(self):
        self.pedal()
        self.sheet('Footwell obstruction',[(.25,.30,.46),(.31,.30,.46),(.31,.47,.46),(.25,.47,.46)])
        report=self.audit();row=report['pedals'][0]
        self.assertTrue(row['collisions'])
        self.assertTrue(any(e['code']=='blocked_pedal_sweep'for e in report['errors']))

    def test_console_and_tunnel_intersections_are_blockers(self):
        self.pedal()
        switch=self.empty('Fixture light switch',(0,.66,.425),native_cockpit_role='lights_switch')
        self.sheet('Fixture switch body',[(-.01,-.01,-.01),(.01,-.01,.01),(.01,.01,.01),(-.01,.01,-.01)],switch)
        self.sheet('Centre tunnel trim',[(-.2,.5,.425),(.2,.5,.425),(.2,.8,.425),(-.2,.8,.425)])
        report=self.audit()
        self.assertTrue(report['console_intersections'])
        self.assertTrue(any(e['code']=='console_intersects_transmission_trim'for e in report['errors']))

    def test_control_behind_an_opaque_panel_is_not_counted_as_visible(self):
        self.pedal()
        switch=self.empty('Fixture light switch',(0,.66,.425),native_cockpit_role='lights_switch')
        self.sheet('Fixture switch face',[(-.02,-.02,0),(.02,-.02,0),(.02,.02,0),(-.02,.02,0)],switch)
        self.sheet('Opaque console obstruction',[(-.1,.7,0),(.4,.7,0),(.4,1.2,0),(-.1,1.2,0)])
        report=self.audit();row=next(r for r in report['visibility']if r['role']=='lights_switch')
        self.assertEqual(row['samples'],9)
        self.assertEqual(row['visible'],0)
        self.assertTrue(any(e['code']=='obstructed_console_control'for e in report['errors']))

    def test_fitter_is_idempotent_and_preserves_axle_regions_and_artist_parts(self):
        from aurora_control_fit import fit_footwell_structure
        from vehicle_geometry import VehicleGeometry
        root=self.empty('Aurora fixture',(0,0,0));frame=self.empty('Chassis',(0,0,0));frame.parent=root
        rail=self.sheet('Longitudinal chassis rail',[(.3,.32,-1.25),(.3,.32,0),(.4,.32,0),(.4,.32,1.25)],frame)
        artist=self.sheet('Artist custom beam',[(.3,.4,0),(.4,.4,0),(.4,.4,.1),(.3,.4,.1)],frame)
        self.scene.view_layers[0].update();original=[tuple(v.co)for v in rail.data.vertices];untouched=[tuple(v.co)for v in artist.data.vertices]
        fit_footwell_structure(root,VehicleGeometry());first=[tuple(v.co)for v in rail.data.vertices]
        self.assertEqual(original[0],first[0]);self.assertEqual(original[-1],first[-1])
        self.assertLess(first[1][2],.274)
        fit_footwell_structure(root,VehicleGeometry())
        self.assertEqual(first,[tuple(v.co)for v in rail.data.vertices])
        self.assertEqual(untouched,[tuple(v.co)for v in artist.data.vertices])

    def test_small_supported_wheels_keep_a_nonzero_rail_section(self):
        from aurora_control_fit import fit_footwell_structure
        from vehicle_geometry import VehicleGeometry,VehicleDimensions
        root=self.empty('Aurora fixture',(0,0,0));frame=self.empty('Chassis',(0,0,0));frame.parent=root
        rail=self.sheet('Longitudinal chassis rail',[(.3,.20,-.1),(.3,.32,-.1),(.3,.32,.1),(.3,.20,.1)],frame)
        self.scene.view_layers[0].update()
        for radius in [.25,.272,.33,.40,.25]:
            geometry=VehicleGeometry(VehicleDimensions(wheel_radius=radius))
            fit_footwell_structure(root,geometry)
            heights=[(rail.matrix_world@v.co).z for v in rail.data.vertices]
            self.assertGreaterEqual(max(heights)-min(heights),.05799)
            self.assertLessEqual(max(heights),.274+radius-.33-.01599)
            first=[tuple(v.co)for v in rail.data.vertices]
            fit_footwell_structure(root,geometry)
            self.assertEqual(first,[tuple(v.co)for v in rail.data.vertices])

if __name__=='__main__':unittest.main()
