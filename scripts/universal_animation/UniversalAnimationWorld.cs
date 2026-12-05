using Godot;
using System;
using System.Collections.Generic;
using System.Linq;

namespace CollegeSimulator.UniversalAnimation;

// Actual 3D Godot world, separate from gameplay. Geometry is constructed once
// per compiled program; transforms and material values update during seeking.
public sealed class UniversalAnimationWorld
{
    private sealed record Entry(Node3D Node,MeshInstance3D? Visual,StandardMaterial3D? Material,Mesh? Solid,Mesh? Wire,Light3D? Light,Camera3D? Camera);
    private readonly Dictionary<string,Entry> _entries=new(StringComparer.Ordinal);
    private readonly Dictionary<string,Mesh> _primitives=new(StringComparer.Ordinal);
    private readonly SubViewport _viewport;
    private Node3D? _root;
    private readonly Camera3D _defaultCamera;
    public readonly List<string> Diagnostics=new();
    public int MeshCount=>_entries.Values.Count(e=>e.Visual!=null);
    public int InstanceCount=>_entries.Count;
    public UniversalAnimationWorld(SubViewport viewport)
    {
        _viewport=viewport;viewport.OwnWorld3D=true;viewport.TransparentBg=false;
        var environment=new WorldEnvironment{Environment=new Godot.Environment
        {
            BackgroundMode=Godot.Environment.BGMode.Color,BackgroundColor=new Color("#0d1929"),
            AmbientLightSource=Godot.Environment.AmbientSource.Color,AmbientLightColor=new Color("#c9dcf5"),AmbientLightEnergy=.65f
        }};
        viewport.AddChild(environment);
        var key=new DirectionalLight3D{RotationDegrees=new Vector3(-45,-35,0),LightEnergy=1.25f,ShadowEnabled=true};
        viewport.AddChild(key);
        var fill=new DirectionalLight3D{RotationDegrees=new Vector3(25,140,0),LightEnergy=.45f};viewport.AddChild(fill);
        _defaultCamera=new Camera3D{Position=new Vector3(8,5,10),Projection=Camera3D.ProjectionType.Orthogonal,Size=11,Current=true};
        viewport.AddChild(_defaultCamera);_defaultCamera.LookAt(Vector3.Zero);
    }
    public void Rebuild(AnimationRuntime? runtime)
    {
        if(_root!=null){_root.Visible=false;_root.QueueFree();}
        _entries.Clear();Diagnostics.Clear();_root=new Node3D{Name="ProceduralWorld"};_viewport.AddChild(_root);
        if(runtime==null){_defaultCamera.Current=true;return;}
        foreach(var o in runtime.Program.Objects.Values.Where(o=>AnimationSchema.Kinds[o.Kind].Space=="3d"))
        {
            var node=new Node3D{Name=o.Id};MeshInstance3D? visual=null;StandardMaterial3D? material=null;
            Mesh? solid=null,wire=null;Light3D? light=null;Camera3D? camera=null;
            try
            {
                if(o.Kind=="camera"){camera=new Camera3D();node.AddChild(camera);}
                else if(o.Kind=="light")
                {
                    light=o.Text["mode"] switch{"directional"=>new DirectionalLight3D(),"spot"=>new SpotLight3D(),_=>new OmniLight3D()};
                    node.AddChild(light);
                }
                else if(o.Kind!="group3")
                {
                    solid=runtime.Program.Geometry.TryGetValue(o.Id,out var geometry)?BuildMesh(geometry):Primitive(o.Kind);
                    if(solid!=null)
                    {
                        bool wantsWire=o.Numbers["wireframe"]>.5||runtime.Program.Bindings.Any(b=>b.Target==o.Id+".wireframe")||runtime.Program.Tracks.Any(t=>t.Target==o.Id+".wireframe");
                        if(wantsWire)wire=BuildWire(solid);
                        material=new StandardMaterial3D{CullMode=BaseMaterial3D.CullModeEnum.Disabled};
                        visual=new MeshInstance3D{Mesh=solid,MaterialOverride=material};node.AddChild(visual);
                    }
                }
            }
            catch(Exception ex) when(ex is ArgumentException or ArithmeticException or InvalidOperationException){Diagnostics.Add(o.Id+": "+ex.Message);}
            _entries.Add(o.Id,new(node,visual,material,solid,wire,light,camera));
        }
        // Parents must already be in the tree, but source order need not be
        // topological. Recursion is bounded by the compiler's hierarchy limit.
        void Attach(string id)
        {
            var entry=_entries[id];if(entry.Node.GetParent()!=null)return;
            string parent=runtime.Program.Objects[id].Text["parent"];
            if(parent=="")_root!.AddChild(entry.Node);
            else{Attach(parent);_entries[parent].Node.AddChild(entry.Node);}
        }
        foreach(var id in _entries.Keys)Attach(id);
        Present(runtime);
    }
    private Mesh Primitive(string kind)
    {
        if(_primitives.TryGetValue(kind,out var cached))return cached;
        Mesh mesh=kind switch
        {
            "box"=>new BoxMesh{Size=Vector3.One},
            "sphere"=>new SphereMesh{Radius=.5f,Height=1,RadialSegments=24,Rings=12},
            "cylinder"=>new CylinderMesh{TopRadius=.5f,BottomRadius=.5f,Height=1,RadialSegments=24,Rings=1},
            "cone"=>new CylinderMesh{TopRadius=0,BottomRadius=.5f,Height=1,RadialSegments=24,Rings=1},
            "capsule"=>new CapsuleMesh{Radius=.5f,Height=2,RadialSegments=24,Rings=8},
            "torus"=>new TorusMesh{InnerRadius=.3f,OuterRadius=.5f,Rings=24,RingSegments=12},
            _=>throw new ArgumentException("Unsupported solid kind "+kind)
        };
        _primitives[kind]=mesh;return mesh;
    }
    private static ArrayMesh BuildMesh(ProceduralGeometry.MeshData data,ArrayMesh? reuse=null)
    {
        Vector3[] vertices=data.Vertices.Select(v=>new Vector3(v.X,v.Y,v.Z)).ToArray();
        var normals=new Vector3[vertices.Length];var indices=new List<int>();
        for(int i=0;i<data.Triangles.Length;i+=3)
        {
            int a=data.Triangles[i],b=data.Triangles[i+1],c=data.Triangles[i+2];
            Vector3 normal=(vertices[b]-vertices[a]).Cross(vertices[c]-vertices[a]);
            if(normal.LengthSquared()<1e-12f)continue;
            normals[a]+=normal;normals[b]+=normal;normals[c]+=normal;
            // The public mesh format is counterclockwise when viewed from the
            // outside; Godot's front faces use clockwise winding.
            indices.AddRange(new[]{a,c,b});
        }
        if(indices.Count==0)throw new ArgumentException("Mesh contains no nondegenerate triangles");
        for(int i=0;i<normals.Length;i++)normals[i]=normals[i].LengthSquared()>1e-12f?normals[i].Normalized():Vector3.Up;
        var arrays=new Godot.Collections.Array();arrays.Resize((int)Mesh.ArrayType.Max);
        arrays[(int)Mesh.ArrayType.Vertex]=vertices;arrays[(int)Mesh.ArrayType.Normal]=normals;
        arrays[(int)Mesh.ArrayType.Index]=indices.ToArray();
        arrays[(int)Mesh.ArrayType.TexUV]=vertices.Select(v=>new Vector2(v.X,v.Z)).ToArray();
        var mesh=reuse??new ArrayMesh();mesh.ClearSurfaces();mesh.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles,arrays);return mesh;
    }
    private static Mesh BuildWire(Mesh mesh,ArrayMesh? reuse=null)
    {
        var arrays=mesh.SurfaceGetArrays(0);
        var vertices=arrays[(int)Mesh.ArrayType.Vertex].AsVector3Array();
        var triangles=arrays[(int)Mesh.ArrayType.Index].AsInt32Array();
        if(triangles.Length==0)triangles=Enumerable.Range(0,vertices.Length).ToArray();
        var edges=new HashSet<(int,int)>();var lines=new List<int>();
        void Edge(int a,int b){if(a>b)(a,b)=(b,a);if(edges.Add((a,b))){lines.Add(a);lines.Add(b);}}
        for(int i=0;i+2<triangles.Length;i+=3){Edge(triangles[i],triangles[i+1]);Edge(triangles[i+1],triangles[i+2]);Edge(triangles[i+2],triangles[i]);}
        var data=new Godot.Collections.Array();data.Resize((int)Mesh.ArrayType.Max);
        data[(int)Mesh.ArrayType.Vertex]=vertices;data[(int)Mesh.ArrayType.Index]=lines.ToArray();
        var wire=reuse??new ArrayMesh();wire.ClearSurfaces();wire.AddSurfaceFromArrays(Mesh.PrimitiveType.Lines,data);return wire;
    }
    public Camera3D? CameraFor(string id)=>_entries.TryGetValue(id,out var entry)?entry.Camera:null;
    public Node3D? NodeFor(string id)=>_entries.TryGetValue(id,out var e)?e.Node:null;
    public void Present(AnimationRuntime runtime)
    {
        Camera3D? chosen=null;
        var transforms=new Dictionary<string,double>();
        double ScaleBudget(string id)
        {
            if(transforms.TryGetValue(id,out var value))return value;
            string parent=runtime.Program.Objects[id].Text["parent"];
            value=runtime.Property(id,"scale")*Math.Max(runtime.Property(id,"sx"),Math.Max(runtime.Property(id,"sy"),runtime.Property(id,"sz")));
            if(parent!="")value*=ScaleBudget(parent);
            transforms[id]=value;return value;
        }
        foreach(var (id,e) in _entries)
        {
            var o=runtime.Program.Objects[id];float P(string k)=>(float)runtime.Property(id,k);
            var visible=runtime.Visibility(id);bool safe=ScaleBudget(id)<=10000&&!o.Numbers.Keys.Any(k=>runtime.Invalid.Contains(id+"."+k));
            bool show=visible.Visible&&visible.Alpha>.001&&safe;
            e.Node.Visible=show;if(!safe)continue;
            e.Node.Position=new Vector3(P("x"),P("y"),P("z"));
            e.Node.RotationDegrees=new Vector3(P("rx"),P("ry"),P("rotation"));
            e.Node.Scale=new Vector3(P("sx"),P("sy"),P("sz"))*P("scale");
            if(!show)continue;
            Color color=new(P("red"),P("green"),P("blue"),(float)visible.Alpha);
            if(e.Visual!=null&&e.Material!=null)
            {
                if(runtime.Program.Deformations.ContainsKey(id))
                {
                    var dynamicMesh=runtime.DeformedMesh(id);
                    if(dynamicMesh==null){e.Visual.Visible=false;continue;}
                    try
                    {
                        BuildMesh(dynamicMesh,(ArrayMesh)e.Solid!);
                        if(e.Wire is ArrayMesh wireMesh)BuildWire(e.Solid!,wireMesh);
                    }
                    catch(Exception ex) when(ex is ArgumentException or ArithmeticException or InvalidOperationException)
                    {e.Visual.Visible=false;if(Diagnostics.Count<64)Diagnostics.Add(id+": "+ex.Message);continue;}
                }
                e.Visual.Visible=true;
                var size=o.Kind switch
                {
                    "box"=>new Vector3(P("width"),P("height"),P("depth")),
                    "sphere"=>Vector3.One*P("radius")*2,
                    "cylinder" or "cone"=>new Vector3(P("radius")*2,P("height"),P("radius")*2),
                    "capsule"=>new Vector3(P("radius")*2,P("height")/2,P("radius")*2),
                    "torus"=>Vector3.One*P("radius")*2,
                    _=>Vector3.One
                };
                e.Visual.Scale=size;
                bool wire=P("wireframe")>.5&&e.Wire!=null;
                e.Visual.Mesh=wire?e.Wire:e.Solid;
                e.Material.AlbedoColor=color;
                e.Material.Transparency=visible.Alpha<.999?BaseMaterial3D.TransparencyEnum.Alpha:BaseMaterial3D.TransparencyEnum.Disabled;
                e.Material.Metallic=P("metallic");e.Material.Roughness=P("roughness");
                e.Material.ShadingMode=wire?BaseMaterial3D.ShadingModeEnum.Unshaded:BaseMaterial3D.ShadingModeEnum.PerPixel;
                e.Material.EmissionEnabled=P("emission")>0;e.Material.Emission=color;e.Material.EmissionEnergyMultiplier=P("emission");
            }
            if(e.Light!=null)
            {
                e.Light.LightColor=color;e.Light.LightEnergy=P("energy")*(float)visible.Alpha;
                if(e.Light is OmniLight3D omni)omni.OmniRange=P("range");
                if(e.Light is SpotLight3D spot)spot.SpotRange=P("range");
            }
        }
        // LookAt after every parent transform has been applied.
        foreach(var (id,e) in _entries)
        {
            if(e.Camera==null||!e.Node.Visible)continue;
            float P(string k)=>(float)runtime.Property(id,k);
            var target=new Vector3(P("target_x"),P("target_y"),P("target_z"));
            var delta=target-e.Camera.GlobalPosition;if(delta.LengthSquared()<.000001f)continue;
            var up=Math.Abs(delta.Normalized().Dot(Vector3.Up))>.999f?Vector3.Forward:Vector3.Up;
            e.Camera.LookAt(target,up);
            e.Camera.Fov=P("fov");e.Camera.Projection=P("orthographic")>.5?Camera3D.ProjectionType.Orthogonal:Camera3D.ProjectionType.Perspective;e.Camera.Size=P("size");
            if(P("main")>.5)chosen??=e.Camera;
        }
        (chosen??_defaultCamera).Current=true;
        UpdateProjections(runtime);
    }
    public void UpdateProjections(AnimationRuntime runtime)
    {
        var camera=_viewport.GetCamera3D();var size=_viewport.Size;
        var origins=new Dictionary<string,System.Numerics.Vector2>();
        if(camera!=null&&size.X>0&&size.Y>0)
            foreach(var obj in runtime.Program.Objects.Values.Where(o=>o.Kind=="projected"))
            {
                if(!_entries.TryGetValue(obj.Text["target"],out var target))continue;
                var point=target.Node.GlobalPosition;
                if(!point.IsFinite()||camera.IsPositionBehind(point))continue;
                var projected=camera.UnprojectPosition(point);
                origins[obj.Id]=new(projected.X*1280/size.X,projected.Y*720/size.Y);
            }
        runtime.SetProjections(origins);
    }
}
