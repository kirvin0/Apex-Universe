import sys,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
try:import bpy
except ImportError:bpy=None
try:from aurora_cabin import build_cabin,replace_cabin
except ImportError:build_cabin=replace_cabin=None
from vehicle_geometry import VehicleGeometry

@unittest.skipIf(bpy is None,'Actual Blender required')
class AuroraCabinTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(build_cabin,'Actual Blender cabin builder is required')
        bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
        self.root=bpy.data.objects.new('Cockpit',None);bpy.context.scene.collection.objects.link(self.root)

    def test_reference_roles_and_texture_surface_survive_actual_authoring(self):
        parts=build_cabin(self.root,VehicleGeometry())
        roles={o.get('native_cockpit_role'):o for o in self.root.children_recursive if o.get('native_cockpit_role')}
        for name in ['cluster_screen','pedal_throttle','pedal_brake','pedal_clutch','shifter','handbrake','mirror_center','cabin_lamp','hazard_switch','lights_switch','wipers_switch','lamp_switch','fan_dial','temperature_dial','distribution_dial']:
            self.assertIn(name,roles)
        screen=[o for o in roles['cluster_screen'].children_recursive if o.type=='MESH']
        self.assertEqual(len(screen),1)
        self.assertEqual(len(screen[0].data.uv_layers),1)
        self.assertTrue(any(n.type=='TEX_IMAGE'and n.image for n in screen[0].data.materials[0].node_tree.nodes))
        self.assertIn('cockpit_steering',[o.name for o in self.root.children_recursive])
        triangles=0;dg=bpy.context.evaluated_depsgraph_get()
        for o in parts:
            if o.type not in ['MESH','CURVE','FONT']:continue
            evaluated=o.evaluated_get(dg);m=evaluated.to_mesh();m.calc_loop_triangles();triangles+=len(m.loop_triangles)
            self.assertFalse(any(t.area<1e-12 for t in m.loop_triangles),'Manufactured cabin part must not collapse: '+o.name)
            evaluated.to_mesh_clear()
        self.assertLess(triangles,85000,'Interior geometry must remain within the real player render budget')

    def test_explicit_cabin_replacement_preserves_unknown_artist_parts_and_shared_roof(self):
        custom=bpy.data.objects.new('Artist custom radio',None);bpy.context.scene.collection.objects.link(custom);custom.parent=self.root
        roof=bpy.data.objects.new('Roof headliner',None);bpy.context.scene.collection.objects.link(roof);roof.parent=self.root
        build_cabin(self.root,VehicleGeometry())
        count=len(self.root.children_recursive)
        replace_cabin(self.root,VehicleGeometry())
        self.assertEqual(len(self.root.children_recursive),count)
        self.assertIsNotNone(bpy.data.objects.get('Artist custom radio'))
        self.assertIsNotNone(bpy.data.objects.get('Roof headliner'))
        self.assertEqual(len([o for o in self.root.children_recursive if o.get('native_cockpit_role')=='cluster_screen']),1)

    def test_wiper_replacement_updates_the_live_authoring_registry(self):
        from aurora_cabin import CabinBuilder
        from aurora_cabin_exterior import attach_body_controls
        car=bpy.data.objects.new('Aurora_S1',None);bpy.context.scene.collection.objects.link(car)
        for name in ['Shell','Glass']:
            obj=bpy.data.objects.new(name,None);bpy.context.scene.collection.objects.link(obj);obj.parent=car
        builder=CabinBuilder(bpy.data.objects['Shell'],VehicleGeometry())
        for side in [-1,1]:builder.tube('Wiper arm',[(side*.4,1,.6),(side*.4,1.1,.5)],.004,'black')
        registry=list(builder.parts)
        registry.extend(attach_body_controls(car,VehicleGeometry(),legacy_parts=registry))
        self.assertTrue(registry)
        self.assertTrue(all(obj.name in bpy.data.objects for obj in registry),'No removed RNA reference may reach material/UV export')
        self.assertFalse(any(obj.name.startswith('Wiper arm') and not obj.parent.get('native_cockpit_role') for obj in registry))

if __name__=='__main__':unittest.main()
