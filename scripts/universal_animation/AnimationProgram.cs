using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace CollegeSimulator.UniversalAnimation;

// Versioned, closed command registry. No arbitrary Godot resource paths or
// dynamic engine calls are accepted from the program.
public static class AnimationSchema
{
    public sealed record Number(double Default,double Minimum,double Maximum);
    public sealed record Kind(string Space, IReadOnlyDictionary<string,Number> Numbers, IReadOnlyDictionary<string,string> Text);
    public sealed record Command(string Syntax,string Description);
    public static readonly IReadOnlyDictionary<string,Command> Commands = new Dictionary<string,Command>
    {
        ["duration"]=new("duration seconds","Set absolute timeline length"),
        ["var"]=new("var name number","Declare scalar variable"),
        ["state"]=new("state name initial","Declare a seekable numerical simulation state"),
        ["derive"]=new("derive state = expression","Define state derivative per second; can reference states, constants and t"),
        ["simstep"]=new("simstep seconds","Choose numerical integration timestep, bounded by duration and instruction budget"),
        ["place"]=new("place object left_of|right_of|above|below|centered_on target [gap]","Bind positions using same-parent centered shape bounds"),
        ["create"]=new("create kind id property=value ...","Construct an object; quote strings, use compact JSON arrays"),
        ["bind"]=new("bind target = expression","Bind a numeric property or variable to a dependency expression"),
        ["animate"]=new("animate target from to at duration [linear|smooth|in|out]","Absolute numeric track; overlapping different targets are allowed"),
        ["cue"]=new("cue name seconds","Declare an external synchronization cue"),
        ["repeat"]=new("repeat count index / end","Bounded compile-time loop; substitute @index@ in lines"),
        ["def"]=new("def name param ... / end","Bounded local constructor; substitute @param@ in lines"),
        ["call"]=new("call name arg ...","Expand a local constructor")
    };
    private static Number N(double d,double lo=-10000,double hi=10000)=>new(d,lo,hi);
    private static Dictionary<string,Number> Common(bool world)=>new()
    {
        ["x"]=N(0),["y"]=N(0),["z"]=N(0),["rotation"]=N(0,-360000,360000),
        ["rx"]=N(0,-360000,360000),["ry"]=N(0,-360000,360000),
        ["scale"]=N(1,.001,100),["sx"]=N(1,.001,100),["sy"]=N(1,.001,100),["sz"]=N(1,.001,100),
        ["alpha"]=N(1,0,1),["visible"]=N(1,0,1),["start"]=N(0,0,3600),["end"]=N(3600,0,3600),
        ["screen"]=N(0,0,1),["layer"]=N(world?0:10,-100,100),["progress"]=N(1,0,1),["red"]=N(.35,0,1),["green"]=N(.85,0,1),["blue"]=N(.79,0,1)
    };
    private static Kind K(string space,Dictionary<string,Number>? numbers=null,Dictionary<string,string>? strings=null)
    {
        var n=Common(space=="3d");
        if(numbers!=null) foreach(var p in numbers)n[p.Key]=p.Value;
        var s=new Dictionary<string,string>{{"parent",""},{"color",""},{"name",""}};
        if(strings!=null)foreach(var p in strings)s[p.Key]=p.Value;
        return new Kind(space,n,s);
    }
    private static Dictionary<string,Number> Shape()=>new()
    {
        ["width"]=N(100,.01,4000),["height"]=N(100,.01,4000),["radius"]=N(40,.01,2000),
        ["stroke"]=N(2,.2,64),["filled"]=N(0,0,1)
    };
    private static Dictionary<string,Number> Solid()=>new()
    {
        ["width"]=N(1,.001,100),["height"]=N(1,.001,100),["depth"]=N(1,.001,100),
        ["radius"]=N(.5,.001,50),["inner"]=N(.3,.001,50),["metallic"]=N(0,0,1),
        ["roughness"]=N(.7,0,1),["emission"]=N(0,0,8),["wireframe"]=N(0,0,1)
    };
    public static readonly IReadOnlyDictionary<string,Kind> Kinds=new Dictionary<string,Kind>
    {
        ["group"]=K("2d"),["group3"]=K("3d"),
        ["camera2"]=K("2d",new(){{"x",N(640)},{"y",N(360)},{"zoom",N(1,.05,10)}}),
        ["circle"]=K("2d",Shape()),["ellipse"]=K("2d",Shape()),["rect"]=K("2d",Shape()),
        ["line"]=K("2d",Shape(),new(){{"points","[[0,0],[100,0]]"}}),
        ["arrow"]=K("2d",Shape(),new(){{"points","[[0,0],[100,0]]"}}),
        ["path"]=K("2d",Shape(),new(){{"points","[]"}}),
        ["polygon"]=K("2d",Shape(),new(){{"points","[]"}}),
        ["equation"]=K("2d",new(){{"font",N(40,12,120)}},new(){{"notation","[]"}}),
        ["term"]=K("2d",new(){{"value",N(0,-1e12,1e12)},{"digits",N(2,0,8)}},new(){{"text","x"},{"format","text"},{"unit",""}}),
        ["label"]=K("2d",new(){{"font",N(26,8,120)},{"width",N(300,1,4000)}},new(){{"text",""}}),
        ["value"]=K("2d",new(){{"font",N(26,8,120)},{"value",N(0,-1e12,1e12)},{"digits",N(2,0,8)}},new(){{"text",""},{"unit",""}}),
        ["graph"]=K("2d",new(){
            {"width",N(500,120,3000)},{"height",N(300,100,2000)},{"x_min",N(-Math.PI,-1e9,1e9)},{"x_max",N(Math.PI,-1e9,1e9)},
            {"y_min",N(-1.5,-1e9,1e9)},{"y_max",N(1.5,-1e9,1e9)},{"u_min",N(-Math.PI,-1e9,1e9)},{"u_max",N(Math.PI,-1e9,1e9)},
            {"equal_axes",N(0,0,1)},{"samples",N(128,2,512)},{"stroke",N(2.5,.2,32)},{"layer",N(0,-100,100)}
        },new(){{"fn","sin(u)"},{"x_fn","u"},{"x_label","x"},{"y_label","y"}}),
        ["tangent"]=K("2d",new(){{"parameter",N(0,-1e9,1e9)},{"parameter2",N(1,-1e9,1e9)},{"length",N(120,1,2000)},{"stroke",N(2,.2,32)},{"layer",N(35,-100,100)}},new(){{"graph",""},{"mode","tangent"}}),
        ["marker"]=K("2d",new(){{"parameter",N(0,-1e9,1e9)},{"radius",N(7,1,80)},{"layer",N(40,-100,100)}},new(){{"graph",""}}),
        ["connection"]=K("2d",new(){{"stroke",N(2,.2,32)},{"layer",N(5,-100,100)},{"weight",N(1,0,1e9)},{"directed",N(0,0,1)},{"flow",N(0,-100,100)},{"flow_phase",N(0,-1e9,1e9)},{"count",N(0,0,128)},{"radius",N(4,.5,20)}},new(){{"from",""},{"to",""},{"routing","direct"}}),
        ["route"]=K("2d",new(){{"stroke",N(5,.2,32)},{"layer",N(26,-100,100)}},new(){{"from",""},{"to",""}}),
        ["route_value"]=K("2d",new(){{"font",N(26,8,120)},{"width",N(400,1,4000)},{"digits",N(1,0,8)}},new(){{"target",""},{"metric","weight"},{"text",""}}),
        ["inset"]=K("2d",new(){{"screen",N(1,1,1)},{"width",N(320,80,1280)},{"height",N(200,60,720)},{"stroke",N(2,.2,16)}},new(){{"camera",""}}),
        ["anchor"]=K("2d"),
        ["projected"]=K("2d",new(){{"screen",N(1,1,1)}},new(){{"target",""}}),
        ["bezier"]=K("2d",new(Shape()){{"samples",N(64,2,512)}},new(){{"points","[]"}}),
        ["regular"]=K("2d",new(Shape()){{"sides",N(6,3,128)}}),
        ["arc"]=K("2d",new(Shape()){{"angle_start",N(0,-3600,3600)},{"angle_end",N(90,-3600,3600)}}),
        ["curve"]=K("2d",new(Shape()){{"samples",N(128,2,512)},{"u_min",N(0,-10000,10000)},{"u_max",N(1,-10000,10000)},{"closed",N(0,0,1)}},new(){{"x_fn","100*u"},{"y_fn","0"}}),
        ["cloud"]=K("2d",new(){{"count",N(128,1,1024)},{"radius",N(3,.5,30)}},new(){{"x_fn","100*cos(tau*u)"},{"y_fn","100*sin(tau*u)"},{"size_fn","1"},{"alpha_fn","1"}}),
        ["field"]=K("2d",new(){{"width",N(500,10,2000)},{"height",N(300,10,2000)},{"rows",N(9,2,32)},{"columns",N(13,2,32)},{"gain",N(20,.01,1000)},{"max_length",N(28,1,200)},{"stroke",N(1.5,.2,16)}},new(){{"x_fn","-v"},{"y_fn","u"}}),
        ["particles"]=K("2d",new(){{"count",N(30,1,512)},{"radius",N(3,.5,30)},{"phase",N(0,-1e9,1e9)},{"rate",N(.2,-100,100)},{"closed",N(1,0,1)}},new(){{"points","[]"}}),
        ["box"]=K("3d",Solid()),["sphere"]=K("3d",Solid()),["cylinder"]=K("3d",Solid()),
        ["cone"]=K("3d",Solid()),["capsule"]=K("3d",Solid()),["torus"]=K("3d",Solid()),
        ["mesh"]=K("3d",Solid(),new(){{"vertices","[]"},{"triangles","[]"},{"deform_x",""},{"deform_y",""},{"deform_z",""}}),
        ["surface"]=K("3d",new(Solid()){{"rows",N(32,2,64)},{"columns",N(32,2,64)},{"u_min",N(-1,-1000,1000)},{"u_max",N(1,-1000,1000)},{"v_min",N(-1,-1000,1000)},{"v_max",N(1,-1000,1000)}},new(){{"x_fn","u"},{"y_fn","0"},{"z_fn","v"},{"deform_x",""},{"deform_y",""},{"deform_z",""}}),
        ["lathe"]=K("3d",new(Solid()){{"segments",N(32,3,96)}},new(){{"profile","[]"},{"deform_x",""},{"deform_y",""},{"deform_z",""}}),
        ["extrude"]=K("3d",Solid(),new(){{"profile","[]"},{"deform_x",""},{"deform_y",""},{"deform_z",""}}),
        ["tube"]=K("3d",new(Solid()){{"segments",N(12,3,32)}},new(){{"path","[]"},{"deform_x",""},{"deform_y",""},{"deform_z",""}}),
        ["camera"]=K("3d",new(){{"main",N(1,0,1)},{"fov",N(45,10,120)},{"orthographic",N(0,0,1)},{"size",N(10,.1,200)},{"target_x",N(0)},{"target_y",N(0)},{"target_z",N(0)}}),
        ["light"]=K("3d",new(){{"energy",N(1,0,16)},{"range",N(10,.1,100)}},new(){{"mode","point"}})
    };
    public static readonly IReadOnlyDictionary<string,string[]> StaticNumbers=new Dictionary<string,string[]>
    {
        ["bezier"]=new[]{"samples"},["surface"]=new[]{"rows","columns","u_min","u_max","v_min","v_max"},
        ["lathe"]=new[]{"segments"},["extrude"]=new[]{"depth"},["tube"]=new[]{"radius","segments"}
    };
    public static string Describe(string? kind=null)=>JsonSerializer.Serialize(new {
        version=1,commands=Commands,objects=kind==null?Kinds:Kinds.Where(p=>p.Key==kind).ToDictionary(p=>p.Key,p=>p.Value),
        functions=AnimationExpression.Functions,staticNumericProperties=StaticNumbers,limits=new {bytes=262144,objects=1024,lines=4096,bindings=4096,depth=12},
        example="duration 4\nvar phase 0\ncreate graph wave x=320 y=200\ncreate marker dot graph=wave color=ffd166\nbind phase = t*pi/2\nbind dot.parameter = phase"
    },new JsonSerializerOptions{WriteIndented=true});
}

