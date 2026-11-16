"""Actual Blender regression for UV selection lost by material batching.

Run with Blender --background --factory-startup --disable-autoexec --python
this_file -- --output D:/path; plain Python discovers and skips Blender tests.
"""
import ast
import json
import struct
import sys
import unittest
from pathlib import Path

try:
    import bpy
    import bmesh
    from mathutils import Vector
except ImportError:
    bpy = None


@unittest.skipUnless(bpy, 'Requires actual Blender join and glTF exporter')
class ExportTangentTests(unittest.TestCase):
    def setUp(self):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        tools = Path(__file__).resolve().parents[1]
        sys.path.insert(0, str(tools))
        from asset_metadata import snapshot_properties
        self.functions = dict(bpy=bpy, bmesh=bmesh, Vector=Vector,
                              snapshot_properties=snapshot_properties)
        tree = ast.parse((tools / 'aurora_export.py').read_text())
        # Load the production functions without its CLI/file-generation body.
        exec(compile(ast.Module(body=[node for node in tree.body if isinstance(node, ast.FunctionDef)],
                                type_ignores=[]), str(tools / 'aurora_export.py'), 'exec'), self.functions)

    def tearDown(self):
        # bpy object names are global across scenes. Leave no Aurora_S1 fixture
        # behind to rename the next test class's source-contract root to .001.
        bpy.ops.wm.read_factory_settings(use_empty=True)

    def quad(self, name, parent, uv=False):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0)], [], [(0, 1, 2, 3)])
        mesh.normals_split_custom_set([(0, 0, 1)] * 4)
        if uv:
            layer = mesh.uv_layers.new(name='UVMap')
            for item, value in zip(layer.data, [(0, 0), (1, 0), (1, 1), (0, 1)]):
                item.uv = value
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = parent
        obj['qa_open_surface'] = True
        obj['qa_edges'] = {'rim': [0, 1, 2, 3]}
        return obj

    def test_join_with_uvless_active_part_exports_tangents_without_changing_geometry(self):
        root = bpy.data.objects.new('Aurora_S1', None)
        shell = bpy.data.objects.new('Shell', None)
        bpy.context.scene.collection.objects.link(root)
        bpy.context.scene.collection.objects.link(shell)
        shell.parent = root
        self.quad('A UVless active part', shell)
        self.quad('B mapped part', shell, uv=True).location.x = 2
        self.functions['batch'](root, False)
        joined = next(obj for obj in root.children_recursive if obj.type == 'MESH')
        mesh = joined.data
        self.assertEqual([layer.name for layer in mesh.uv_layers], ['UVMap'])
        self.assertIsNone(mesh.uv_layers.active, 'Fixture reproduces the actual Blender join UV-selection loss')
        before = ([tuple(vertex.co) for vertex in mesh.vertices],
                  [tuple(face.vertices) for face in mesh.polygons],
                  [tuple(item.uv) for item in mesh.uv_layers[0].data],
                  [tuple(item.vector) for item in mesh.corner_normals],
                  joined['qa_parts'].to_dict())
        target = OUTPUT / 'joined-tangents.glb'
        self.functions['export'](target, self.functions['allof'](root))
        data = target.read_bytes()
        json_length = struct.unpack_from('<I', data, 12)[0]
        document = json.loads(data[20:20 + json_length])
        primitives = [primitive for item in document['meshes'] for primitive in item['primitives']]
        self.assertTrue(primitives)
        for primitive in primitives:
            self.assertIn('TEXCOORD_0', primitive['attributes'])
            self.assertIn('TANGENT', primitive['attributes'])
        after = ([tuple(vertex.co) for vertex in mesh.vertices],
                 [tuple(face.vertices) for face in mesh.polygons],
                 [tuple(item.uv) for item in mesh.uv_layers[0].data],
                 [tuple(item.vector) for item in mesh.corner_normals],
                 joined['qa_parts'].to_dict())
        self.assertEqual(before, after, 'Export UV selection must preserve geometry, UV values, custom normals and QA metadata')

    def test_explicit_active_uv_and_uvless_parts_are_preserved(self):
        mapped = self.quad('Explicit second UV map', None, uv=True)
        mapped.data.uv_layers.new(name='ChosenUV')
        mapped.data.uv_layers.active_index = 1
        plain = self.quad('No UV data', None)
        self.functions['export'](OUTPUT / 'explicit-uv.glb', [mapped, plain])
        self.assertEqual(mapped.data.uv_layers.active.name, 'ChosenUV')
        self.assertEqual(len(plain.data.uv_layers), 0)

    def test_player_material_batch_keeps_independent_cabin_controls_and_display(self):
        def empty(name,parent=None,role=None):
            obj=bpy.data.objects.new(name,None);bpy.context.scene.collection.objects.link(obj);obj.parent=parent
            if role:obj['native_cockpit_role']=role
            return obj
        root=empty('Aurora_S1');cabin=empty('Cockpit',root)
        pedal=empty('Pedal pivot',cabin,'pedal_brake');display=empty('Digital display',cabin,'cluster_screen')
        self.quad('Actual pedal',pedal,uv=True)
        self.quad('Actual display',display,uv=True).location.z=.2
        self.functions['batch'](root,False)
        self.assertEqual(len([o for o in pedal.children_recursive if o.type=='MESH']),1,'Pedal must retain its own moving geometry after batching')
        self.assertEqual(len([o for o in display.children_recursive if o.type=='MESH']),1,'Display must retain an isolated texture surface')

    def test_detached_brakes_retain_steering_and_spin_parents_without_tyre_meshes(self):
        def empty(name,parent=None):
            obj=bpy.data.objects.new(name,None)
            bpy.context.scene.collection.objects.link(obj)
            obj.parent=parent
            return obj
        root=empty('Aurora_S1')
        steer=empty('wheel_fl',root)
        spin=empty('wheel_spin_fl',steer)
        rotor=self.quad('Actual brake rotor',spin)
        caliper=self.quad('Fixed brake caliper',steer)
        tyre=self.quad('Unselected tyre',spin)
        selected={rotor,caliper}
        self.functions['retain_assembly_parents'](selected,root)
        self.assertTrue({steer,spin,rotor,caliper}<=selected)
        self.assertNotIn(root,selected)
        self.assertNotIn(tyre,selected)
        for obj in selected:
            if obj.parent and obj.parent not in selected:
                transform=obj.matrix_world.copy()
                obj.parent=None
                obj.matrix_world=transform
        target=OUTPUT/'brake-hierarchy.glb'
        self.functions['export'](target,selected)
        data=target.read_bytes()
        length=struct.unpack_from('<I',data,12)[0]
        document=json.loads(data[20:20+length])
        nodes=document['nodes']
        lookup={node['name']:index for index,node in enumerate(nodes)}
        self.assertNotIn('Unselected tyre',lookup)
        self.assertIn(lookup['wheel_spin_fl'],nodes[lookup['wheel_fl']]['children'])
        self.assertIn(lookup['Actual brake rotor'],nodes[lookup['wheel_spin_fl']]['children'])
        self.assertIn(lookup['Fixed brake caliper'],nodes[lookup['wheel_fl']]['children'])


OUTPUT = Path(sys.argv[sys.argv.index('--output') + 1]) if '--output' in sys.argv else Path('D:/APEX-Art/Aurora-production/tangent-review/test')
if __name__ == '__main__':
    OUTPUT.mkdir(parents=True, exist_ok=True)
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(ExportTangentTests))
    if not result.wasSuccessful():
        raise RuntimeError('Blender export tangent regression failed')
