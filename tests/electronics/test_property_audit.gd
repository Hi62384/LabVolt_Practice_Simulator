extends SceneTree
const Catalog=preload("res://scripts/electronics_catalog.gd")
const Values=preload("res://scripts/electronics/component_values/values.gd")
func _initialize()->void:
 var catalog:=Catalog.all();var seen:={};var checks:=0;var failures:=[]
 var rng:=RandomNumberGenerator.new();rng.seed=48971
 for index in 10000:
  var value:=rng.randf_range(1.0,9.999)*pow(10.0,rng.randi_range(-11,10))
  var encoded:=Values.parse(value);var decoded:=Values.parse(encoded.canonical)
  if not decoded.get("ok",false) or encoded.canonical!=decoded.canonical:failures.append("Numeric identity failed at "+str(value))
  checks+=1
 var timer:=Values.configure("timer555",{"vmin":8.0,"vmax":12.0,"driver":75.0},catalog)
 if not timer.ok:failures.append("Configured timer rejected")
 else:
  var timer_nodes:=["g","trig","out","reset","ctrl","threshold","discharge","vcc"]
  var timer_parts:=preload("res://scripts/device_models.gd").expand(timer.entry,"timer",timer_nodes,{},{},{"timer":{"powered":true,"q":true}})
  var powered_at_five:=preload("res://scripts/stateful_devices.gd").tick("timer555",timer_nodes,{"g":0.0,"vcc":5.0},{},.0005,timer_parts[0].config)
  if powered_at_five.get("powered",false):failures.append("Configured timer ignored supply rating")
  if not timer_parts.any(func(p):return str(p.id)=="timer/out2" and float(p.value)==75.0):failures.append("Configured timer ignored driver resistance")
  checks+=2
 var display:=Values.configure("hd44780",{"vmin":3.0,"vmax":4.0},catalog)
 if not display.ok:failures.append("Configured display rejected")
 else:
  var pins:=[]
  for index in 16:pins.append("p"+str(index))
  var expanded:=preload("res://scripts/device_models.gd").expand(display.entry,"lcd",pins,{})
  if float(expanded[0].vmin)!=3.0 or float(expanded[0].vmax)!=4.0:failures.append("Configured display ignored supply range")
  checks+=1
 for id in catalog:
  var entry:Dictionary=catalog[id];var kind:=str(entry.get("kind",""))
  var family:=str(entry.get("passive_family",""))
  var category:=kind+"/"+family+"/"+str(entry.get("worker_model",""))
  if seen.has(category):continue
  seen[category]=true
  var fields:=Values.fields(entry)
  var basic:=Values.configure(id,{},catalog)
  checks+=1
  if not basic.get("ok",false):failures.append(id+" default: "+str(basic));continue
  for key in fields:
   var spec:Dictionary=fields[key];var initial:=float(spec.default)
   var candidate:=initial*1.1 if initial!=0 else minf(float(spec.maximum),maxf(float(spec.minimum),1.0))
   candidate=clampf(candidate,float(spec.minimum),float(spec.maximum))
   if key in ["primary_turns","secondary_turns","steps"]:candidate=roundf(candidate)
   var settings:={};settings[str(key)]=candidate
   var chosen:=Values.configure(id,settings,catalog);checks+=1
   if not chosen.get("ok",false):failures.append(id+"/"+str(key)+": "+str(chosen));continue
   var restored:=Values.resolve(chosen.id,catalog);checks+=1
   if not restored.get("ok",false):
    var chunks:PackedStringArray=str(chosen.id).trim_prefix("cv1:").split(":");var decoded:={}
    if chunks.size()==2:
     for token in chunks[1].split(";"):
      var pair:=token.split("=");decoded[pair[0]]=pair[1]
    failures.append(id+"/"+str(key)+" roundtrip: "+str(chosen.id)+" -> "+str(Values.configure(chunks[0],decoded,catalog)))
 print("PROPERTY_AUDIT checks=",checks," families=",seen.size()," failures=",failures.size())
 for failure in failures:print("FAIL ",failure)
 quit(0 if failures.is_empty() else 1)
