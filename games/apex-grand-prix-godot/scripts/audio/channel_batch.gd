extends RefCounted
## Pure PCM work only. One owner per generator and per destination, joined
## before the caller can change parameters or publish any samples. No scene
## objects or AudioServer calls ever cross to the worker pool.

class Channel:
	var generator:RefCounted
	var blocks:Array[PackedVector2Array]=[]
	var due:=0

	func _init(source:RefCounted):
		generator=source

	func render()->void:
		for i in due:
			# Generators reuse their output for the next block.
			var pcm:PackedVector2Array=generator.render_block()
			blocks[i]=pcm.duplicate() if i+1<due else pcm

var lanes:Array[Channel]=[]
var jobs:=PackedInt32Array()
var workers:=1

func _init(sources:Array):
	for source:RefCounted in sources:lanes.append(Channel.new(source))
	jobs.resize(lanes.size())
	workers=clampi(OS.get_processor_count()/2,1,5)

func _run(index:int)->void:
	lanes[jobs[index]].render()

func fill(counts:PackedInt32Array)->bool:
	var n:=0
	for i in lanes.size():
		if counts[i]<=0:continue
		var lane:=lanes[i]
		lane.due=counts[i]
		if lane.blocks.size()<lane.due:lane.blocks.resize(lane.due)
		jobs[n]=i
		n+=1
	if n<2 or workers<2:return false
	var group:=WorkerThreadPool.add_group_task(_run,n,mini(n,workers),true,"Mix vehicle channels")
	WorkerThreadPool.wait_for_group_task_completion(group)
	return true

func take(channel:int,remaining:int)->PackedVector2Array:
	var lane:=lanes[channel]
	var slot:=lane.due-remaining
	var block:=lane.blocks[slot]
	lane.blocks[slot]=PackedVector2Array()
	return block
