extends RefCounted
## Projection of the authoritative tire-contact pages onto the two existing
## landscape textures. Only the current 16x16 window can be addressed. No GPU
## result feeds the driveline, collision or networking code.
const Ruts=preload("res://scripts/roam/ruts.gd")
const SLOTS:=256
const HEAD:=SLOTS*4
const PAGE:=Ruts.MAX_BYTES
const USAGE:=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
const HEIGHT_FORMAT:=RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
const MARK_FORMAT:=RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM

# One command is a destination slot in the low byte, then a 1-based page
# number. Page zero clears the slot. CPU layout is Ruts.FIELDS:
# [height,rut,pack,loose] [wet,flux,flow,stamp] [axis,cos,sin,print].
const UNPACK:="""
#version 450
layout(local_size_x=8,local_size_y=8,local_size_z=1) in;
layout(set=0,binding=0,std430) readonly buffer Tiles {
	uint commands[256];
	vec4 cells[];
} src;
layout(set=0,binding=1,rgba16f) uniform writeonly image2D relief;
layout(set=0,binding=2,rgba8) uniform writeonly image2D tread;
layout(push_constant,std430) uniform Batch {float time; float count; float pad0; float pad1;} batch;
void main(){
	uvec3 id=gl_GlobalInvocationID;
	if(id.z>=uint(batch.count) || id.x>=32u || id.y>=32u) return;
	uint cmd=src.commands[id.z];
	ivec2 pixel=ivec2(cmd & 15u,(cmd>>4u)&15u)*32 + ivec2(id.xy);
	uint page=cmd>>8u;
	vec4 bed=vec4(0.),printout=vec4(0.);
	if(page!=0u){
		uint k=((page-1u)*1024u+id.y*32u+id.x)*3u;
		vec4 a=src.cells[k], b=src.cells[k+1u], c=src.cells[k+2u];
		if(b.w!=0.){
			float settling=1.-exp(-max(0.,batch.time-b.w)*1.32);
			bed=vec4(a.x+b.z*settling,a.z,a.w,min(1.,b.x+b.y*.35));
			if(c.w>0.) printout=floor(c*255.+.5)/255.;
		}
	}
	imageStore(relief,pixel,bed);
	imageStore(tread,pixel,printout);
}
"""

# Main-thread state. Pending changes are coalesced by physical slot so a
# departing page and its replacement never write the same texel concurrently.
var relief:=Texture2DRD.new()
var tread:=Texture2DRD.new()
var pending:Dictionary={}
var ready:=false
var closed:=false
var failure:=""
var transfers:=0
var bytes_sent:=0
var diagnostic:=false

# RD handles belong exclusively to the rendering thread.
var _device:RenderingDevice
var _shader:=RID()
var _pipeline:=RID()
var _source:=RID()
var _set:=RID()
var _bed:=RID()
var _mark:=RID()
var _capacity:=0
var _retired:=false

func prepare(measure:=false) -> void:
	diagnostic=measure
	if Ruts.SIZE!=32 or Ruts.FIELDS!=12 or Ruts.STAMP!=7 or Ruts.PRINT!=11:
		failure="layout"
		return
	RenderingServer.call_on_render_thread(_prepare_rd)

func _finish(reason:String) -> void:
	if closed:return
	failure=reason
	ready=reason.is_empty()
	if diagnostic:print("RUT ATLAS ", "ready" if ready else "CPU ("+reason+")")

func put(origin:Vector2i,page:Ruts.Page=null) -> void:
	var index:=(origin.x>>5)+((origin.y>>5)<<4)
	pending[index]=page

func publish(now:float) -> int:
	if not ready or pending.is_empty():return 0
	var packet:=PackedByteArray()
	packet.resize(HEAD)
	var count:=0
	var slot:=0
	for key:int in pending:
		var page:Ruts.Page=pending[key]
		var command:=key
		if page and page.a.size()*4==PAGE:
			packet.append_array(page.a.to_byte_array())
			count+=1
			command|=count<<8
		packet.encode_u32(slot*4,command)
		slot+=1
	pending.clear()
	var params:=PackedFloat32Array([now,float(slot),0.,0.]).to_byte_array()
	transfers+=1
	bytes_sent+=packet.size()
	RenderingServer.call_on_render_thread(_publish_rd.bind(packet,params,slot))
	return packet.size()