public sealed record AnimationDiagnostic(int Line,string Message);
public sealed record AnimationObject(string Id,string Kind,int Line,Dictionary<string,double> Numbers,Dictionary<string,string> Text);
public sealed record AnimationBinding(string Target,AnimationExpression Expression,int Line);
public sealed record AnimationTrack(string Target,double From,double To,double Start,double Duration,string Ease,int Line);
public sealed class AnimationProgram
{
    public const int MaxObjects=1024,MaxLines=4096,MaxBytes=262144,MaxBindings=4096;
    public double Duration {get;private set;}=10;
    public readonly Dictionary<string,AnimationObject> Objects=new(StringComparer.Ordinal);
    public readonly Dictionary<string,double> Initial=new(StringComparer.Ordinal);
    public readonly Dictionary<string,double> Cues=new(StringComparer.Ordinal);
    public readonly HashSet<string> States=new(StringComparer.Ordinal);
    public readonly Dictionary<string,AnimationBinding> Derivatives=new(StringComparer.Ordinal);
    public double SimulationStep {get;private set;}=1.0/120;
    private readonly List<(string[] Tokens,int Line)> _placements=new();
    public readonly List<AnimationTrack> Tracks=new();
    public readonly List<AnimationBinding> Bindings=new();
    public readonly Dictionary<string,(AnimationExpression X,AnimationExpression Y)> Graphs=new();
    public readonly List<AnimationDiagnostic> Diagnostics=new();
    public readonly HashSet<string> InvalidTargets=new(StringComparer.Ordinal);
    public readonly Dictionary<string,ProceduralGeometry.MeshData> Geometry=new(StringComparer.Ordinal);
    public readonly Dictionary<string,System.Numerics.Vector2[]> Paths=new(StringComparer.Ordinal);
    public readonly Dictionary<string,EquationNode> Equations=new(StringComparer.Ordinal);
    public readonly Dictionary<string,AnimationExpression[]> Parametric=new(StringComparer.Ordinal);
    public readonly Dictionary<string,AnimationExpression[]> Deformations=new(StringComparer.Ordinal);
    private int _vertices, _indices, _lights, _insets, _routes;
    private readonly AnimationExpression.Budget _compileGeometryBudget=new(8_000_000);
    private readonly Dictionary<string,(string[] Params,List<(int Line,string Text)> Body)> _procedures=new();
    private readonly List<(int Line,string Text)> _expanded=new();
    private int _expansionWork, _expandedBytes;
    private static readonly Regex IdPattern=new(@"^[a-zA-Z_][a-zA-Z_0-9]{0,47}$",RegexOptions.CultureInvariant);
    private static bool Id(string s)=>IdPattern.IsMatch(s)&&s is not ("t" or "u" or "pi" or "tau" or "e" or "true" or "false");
    private void Error(int line,string message) { if(Diagnostics.Count<128)Diagnostics.Add(new(line,message)); }
    private static double Num(string s)
    {
        if(!double.TryParse(s,NumberStyles.Float,CultureInfo.InvariantCulture,out var n)||!double.IsFinite(n))throw new FormatException("Expected finite number: "+s);
        return n;
    }
    private static double Bounded(string s,double min,double max)
    {
        double n=Num(s); if(n<min||n>max)throw new FormatException($"Number outside [{min}, {max}]: {s}");return n;
    }
    private static string TextValue(string s)=>s.StartsWith('"')?JsonSerializer.Deserialize<string>(s)??"":s;
    // Split whitespace only outside JSON strings/arrays. A command is one line.
    internal static List<string> Tokens(string s)
    {
        var tokens=new List<string>();int start=-1,depth=0;bool quoted=false,escaped=false;
        for(int i=0;i<s.Length;i++)
        {
            char c=s[i];
            if(start<0){if(char.IsWhiteSpace(c))continue;start=i;}
            if(quoted)
            {
                if(escaped)escaped=false;else if(c=='\\')escaped=true;else if(c=='"')quoted=false;
            }
            else if(c=='"')quoted=true;
            else if(c=='['||c=='{') {if(++depth>12)throw new FormatException("Nested data too deep");}
            else if(c==']'||c=='}') {if(--depth<0)throw new FormatException("Unmatched data delimiter");}
            else if(char.IsWhiteSpace(c)&&depth==0){tokens.Add(s[start..i]);start=-1;}
        }
        if(quoted||depth!=0)throw new FormatException("Unclosed string or array");
        if(start>=0)tokens.Add(s[start..]);
        return tokens;
    }
    private static string Substitute(string s,IReadOnlyDictionary<string,string> args)
    {
        if(s.Length>16384)throw new FormatException("Source line too long");
        var result=new System.Text.StringBuilder();
        int previous=0;
        foreach(Match match in Regex.Matches(s,@"@([A-Za-z_][A-Za-z_0-9]*)@"))
        {
            string value=args.TryGetValue(match.Groups[1].Value,out var found)?found:match.Value;
            if(result.Length+match.Index-previous+value.Length>16384)throw new FormatException("Expanded line too long");
            result.Append(s,previous,match.Index-previous);result.Append(value);previous=match.Index+match.Length;
        }
        if(result.Length+s.Length-previous>16384)throw new FormatException("Expanded line too long");
        result.Append(s,previous,s.Length-previous);return result.ToString();
    }
    private void Expand(List<(int Line,string Text)> source,IReadOnlyDictionary<string,string> args,int depth)
    {
        if(depth>12)throw new FormatException("Constructor recursion/nesting limit reached");
        for(int i=0;i<source.Count;i++)
        {
            if(++_expansionWork>MaxLines*4)throw new FormatException("Expansion instruction budget exhausted");
            var item=source[i];var line=Substitute(item.Text,args).Trim();
            if(line.Length==0||line.StartsWith('#'))continue;
            try
            {
                var tok=Tokens(line);
                if(tok[0] is "repeat" or "def")
                {
                    int nesting=1,j=i+1;
                    for(;j<source.Count;j++)
                    {
                        var raw=source[j].Text.Trim();
                        if(raw.StartsWith("repeat ")||raw.StartsWith("def "))nesting++;
                        else if(raw=="end"&&--nesting==0)break;
                    }
                    if(j==source.Count)throw new FormatException("Missing end");
                    var body=source.GetRange(i+1,j-i-1);i=j;
                    if(tok[0]=="def")
                    {
                        if(depth!=0||tok.Count<2||!Id(tok[1])||tok.Skip(2).Any(x=>!Id(x))||tok.Skip(2).Distinct().Count()!=tok.Count-2)
                            throw new FormatException("Invalid top-level constructor");
                        if(!_procedures.TryAdd(tok[1],(tok.Skip(2).ToArray(),body)))throw new FormatException("Duplicate constructor "+tok[1]);
                    }
                    else
                    {
                        if(tok.Count!=3||!Id(tok[2])||!int.TryParse(tok[1],out int count)||count<0||count>256)throw new FormatException("repeat count must be an integer 0–256, followed by index");
                        for(int k=0;k<count;k++)
                        {
                            var child=new Dictionary<string,string>(args,StringComparer.Ordinal){[tok[2]]=k.ToString(CultureInfo.InvariantCulture)};
                            Expand(body,child,depth+1);
                        }
                    }
                }
                else if(tok[0]=="call")
                {
                    if(tok.Count<2||!_procedures.TryGetValue(tok[1],out var procedure)||tok.Count!=procedure.Params.Length+2)throw new FormatException("Unknown constructor or wrong argument count");
                    var child=new Dictionary<string,string>(args,StringComparer.Ordinal);
                    for(int k=0;k<procedure.Params.Length;k++)child[procedure.Params[k]]=tok[k+2];
                    Expand(procedure.Body,child,depth+1);
                }
                else if(tok[0]=="end")throw new FormatException("Unexpected end");
                else
                {
                    if(_expanded.Count>=MaxLines||_expandedBytes+line.Length>2_000_000)throw new FormatException("Expanded program budget exceeded");
                    _expandedBytes+=line.Length;_expanded.Add((item.Line,line));
                }
            }
            catch(Exception ex) when(ex is FormatException or ArgumentException) { Error(item.Line,ex.Message); if(_expansionWork>MaxLines*4||_expanded.Count>=MaxLines||_expandedBytes>=1_980_000)throw; }
        }
    }
    public static AnimationProgram Compile(string source)
    {
        var p=new AnimationProgram();
        if(source.Length>MaxBytes||System.Text.Encoding.UTF8.GetByteCount(source)>MaxBytes){p.Error(0,"Source byte budget exceeded");return p;}
        try {p.Expand(source.Replace("\r","").Split('\n').Select((s,i)=>(i+1,s)).ToList(),new Dictionary<string,string>(),0);}
        catch(FormatException ex){p.Error(0,ex.Message);}
        var pendingBindings=new List<AnimationBinding>();var pendingTracks=new List<AnimationTrack>();
        foreach(var line in p._expanded)
        {
            try
            {
                var tok=Tokens(line.Text);
                switch(tok[0])
                {
                    case "duration":
                        if(tok.Count!=2)throw new FormatException("duration seconds");p.Duration=Bounded(tok[1],.01,3600);break;
                    case "var":
                        if(tok.Count!=3||!Id(tok[1])||p.Objects.ContainsKey(tok[1])||p.Initial.ContainsKey(tok[1])||p.Initial.Count>=MaxObjects*32)throw new FormatException("Invalid or duplicate variable");
                        p.Initial.Add(tok[1],Bounded(tok[2],-1e12,1e12));break;
                    case "state":
                        if(tok.Count!=3||!Id(tok[1])||p.Objects.ContainsKey(tok[1])||p.Initial.ContainsKey(tok[1])||p.States.Count>=32)throw new FormatException("Invalid or duplicate simulation state (limit 32)");
                        p.Initial.Add(tok[1],Bounded(tok[2],-1e12,1e12));p.States.Add(tok[1]);break;
                    case "derive":
                        if(tok.Count<4||tok[2]!="="||p.Derivatives.Count>=32||!Id(tok[1]))throw new FormatException("derive state = expression");
                        if(!p.Derivatives.TryAdd(tok[1],new(tok[1],AnimationExpression.Parse(string.Join(" ",tok.Skip(3))),line.Line)))throw new FormatException("Duplicate derivative");
                        break;
                    case "simstep":
                        if(tok.Count!=2)throw new FormatException("simstep seconds");p.SimulationStep=Bounded(tok[1],.0001,.1);break;
                    case "place":
                        if(tok.Count is <4 or >5||p._placements.Count>=MaxObjects)throw new FormatException("place object relation target [gap]");
                        p._placements.Add((tok.ToArray(),line.Line));break;
                    case "create":p.Create(tok,line.Line);break;
                    case "bind":
                        if(tok.Count<4||tok[2]!="="||pendingBindings.Count>=MaxBindings)throw new FormatException("bind target = expression");
                        pendingBindings.Add(new(tok[1],AnimationExpression.Parse(string.Join(" ",tok.Skip(3))),line.Line));break;
                    case "animate":
                        if(tok.Count is <6 or >7||pendingTracks.Count>=MaxBindings)throw new FormatException("animate target from to at duration [easing]");
                        string ease=tok.Count==7?tok[6]:"smooth";
                        if(ease is not ("linear" or "smooth" or "in" or "out"))throw new FormatException("Unknown easing");
                        pendingTracks.Add(new(tok[1],Num(tok[2]),Num(tok[3]),Bounded(tok[4],0,3600),Bounded(tok[5],.001,3600),ease,line.Line));break;
                    case "cue":
                        if(tok.Count!=3||!Id(tok[1])||p.Cues.Count>=1024||!p.Cues.TryAdd(tok[1],Bounded(tok[2],0,3600)))throw new FormatException("Invalid or duplicate cue");break;
                    default:throw new FormatException("Unknown command "+tok[0]);
                }
            }
            catch(Exception ex) when(ex is FormatException or ArgumentException or ArithmeticException or JsonException or InvalidOperationException){p.Error(line.Line,ex.Message);}
        }
        p.Resolve(pendingBindings,pendingTracks);
        p.ResolveSimulation();
        return p;
    }
    private void Create(List<string> t,int line)
    {
        if(t.Count<3||!AnimationSchema.Kinds.TryGetValue(t[1],out var schema)||!Id(t[2])||Objects.ContainsKey(t[2])||Initial.ContainsKey(t[2])||Objects.Count>=MaxObjects)
            throw new FormatException("Unknown kind, duplicate/invalid object ID, or object budget exceeded");
        var n=schema.Numbers.ToDictionary(x=>x.Key,x=>x.Value.Default,StringComparer.Ordinal);
        var s=schema.Text.ToDictionary(x=>x.Key,x=>x.Value,StringComparer.Ordinal);
        var seen=new HashSet<string>();
        foreach(var arg in t.Skip(3))
        {
            int split=arg.IndexOf('=');if(split<=0)throw new FormatException("Expected property=value");
            string key=arg[..split],value=arg[(split+1)..];
            if(!seen.Add(key))throw new FormatException("Duplicate property "+key);
            if(schema.Numbers.TryGetValue(key,out var range))n[key]=Bounded(value,range.Minimum,range.Maximum);
            else if(s.ContainsKey(key)){s[key]=TextValue(value);if(s[key].Length>16000)throw new FormatException("Text or data too long");}
            else throw new FormatException("Unsupported property "+key+" for "+t[1]);
        }
        if(n["start"]>=n["end"])throw new FormatException("Object lifetime must have start < end");
        if(s["color"]!="")
        {
            string hex=s["color"].TrimStart('#');
            if(hex.Length!=6||!int.TryParse(hex,NumberStyles.HexNumber,CultureInfo.InvariantCulture,out int rgb))throw new FormatException("color requires 6 hex digits");
            n["red"]=((rgb>>16)&255)/255.0;n["green"]=((rgb>>8)&255)/255.0;n["blue"]=(rgb&255)/255.0;
        }
        if(t[1] is "line" or "arrow" or "path" or "polygon" or "particles" or "bezier")
        {
            var pts=ReadPoints(s["points"],2,1024).Select(v=>new System.Numerics.Vector2((float)v[0],(float)v[1])).ToArray();
            if(pts.Length<(t[1]=="polygon"?3:2))throw new FormatException("Not enough points");
            if(t[1]=="bezier")pts=ProceduralGeometry.Bezier(pts,(int)n["samples"]);
            if(t[1]=="polygon"&&n["filled"]>.5)ProceduralGeometry.Triangulate(pts);
            if(_vertices+pts.Length>200000)throw new FormatException("Scene vertex budget exceeded");
            Paths.Add(t[2],pts);_vertices+=pts.Length;
        }
        if(t[1] is "mesh" or "surface" or "lathe" or "extrude" or "tube")
        {
            if(_vertices>=200000||_indices>=600000)throw new FormatException("Scene mesh budget exceeded");
            var geometry=ProceduralGeometry.Build(t[1],n,s,_compileGeometryBudget);
            if(_vertices+geometry.Vertices.Length>200000||_indices+geometry.Triangles.Length>600000)throw new FormatException("Scene mesh budget exceeded");
            Geometry.Add(t[2],geometry);_vertices+=geometry.Vertices.Length;_indices+=geometry.Triangles.Length;
        }
        if(t[1]=="inset"&&++_insets>4)throw new FormatException("At most four simultaneous camera insets");
        if(t[1]=="route"&&++_routes>32)throw new FormatException("At most 32 route queries");
        if(t[1]=="light")
        {
            if(s["mode"] is not ("point" or "directional" or "spot"))throw new FormatException("Unsupported light mode");
            if(_lights>=16)throw new FormatException("Light budget exceeded");
            _lights++;
        }
        var o=new AnimationObject(t[2],t[1],line,n,s);
        Objects.Add(o.Id,o);
        foreach(var kv in n)Initial.Add(o.Id+"."+kv.Key,kv.Value);
    }
    public static double[][] ReadPoints(string source,int dimensions,int maximum)
    {
        using var json=JsonDocument.Parse(source,new JsonDocumentOptions{MaxDepth=8});
        if(json.RootElement.ValueKind!=JsonValueKind.Array||json.RootElement.GetArrayLength()>maximum)throw new FormatException("Invalid point array size");
        var result=new List<double[]>();
        foreach(var point in json.RootElement.EnumerateArray())
        {
            if(point.ValueKind!=JsonValueKind.Array||point.GetArrayLength()!=dimensions)throw new FormatException("Point dimension mismatch");
            var values=point.EnumerateArray().Select(v=>v.ValueKind==JsonValueKind.Number&&v.TryGetDouble(out var number)&&double.IsFinite(number)&&Math.Abs(number)<=10000?number:throw new FormatException("Invalid coordinate")).ToArray();
            result.Add(values);
        }
        return result.ToArray();
    }
    public static int[] ReadIndices(string source,int vertices)
    {
        using var json=JsonDocument.Parse(source,new JsonDocumentOptions{MaxDepth=4});
        if(json.RootElement.ValueKind!=JsonValueKind.Array||json.RootElement.GetArrayLength()>12288||json.RootElement.GetArrayLength()%3!=0)throw new FormatException("Invalid triangle array");
        return json.RootElement.EnumerateArray().Select(v=>v.ValueKind==JsonValueKind.Number&&v.TryGetInt32(out int n)&&n>=0&&n<vertices?n:throw new FormatException("Invalid vertex index")).ToArray();
    }
    private void Remove(AnimationObject o,string message)
    {
        Error(o.Line,message);Objects.Remove(o.Id);Geometry.Remove(o.Id);Paths.Remove(o.Id);foreach(var key in o.Numbers.Keys)Initial.Remove(o.Id+"."+key);
    }
    private void ResolveSimulation()
    {
        var changing=Bindings.Select(b=>b.Target).Concat(Tracks.Select(t=>t.Target)).Concat(InvalidTargets).ToHashSet();
        foreach(var b in Derivatives.Values.ToArray())
        {
            if(!States.Contains(b.Target)||b.Expression.References.Any(k=>k!="t"&&(!Initial.ContainsKey(k)||k.Contains('.')||changing.Contains(k))))
            {
                Error(b.Line,"Derivative must target a state and reference only states, constant scalar variables and t");
                Derivatives.Remove(b.Target);
            }
        }
        foreach(var state in States)
            if(!Derivatives.ContainsKey(state)){Error(0,"Missing derivative: "+state);InvalidTargets.Add(state);}
        if(States.Count>0&&Math.Ceiling(Duration/SimulationStep)>20000)
        {Error(0,"Simulation exceeds 20,000 integration steps; increase simstep or reduce duration");InvalidTargets.UnionWith(States);}
    }
    private void Resolve(List<AnimationBinding> pending,List<AnimationTrack> tracks)
    {
        // Only bounded, same-space parent chains; reject cycles and invalid references locally.
        foreach(var o in Objects.Values.ToArray())
        {
            var seen=new HashSet<string>{o.Id};var current=o;bool good=true;
            while(current.Text["parent"]!="")
            {
                if(!Objects.TryGetValue(current.Text["parent"],out var parent)||!seen.Add(parent.Id)||seen.Count>24||
                    AnimationSchema.Kinds[o.Kind].Space!=AnimationSchema.Kinds[parent.Kind].Space||parent.Kind is "marker" or "connection" or "camera2" or "term" or "tangent" or "route" or "route_value" or "inset"){good=false;break;}
                current=parent;
            }
            if(!good)Remove(o,"Invalid, cyclic or cross-space parent chain");
        }
        foreach(var o in Objects.Values.Where(x=>x.Kind=="graph").ToArray())
        {
            try
            {
                var x=AnimationExpression.Parse(o.Text["x_fn"]);var y=AnimationExpression.Parse(o.Text["fn"]);
                if(x.References.Concat(y.References).Any(k=>k!="u"&&k!="t"&&!Initial.ContainsKey(k)))throw new FormatException("Unknown graph expression reference");
                if(o.Numbers["x_min"]>=o.Numbers["x_max"]||o.Numbers["y_min"]>=o.Numbers["y_max"]||o.Numbers["u_min"]>=o.Numbers["u_max"])throw new FormatException("Invalid graph domain or range");
                Graphs.Add(o.Id,(x,y));
            }
            catch(Exception ex) when(ex is FormatException or ArithmeticException){Remove(o,ex.Message);}
        }
        bool changed;
        do
        {
            changed=false;
            foreach(var o in Objects.Values.ToArray())
            {
                bool bad=o.Text["parent"]!=""&&!Objects.ContainsKey(o.Text["parent"]);
                if(o.Kind=="camera2")bad|=o.Text["parent"]!="";
                if(o.Kind=="projected")bad|=o.Text["parent"]!=""||!Objects.TryGetValue(o.Text["target"],out var worldTarget)||AnimationSchema.Kinds[worldTarget.Kind].Space!="3d";
                if(o.Kind=="term")bad|=!Objects.TryGetValue(o.Text["parent"],out var equation)||equation.Kind!="equation"||o.Text["format"] is not ("text" or "number");
                if(o.Kind is "marker" or "tangent")bad|=!Objects.TryGetValue(o.Text["graph"],out var g)||g.Kind!="graph"||o.Text["parent"]!="";
                if(o.Kind=="tangent")bad|=o.Text["mode"] is not ("tangent" or "normal" or "secant");
                if(o.Kind is "connection" or "route")bad|=o.Text["parent"]!=""||!Endpoint(o.Text["from"])||!Endpoint(o.Text["to"]);
                if(o.Kind=="connection")bad|=o.Text["routing"] is not ("direct" or "horizontal" or "vertical");
                if(o.Kind=="route_value")bad|=!Objects.TryGetValue(o.Text["target"],out var route)||route.Kind!="route"||o.Text["metric"] is not ("weight" or "distance" or "hops");
                if(o.Kind=="inset")bad|=o.Text["parent"]!=""||!Objects.TryGetValue(o.Text["camera"],out var insetCamera)||insetCamera.Kind!="camera";
                if(bad){Remove(o,"Missing or incompatible object reference");Graphs.Remove(o.Id);changed=true;}
            }
        }while(changed);
        int dynamicVertices=0;
        foreach(var o in Objects.Values.ToArray())
        {
            try
            {
                if(o.Kind is "curve" or "cloud" or "field")
                {
                    var keys=o.Kind=="cloud"?new[]{"x_fn","y_fn","size_fn","alpha_fn"}:new[]{"x_fn","y_fn"};
                    var expressions=keys.Select(k=>AnimationExpression.Parse(o.Text[k])).ToArray();
                    var special=o.Kind=="curve"?new[]{"u","t"}:o.Kind=="cloud"?new[]{"u","i","t"}:new[]{"u","v","t"};
                    if(expressions.SelectMany(e=>e.References).Any(k=>!special.Contains(k)&&!Initial.ContainsKey(k)))
                        throw new FormatException("Unknown parametric expression reference");
                    if(o.Kind=="curve"&&o.Numbers["u_min"]>=o.Numbers["u_max"])throw new FormatException("Invalid curve domain");
                    Parametric.Add(o.Id,expressions);
                }
                if(Geometry.TryGetValue(o.Id,out var geometry)&&o.Text.TryGetValue("deform_x",out _)&&
                    new[]{"deform_x","deform_y","deform_z"}.Any(k=>o.Text[k]!=""))
                {
                    var expressions=new[]{"x","y","z"}.Select(k=>AnimationExpression.Parse(o.Text["deform_"+k]==""?k:o.Text["deform_"+k])).ToArray();
                    if(expressions.SelectMany(e=>e.References).Any(k=>k is not ("x" or "y" or "z" or "t")&&!Initial.ContainsKey(k)))
                        throw new FormatException("Unknown deformation expression reference");
                    if(dynamicVertices+geometry.Vertices.Length>8192)throw new FormatException("Dynamic deformation vertex budget exceeded");
                    dynamicVertices+=geometry.Vertices.Length;Deformations.Add(o.Id,expressions);
                }
            }
            catch(Exception ex) when(ex is FormatException or ArithmeticException)
            {Error(o.Line,ex.Message);InvalidTargets.Add(o.Id+".visible");}
        }
        foreach(var eq in Objects.Values.Where(o=>o.Kind=="equation").ToArray())
        {
            try
            {
                var root=EquationNode.Parse(eq.Text["notation"]);
                var terms=root.Terms().ToArray();
                if(terms.Any(id=>!Objects.TryGetValue(id,out var term)||term.Kind!="term"||term.Text["parent"]!=eq.Id)||
                    terms.Distinct().Count()!=terms.Length)throw new FormatException("Notation leaves must be unique term IDs parented to the equation");
                if(Objects.Values.Any(o=>o.Kind=="term"&&o.Text["parent"]==eq.Id&&!terms.Contains(o.Id)))throw new FormatException("Every equation term must appear exactly once in notation");
                Equations.Add(eq.Id,root);
            }
            catch(Exception ex) when(ex is FormatException or JsonException){Error(eq.Line,ex.Message);InvalidTargets.Add(eq.Id+".visible");}
        }
        bool Endpoint(string id)=>Objects.TryGetValue(id,out var o)&&AnimationSchema.Kinds[o.Kind].Space=="2d"&&o.Kind is not ("connection" or "marker" or "camera2" or "term" or "tangent" or "route" or "route_value" or "inset");
        // Semantic placement compiles to ordinary dependency bindings. Use exact
        // axis-aligned extents of the rotated ellipse/rect/graph bounding box;
        // deliberately reject unknown bounds, rather than silently guessing.
        foreach(var (tok,line) in _placements)
        {
            try
            {
                if(!Objects.TryGetValue(tok[1],out var a)||!Objects.TryGetValue(tok[3],out var b)||a.Id==b.Id||
                    AnimationSchema.Kinds[a.Kind].Space!="2d"||AnimationSchema.Kinds[b.Kind].Space!="2d"||
                    a.Text["parent"]!=b.Text["parent"]||a.Numbers["screen"]!=b.Numbers["screen"])
                    throw new FormatException("Placement requires two distinct objects in the same 2D parent and coordinate space");
                string gap=(tok.Length==5?Bounded(tok[4],0,2000):24).ToString("R",CultureInfo.InvariantCulture);
                string Extent(AnimationObject o,bool x)
                {
                    string id=o.Id;
                    string w,h;
                    if(o.Kind is "circle" or "regular")w=h=id+".radius";
                    else if(o.Kind is "rect" or "ellipse" or "graph"){w=id+".width/2";h=id+".height/2";}
                    else throw new FormatException("Placement bounds support circles, regular polygons, rectangles, ellipses and graphs");
                    string s=id+".scale",r=id+".rotation*pi/180";
                    return x?$"({s}*(abs(cos({r}))*{id}.sx*{w}+abs(sin({r}))*{id}.sy*{h}))":
                        $"({s}*(abs(sin({r}))*{id}.sx*{w}+abs(cos({r}))*{id}.sy*{h}))";
                }
                string x=b.Id+".x",y=b.Id+".y";
                switch(tok[2])
                {
                    case "left_of":x+="-"+Extent(a,true)+"-"+Extent(b,true)+"-"+gap;break;
                    case "right_of":x+="+"+Extent(a,true)+"+"+Extent(b,true)+"+"+gap;break;
                    case "above":y+="-"+Extent(a,false)+"-"+Extent(b,false)+"-"+gap;break;
                    case "below":y+="+"+Extent(a,false)+"+"+Extent(b,false)+"+"+gap;break;
                    case "centered_on":break;
                    default:throw new FormatException("Unknown placement relation");
                }
                if(pending.Count+2>MaxBindings)throw new FormatException("Binding budget exceeded");
                pending.Add(new(a.Id+".x",AnimationExpression.Parse(x),line));
                pending.Add(new(a.Id+".y",AnimationExpression.Parse(y),line));
            }
            catch(Exception ex) when(ex is FormatException or ArgumentException or ArithmeticException){Error(line,ex.Message);}
        }
        var bindings=new Dictionary<string,AnimationBinding>(StringComparer.Ordinal);
        foreach(var b in pending)
        {
            if(!Initial.ContainsKey(b.Target)||!IsAnimatable(b.Target)||b.Expression.References.Any(k=>k!="t"&&!Initial.ContainsKey(k))||!bindings.TryAdd(b.Target,b))
            {
                Error(b.Line,"Unknown target/reference or duplicate binding: "+b.Target);
                if(Initial.ContainsKey(b.Target)&&!bindings.ContainsKey(b.Target)&&!States.Contains(b.Target))InvalidTargets.Add(b.Target);
            }
        }
        // Kahn ordering is iterative and bounded; cyclic and cycle-dependent nodes
        // are not installed. Unrelated bindings continue to work.
        var degree=bindings.ToDictionary(b=>b.Key,b=>b.Value.Expression.References.Count(bindings.ContainsKey),StringComparer.Ordinal);
        var outgoing=new Dictionary<string,List<string>>(StringComparer.Ordinal);
        foreach(var b in bindings.Values)foreach(var key in b.Expression.References.Where(bindings.ContainsKey))
        {
            if(!outgoing.TryGetValue(key,out var list))outgoing[key]=list=new();list.Add(b.Target);
        }
        var ready=new Queue<string>(degree.Where(p=>p.Value==0).Select(p=>p.Key));
        while(ready.Count>0)
        {
            string key=ready.Dequeue();Bindings.Add(bindings[key]);degree.Remove(key);
            if(outgoing.TryGetValue(key,out var list))foreach(var to in list)if(--degree[to]==0)ready.Enqueue(to);
        }
        foreach(var key in degree.Keys){Error(bindings[key].Line,"Cyclic binding or dependency on a cycle: "+key);InvalidTargets.Add(key);}
        var endByTarget=new Dictionary<string,double>();
        foreach(var tr in tracks.OrderBy(t=>t.Start))
        {
            if(!Initial.ContainsKey(tr.Target)||!IsAnimatable(tr.Target)||bindings.ContainsKey(tr.Target)||tr.Start+tr.Duration>Duration||
                (endByTarget.TryGetValue(tr.Target,out double end)&&tr.Start<end)||
                !TryBound(tr.Target,tr.From,out _)||!TryBound(tr.Target,tr.To,out _))
                Error(tr.Line,"Unknown, bound, out-of-range, or overlapping animation target: "+tr.Target);
            else {Tracks.Add(tr);endByTarget[tr.Target]=tr.Start+tr.Duration;}
        }
        foreach(var cue in Cues.Where(x=>x.Value>Duration).ToArray()){Error(0,"Cue outside duration: "+cue.Key);Cues.Remove(cue.Key);}
    }
    public bool IsAnimatable(string target)
    {
        if(States.Contains(target))return false;
        int dot=target.IndexOf('.');
        return dot<0||!Objects.TryGetValue(target[..dot],out var obj)||!AnimationSchema.StaticNumbers.TryGetValue(obj.Kind,out var keys)||!keys.Contains(target[(dot+1)..]);
    }
    public bool TryBound(string target,double value,out double result)
    {
        result=value;
        if(!double.IsFinite(value)||!Initial.ContainsKey(target))return false;
        int dot=target.IndexOf('.');
        if(dot<0)return Math.Abs(value)<=1e12;
        var obj=Objects[target[..dot]];var range=AnimationSchema.Kinds[obj.Kind].Numbers[target[(dot+1)..]];
        return value>=range.Minimum&&value<=range.Maximum;
    }
}
