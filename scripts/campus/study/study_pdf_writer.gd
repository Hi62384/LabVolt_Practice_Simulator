extends RefCounted
## Streaming raster PDF writer. Only one page image is retained by the caller.
## Publish a complete file through a sibling temporary file; never truncate an
## existing destination if rendering or writing fails.
var _file: FileAccess
var _destination := ""
var _temporary := ""
var _offsets := PackedInt64Array()
var _expected := 0
var _written := 0

func begin(destination: String, count: int) -> bool:
	abort()
	if count < 1 or count > 100 or destination.get_extension().to_lower() != "pdf":
		return false
	_destination=ProjectSettings.globalize_path(destination)
	_temporary=_destination+".labvolt-"+Crypto.new().generate_random_bytes(8).hex_encode()+".tmp"
	_file=FileAccess.open(_temporary,FileAccess.WRITE)
	if _file==null:
		abort()
		return false
	_expected=count
	_written=0
	_offsets.resize(3+count*3)
	_file.store_string("%PDF-1.4\n")
	_file.store_buffer(PackedByteArray([37,226,227,207,211,10]))
	_object(1,"<< /Type /Catalog /Pages 2 0 R >>")
	var children := ""
	for index in range(count):
		children+="%d 0 R "%(3+index*3)
	_object(2,"<< /Type /Pages /Count %d /Kids [%s] >>"%[count,children])
	return _file.get_error()==OK

func append_page(image: Image) -> bool:
	if _file==null or _written>=_expected or image==null or image.is_empty():
		return false
	var rgb := image.duplicate() as Image
	rgb.convert(Image.FORMAT_RGB8)
	var jpeg := rgb.save_jpg_to_buffer(0.96)
	if jpeg.is_empty():
		return false
	var page_id := 3+_written*3
	var width := 595.0
	var height := width*float(rgb.get_height())/float(rgb.get_width())
	_object(page_id,"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.4f %.4f] /Resources << /XObject << /Im0 %d 0 R >> >> /Contents %d 0 R >>"%[width,height,page_id+2,page_id+1])
	var commands := ("q\n%.4f 0 0 %.4f 0 0 cm\n/Im0 Do\nQ\n"%[width,height]).to_utf8_buffer()
	_stream(page_id+1,"",commands)
	_stream(page_id+2,"/Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode "%[rgb.get_width(),rgb.get_height()],jpeg)
	_written+=1
	return _file.get_error()==OK

func finish() -> bool:
	if _file==null or _written!=_expected:
		abort()
		return false
	var xref := _file.get_position()
	_file.store_string("xref\n0 %d\n0000000000 65535 f \n"%_offsets.size())
	for index in range(1,_offsets.size()):
		_file.store_string("%010d 00000 n \n"%_offsets[index])
	_file.store_string("trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n"%[_offsets.size(),xref])
	_file.flush()
	var ok := _file.get_error()==OK
	_file.close()
	_file=null
	if ok:
		ok=DirAccess.rename_absolute(_temporary,_destination)==OK
	if not ok:
		abort()
		return false
	_temporary=""
	_destination=""
	_expected=0
	_written=0
	return true

func abort() -> void:
	if _file!=null:
		_file.close()
		_file=null
	if not _temporary.is_empty() and FileAccess.file_exists(_temporary):
		DirAccess.remove_absolute(_temporary)
	_temporary=""
	_destination=""
	_expected=0
	_written=0

func _object(id: int, body: String) -> void:
	_offsets[id]=_file.get_position()
	_file.store_string("%d 0 obj\n%s\nendobj\n"%[id,body])

func _stream(id: int, attributes: String, data: PackedByteArray) -> void:
	_offsets[id]=_file.get_position()
	_file.store_string("%d 0 obj\n<< %s/Length %d >>\nstream\n"%[id,attributes,data.size()])
	_file.store_buffer(data)
	_file.store_string("\nendstream\nendobj\n")