func close() -> void:
	if closed:return
	closed=true
	ready=false
	pending.clear()
	RenderingServer.call_on_render_thread(_release_rd)

func _texture(fmt:RenderingDevice.DataFormat) -> RID:
	var tf:=RDTextureFormat.new()
	tf.width=512
	tf.height=512
	tf.format=fmt
	tf.usage_bits=USAGE
	var handle:=_device.texture_create(tf,RDTextureView.new())
	if handle.is_valid():
		_device.texture_clear(handle,Color(0,0,0,0),0,1,0,1)
	return handle

func _bind(kind:RenderingDevice.UniformType,index:int,handle:RID) -> RDUniform:
	var u:=RDUniform.new()
	u.uniform_type=kind
	u.binding=index
	u.add_id(handle)
	return u

func _reserve(n:int) -> bool:
	if n<=_capacity:return true
	var new_cap:=mini(SLOTS,nearest_po2(maxi(n,8)))
	var upload:=_device.storage_buffer_create(HEAD+PAGE*new_cap)
	if not upload.is_valid():return false
	var resources:Array[RDUniform]=[
		_bind(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,0,upload),
		_bind(RenderingDevice.UNIFORM_TYPE_IMAGE,1,_bed),
		_bind(RenderingDevice.UNIFORM_TYPE_IMAGE,2,_mark)]
	var bindings:=_device.uniform_set_create(resources,_shader,0)
	if not bindings.is_valid():
		_device.free_rid(upload)
		return false
	if _set.is_valid():_device.free_rid(_set)
	if _source.is_valid():_device.free_rid(_source)
	_source=upload
	_set=bindings
	_capacity=new_cap
	return true

func _prepare_rd() -> void:
	_device=RenderingServer.get_rendering_device()
	if not _device:
		_finish.call_deferred("device")
		return
	for fmt in [HEIGHT_FORMAT,MARK_FORMAT]:
		if not _device.texture_is_format_supported_for_usage(fmt,USAGE):
			_finish.call_deferred("storage format")
			return
	var code:=RDShaderSource.new()
	code.source_compute=UNPACK
	var spv:=_device.shader_compile_spirv_from_source(code)
	if not spv or not spv.compile_error_compute.is_empty():
		_finish.call_deferred("tile shader")
		return
	_shader=_device.shader_create_from_spirv(spv,"MOTERRAIN / 32x32 contact tiles")
	if _shader.is_valid():
		_pipeline=_device.compute_pipeline_create(_shader)
	if _pipeline.is_valid():
		_bed=_texture(HEIGHT_FORMAT)
		_mark=_texture(MARK_FORMAT)
	if not _bed.is_valid() or not _mark.is_valid() or not _reserve(8):
		_release_rd()
		_finish.call_deferred("allocation")
		return
	relief.texture_rd_rid=_bed
	tread.texture_rd_rid=_mark
	_finish.call_deferred("")

func _publish_rd(packet:PackedByteArray,params:PackedByteArray,n:int) -> void:
	if _retired:return
	var pages:=(packet.size()-HEAD)/PAGE
	if n>SLOTS or pages>SLOTS or not _reserve(pages):
		_finish.call_deferred("overflow")
		return
	if _device.buffer_update(_source,0,packet.size(),packet)!=OK:
		_finish.call_deferred("upload")
		return
	var list:=_device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list,_pipeline)
	_device.compute_list_bind_uniform_set(list,_set,0)
	_device.compute_list_set_push_constant(list,params,params.size())
	_device.compute_list_dispatch(list,4,4,n)
	_device.compute_list_end()
	# The main device owns submission and barriers to the material reads.
	# No device sync or readback on the driving path.

func _release_rd() -> void:
	if _retired:return
	_retired=true
	if not _device:return
	if _set.is_valid():_device.free_rid(_set)
	if relief.texture_rd_rid.is_valid():relief.texture_rd_rid=RID()
	if tread.texture_rd_rid.is_valid():tread.texture_rd_rid=RID()
	for handle:RID in [_pipeline,_shader,_source,_bed,_mark]:
		if handle.is_valid():_device.free_rid(handle)
