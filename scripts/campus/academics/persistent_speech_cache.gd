extends RefCounted
## Host-only PCM cache. No dialogue text, prompt, account or credential in
## the index. Exact performance hashes, atomic writes and checksums.
const MAGIC:=0x4c565331
const MAX_PCM:=16000000
const MAX_BYTES:=256000000
const MAX_ENTRIES:=1024
const HEADER_SIZE:=48
var directory: String
var byte_limit: int
var entry_limit: int
var index: Dictionary={}
var bytes:=0
var hits:=0
var misses:=0
var corrupt:=0
var loaded:=false

func _init(path: String="user://speech_cache_v1",max_bytes: int=MAX_BYTES,max_entries: int=MAX_ENTRIES) -> void:
	directory=ProjectSettings.globalize_path(path)
	byte_limit=maxi(0,max_bytes)
	entry_limit=maxi(0,max_entries)

static func _valid_key(key: String) -> bool:
	return key.length()==64 and key==key.to_lower() and key.is_valid_hex_number(false)

func _path(key: String) -> String:
	return directory.path_join(key+".pcm")

static func _checksum(data: PackedByteArray) -> PackedByteArray:
	var context:=HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return context.finish()

func _scan() -> void:
	if loaded:return
	loaded=true
	if DirAccess.make_dir_recursive_absolute(directory)!=OK:return
	for filename: String in DirAccess.get_files_at(directory):
		if not filename.ends_with(".pcm"):continue
		var key:=filename.trim_suffix(".pcm")
		if not _valid_key(key):continue
		var path:=_path(key)
		var f:=FileAccess.open(path,FileAccess.READ)
		if f==null:continue
		var size:=f.get_length()
		f.close()
		if size<HEADER_SIZE+2 or size>HEADER_SIZE+MAX_PCM:
			DirAccess.remove_absolute(path)
			continue
		index[key]={"size":size,"used":FileAccess.get_modified_time(path)}
		bytes+=size
	_trim()

func _remove(key: String) -> void:
	if not index.has(key):return
	var path:=_path(key)
	if FileAccess.file_exists(path) and DirAccess.remove_absolute(path)!=OK:return
	bytes-=int(index[key].size)
	index.erase(key)

func _trim() -> void:
	if bytes<=byte_limit and index.size()<=entry_limit:return
	var keys:=index.keys()
	keys.sort_custom(func(a,b):return int(index[a].used)<int(index[b].used))
	for key: String in keys:
		if bytes<=byte_limit and index.size()<=entry_limit:break
		_remove(key)

func _invalid(key: String) -> AudioStreamWAV:
	corrupt+=1
	misses+=1
	_remove(key)
	return null

func lookup(key: String) -> AudioStreamWAV:
	if not _valid_key(key):return null
	_scan()
	if not index.has(key):
		misses+=1
		return null
	var f:=FileAccess.open(_path(key),FileAccess.READ)
	if f==null:return _invalid(key)
	var size:=f.get_length()
	if size<HEADER_SIZE+2 or size>HEADER_SIZE+MAX_PCM:
		f.close()
		return _invalid(key)
	var magic:=f.get_32()
	var rate:=f.get_32()
	var channels:=f.get_32()
	var length:=f.get_32()
	var expected:=f.get_buffer(32)
	if magic!=MAGIC or rate<8000 or rate>48000 or channels not in [1,2] or length<=0 or length>MAX_PCM or length%(channels*2)!=0 or size!=HEADER_SIZE+length:
		f.close()
		return _invalid(key)
	var data:=f.get_buffer(length)
	f.close()
	if data.size()!=length or _checksum(data)!=expected:return _invalid(key)
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=rate
	stream.stereo=channels==2
	stream.data=data
	index[key].used=int(Time.get_unix_time_from_system())
	hits+=1
	return stream

func store(key: String,stream: AudioStreamWAV) -> bool:
	if not _valid_key(key) or stream==null or stream.format!=AudioStreamWAV.FORMAT_16_BITS or stream.loop_mode!=AudioStreamWAV.LOOP_DISABLED or stream.mix_rate<8000 or stream.mix_rate>48000:return false
	var data:=stream.data
	var channels:=2 if stream.stereo else 1
	if data.is_empty() or data.size()>MAX_PCM or data.size()%(channels*2)!=0 or data.size()+HEADER_SIZE>byte_limit or entry_limit<=0:return false
	_scan()
	if index.has(key):return true
	var destination:=_path(key)
	var temporary:=destination+"."+Crypto.new().generate_random_bytes(8).hex_encode()+".tmp"
	var f:=FileAccess.open(temporary,FileAccess.WRITE)
	if f==null:return false
	f.store_32(MAGIC)
	f.store_32(stream.mix_rate)
	f.store_32(channels)
	f.store_32(data.size())
	f.store_buffer(_checksum(data))
	f.store_buffer(data)
	f.flush()
	var write_error:=f.get_error()
	f.close()
	if write_error!=OK or DirAccess.rename_absolute(temporary,destination)!=OK:
		DirAccess.remove_absolute(temporary)
		return false
	var size:=data.size()+HEADER_SIZE
	index[key]={"size":size,"used":int(Time.get_unix_time_from_system())}
	bytes+=size
	_trim()
	return index.has(key)

func clear() -> void:
	_scan()
	for key: String in index.keys():_remove(key)

func diagnostics() -> Dictionary:
	return {"entries":index.size(),"bytes":bytes,"byte_limit":byte_limit,"entry_limit":entry_limit,"hits":hits,"misses":misses,"corrupt_entries":corrupt}
