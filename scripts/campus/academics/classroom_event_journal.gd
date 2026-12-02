extends RefCounted
## Detached append-only writer. The bounded inspector ring is never the source
## of a complete export. Only already sanitized event dictionaries enter here.
const MAX_PENDING:=4096
# Conservative serialized-size estimate for the waiting queue. The writer may
# simultaneously own one detached batch of at most this size; Variant/container
# allocation overhead is separate from this budget.
const MAX_PENDING_BYTES:=16*1024*1024
var path:=""
var index_path:=""
var _thread: Thread
var _mutex:=Mutex.new()
var _wake:=Semaphore.new()
var _pending: Array[Dictionary]=[]
var _pending_bytes:=0
var _submitted:=0
var _written:=0
var _failed:=0
var _bytes:=0
var _error:=""
var _stopping:=false

func start(file_path: String,existing_count: int=0) -> Error:
	path=ProjectSettings.globalize_path(file_path)
	index_path=path+".index"
	_submitted=existing_count
	_written=existing_count
	var error:=DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error!=OK:return error
	_thread=Thread.new()
	error=_thread.start(_run)
	if error!=OK:_thread=null
	return error

func append(event: Dictionary,estimated_bytes: int) -> bool:
	_mutex.lock()
	if _stopping or _thread==null or _pending.size()>=MAX_PENDING or estimated_bytes<0 or _pending_bytes+estimated_bytes>MAX_PENDING_BYTES:
		_error="Event journal queue unavailable or full."
		_mutex.unlock()
		return false
	var notify:=_pending.is_empty()
	_pending.append(event)
	_pending_bytes+=estimated_bytes
	_submitted+=1
	_mutex.unlock()
	if notify:_wake.post()
	return true

func state() -> Dictionary:
	_mutex.lock()
	var value:={"submitted":_submitted,"written":_written,"failed":_failed,"bytes":_bytes,"pending":_pending.size(),"pending_bytes":_pending_bytes,"error":_error}
	_mutex.unlock()
	return value

func wait_through(count: int) -> bool:
	var deadline:=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		var progress:=state()
		if int(progress.written)+int(progress.failed)>=count:return int(progress.failed)==0
		OS.delay_usec(1000)
	return false

func close() -> void:
	_mutex.lock()
	_stopping=true
	_mutex.unlock()
	_wake.post()
	if _thread!=null:
		_thread.wait_to_finish()
		_thread=null

func _run() -> void:
	var file:=FileAccess.open(path,FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	var index:=FileAccess.open(index_path,FileAccess.READ_WRITE if FileAccess.file_exists(index_path) else FileAccess.WRITE)
	var writable:=file!=null and index!=null
	if writable:
		file.seek_end();index.seek_end()
		_mutex.lock();_bytes=file.get_length();_mutex.unlock()
	if not writable:
		_mutex.lock();_error="Unable to open diagnostic journal: "+error_string(FileAccess.get_open_error());_mutex.unlock()
	while true:
		_wake.wait()
		_mutex.lock()
		var batch:=_pending
		_pending=[]
		_pending_bytes=0
		var stopping:=_stopping
		_mutex.unlock()
		var written:=0
		var failed:=0
		var bytes:=0
		for event: Dictionary in batch:
			if not writable:failed+=1;continue
			var line:=(JSON.stringify(event)+"\n").to_utf8_buffer()
			var offset:=file.get_position()
			file.store_buffer(line)
			index.store_64(offset)
			if file.get_error()!=OK or index.get_error()!=OK:
				writable=false;failed+=1
			else:written+=1;bytes+=line.size()
		if writable and not batch.is_empty():
			file.flush();index.flush()
			if file.get_error()!=OK or index.get_error()!=OK:
				writable=false;failed+=written;written=0;bytes=0
		_mutex.lock()
		_written+=written;_failed+=failed;_bytes+=bytes
		if failed>0 and _error.is_empty():_error="Diagnostic journal write or flush failed."
		_mutex.unlock()
		if stopping:break
	if file!=null:file.close()
	if index!=null:index.close()
