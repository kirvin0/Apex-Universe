import sys
import unittest
from pathlib import Path
from types import MappingProxyType
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
try:
    from asset_metadata import snapshot_properties
except ImportError:
    snapshot_properties=None
try:
    import bpy
except ImportError:
    bpy=None


class MetadataTests(unittest.TestCase):
    def test_nested_views_are_detached_before_owner_is_destroyed(self):
        self.assertTrue(callable(snapshot_properties))
        source={'qa_edges':{'u0':[1,2,3]},'qa_role':'body_panel'}
        copied=snapshot_properties(MappingProxyType(source))
        source['qa_edges']['u0'].clear()
        self.assertEqual(copied,{'qa_edges':{'u0':[1,2,3]},'qa_role':'body_panel'})

    @unittest.skipUnless(bpy,'Actual Blender IDProperty lifetime regression')
    def test_snapshot_survives_removal_of_actual_blender_owner(self):
        source=bpy.data.objects.new('metadata lifetime fixture',None)
        source['qa_edges']={'u0':[0,1,2],'u1':[3,4,5]}
        copied=snapshot_properties(source['qa_edges'])
        bpy.data.objects.remove(source,do_unlink=True)
        target=bpy.data.objects.new('metadata retained target',None)
        target['qa_parts']={'0':{'qa_edges':copied}}
        self.assertEqual(target['qa_parts'].to_dict(),{'0':{'qa_edges':{'u0':[0,1,2],'u1':[3,4,5]}}})
        bpy.data.objects.remove(target,do_unlink=True)


if __name__=='__main__':unittest.main(argv=[__file__])
