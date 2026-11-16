"""Freeze Blender/RNA-owned property views before removing or joining owners."""
from collections.abc import Mapping


def snapshot_properties(value):
    if hasattr(value,'to_dict'):
        return snapshot_properties(value.to_dict())
    if isinstance(value,Mapping):
        return {str(k):snapshot_properties(v)for k,v in value.items()}
    if hasattr(value,'to_list'):
        return snapshot_properties(value.to_list())
    if isinstance(value,(list,tuple)):
        return [snapshot_properties(v)for v in value]
    if value is None or isinstance(value,(str,int,float,bool)):
        return value
    raise TypeError('Unsupported asset property value: '+type(value).__name__)
