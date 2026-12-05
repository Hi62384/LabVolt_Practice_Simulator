using System;
using System.Collections.Generic;
using System.Linq;
using System.Numerics;

namespace CollegeSimulator.UniversalAnimation;

public sealed class AnimationRuntime
{
    public AnimationProgram Program {get;}
    public double Time {get;private set;}
    public double Speed {get;set;}=1;
    public bool Playing {get;set;}
    public bool ExternalClock {get;set;}
    private readonly Dictionary<string,double> _cues;
    private readonly SimulationTrajectory _simulation;
    public readonly Dictionary<string,double> Values=new(StringComparer.Ordinal);
    public readonly HashSet<string> Invalid=new(StringComparer.Ordinal);
    public readonly List<AnimationDiagnostic> Diagnostics=new();
    private readonly Dictionary<string,Matrix3x2> _world=new();
    private readonly Dictionary<string,Vector2> _projected=new();
    private readonly Dictionary<string,NetworkResult?> _routes=new();
    public sealed record RouteEdge(string Id,bool Reversed);
    public sealed record NetworkResult(RouteEdge[] Edges,double Weight,double Distance);
    private int _visualSamples;
    public const int MaxVisualSamples=32768;
    private readonly Dictionary<string,(bool Visible,double Alpha)> _visibility=new();
    private AnimationExpression.Budget _budget=new();
    private readonly Dictionary<string,(Vector2[] Points,double[] Distances)> _paths=new();
    private readonly Dictionary<string,Vector2?[]> _graphs=new();
    private readonly Dictionary<string,ProceduralGeometry.MeshData?> _deformed=new();
    public AnimationRuntime(AnimationProgram program)
    {
        Program=program;_cues=new(program.Cues,StringComparer.Ordinal);_simulation=new SimulationTrajectory(program);
        foreach(var (id,pts) in program.Paths)
        {
            var lengths=new double[pts.Length];for(int i=1;i<pts.Length;i++)lengths[i]=lengths[i-1]+Vector2.Distance(pts[i-1],pts[i]);
            _paths[id]=(pts,lengths);
        }
        Seek(0);
    }
    public double Get(string key)
    {
        if(key=="t")return Time;
        if(Invalid.Contains(key))throw new ArithmeticException("Invalid dependency "+key);
        return Values.TryGetValue(key,out double n)?n:throw new ArgumentException("Unknown numeric property "+key);
    }
    public double Property(string id,string key)=>Values[id+"."+key];
    public bool SetCue(string cue,double seconds)
    {
        if(!_cues.ContainsKey(cue)||!double.IsFinite(seconds)||seconds<0||seconds>Program.Duration)return false;
        _cues[cue]=seconds;return true;
    }
    public bool SeekCue(string cue)
    {
        if(!_cues.TryGetValue(cue,out var time))return false;Seek(time);return true;
    }
    public void Synchronize(double seconds,bool playing)
    {
        if(!double.IsFinite(seconds))return;
        ExternalClock=true;Playing=playing;Seek(seconds);
    }
    public void Advance(double seconds)
    {
        if(!Playing||ExternalClock||!double.IsFinite(seconds)||seconds<0||!double.IsFinite(Speed))return;
        Seek(Time+seconds*Math.Clamp(Speed,.05,8));if(Time>=Program.Duration)Playing=false;
    }
    public void Seek(double seconds)
    {
        if(!double.IsFinite(seconds))return;
        Time=Math.Clamp(seconds,0,Program.Duration);
        Values.Clear();Invalid.Clear();Invalid.UnionWith(Program.InvalidTargets);Diagnostics.Clear();_world.Clear();_visibility.Clear();_projected.Clear();_routes.Clear();_graphs.Clear();_deformed.Clear();_visualSamples=0;_budget=new();
        foreach(var item in Program.Initial)Values.Add(item.Key,item.Value);
        _simulation.Apply(Time,Values,Invalid,Diagnostics);
        foreach(var tr in Program.Tracks)
        {
            if(Time<tr.Start)continue;
            double f=Math.Clamp((Time-tr.Start)/tr.Duration,0,1);
            f=tr.Ease switch{"smooth"=>f*f*(3-2*f),"in"=>f*f,"out"=>1-(1-f)*(1-f),_=>f};
            Values[tr.Target]=tr.From+(tr.To-tr.From)*f;
        }
        foreach(var binding in Program.Bindings)
        {
            try
            {
                double value=binding.Expression.Evaluate(Get,_budget);
                if(!Program.TryBound(binding.Target,value,out _))throw new ArithmeticException("Property result outside declared range");
                Values[binding.Target]=value;
            }
            catch(Exception ex) when(ex is ArithmeticException or ArgumentException or InvalidOperationException)
            {
                Invalid.Add(binding.Target);Report(binding.Line,binding.Target+": "+ex.Message);
            }
        }
    }
    public void BeginCanvasDraw()
    {
        _visualSamples=0;_budget=new();
        _graphs.Clear();
    }
    public bool ReserveVisualSamples(string id,int count)
    {
        if(count<0||count>MaxVisualSamples-_visualSamples)
        {Report(Program.Objects[id].Line,"Per-frame visual sample budget exceeded: "+id);return false;}
        _visualSamples+=count;return true;
    }
    public void SetProjections(IReadOnlyDictionary<string,Vector2> points)
    {
        _projected.Clear();
        foreach(var (id,point) in points)
            if(Program.Objects.TryGetValue(id,out var obj)&&obj.Kind=="projected"&&float.IsFinite(point.X)&&float.IsFinite(point.Y)&&Math.Abs(point.X)<1e6&&Math.Abs(point.Y)<1e6)_projected[id]=point;
        _world.Clear();_visibility.Clear();_routes.Clear();
    }
    private void Report(int line,string message)
    {
        if(Diagnostics.Count<128)Diagnostics.Add(new(line,message));
    }
    public (bool Visible,double Alpha) Visibility(string id)
    {
        if(_visibility.TryGetValue(id,out var cached))return cached;
        var o=Program.Objects[id];var parent=o.Text["parent"];
        var pv=parent==""?(true,1.0):Visibility(parent);
        var result=(pv.Item1&&Property(id,"visible")>.5&&Time>=Property(id,"start")&&Time<Property(id,"end")&&
            !o.Numbers.Keys.Any(k=>Invalid.Contains(id+"."+k)),pv.Item2*Property(id,"alpha"));
        if(o.Kind=="projected"&&!_projected.ContainsKey(id))result=(false,result.Item2);
        if(o.Kind is "marker" or "tangent")
        {
            var graph=Visibility(o.Text["graph"]);result=(result.Item1&&graph.Visible,result.Item2*graph.Alpha);
        }
        _visibility[id]=result;return result;
    }
    public Matrix3x2 World2(string id)
    {
        if(_world.TryGetValue(id,out var cached))return cached;
        var o=Program.Objects[id];double P(string k)=>Property(id,k);
        var matrix=Matrix3x2.CreateScale((float)(P("scale")*P("sx")),(float)(P("scale")*P("sy")))*
            Matrix3x2.CreateRotation((float)(P("rotation")*Math.PI/180))*Matrix3x2.CreateTranslation((float)P("x"),(float)P("y"));
        if(o.Text["parent"]!="")matrix*=World2(o.Text["parent"]);
        if(o.Kind=="projected"&&_projected.TryGetValue(id,out var origin))matrix*=Matrix3x2.CreateTranslation(origin);
        _world[id]=matrix;return matrix;
    }
    public Vector2 WorldOrigin(string id)=>Vector2.Transform(Vector2.Zero,World2(id));
    public bool ScreenSpace(string id)
    {
        var o=Program.Objects[id];
        if(o.Kind is "marker" or "tangent")return ScreenSpace(o.Text["graph"]);
        if(o.Kind is "connection" or "route")return ScreenSpace(o.Text["from"]);
        if(o.Kind=="projected")return true;
        if(o.Text["parent"]!="")return ScreenSpace(o.Text["parent"]);
        return Property(id,"screen")>.5;
    }
    public Matrix3x2 Camera2()
    {
        var camera=Program.Objects.Values.FirstOrDefault(o=>o.Kind=="camera2"&&Visibility(o.Id).Visible);
        if(camera==null)return Matrix3x2.Identity;
        string id=camera.Id;float zoom=(float)Property(id,"zoom");
        return Matrix3x2.CreateTranslation(-(float)Property(id,"x"),-(float)Property(id,"y"))*
            Matrix3x2.CreateRotation(-(float)(Property(id,"rotation")*Math.PI/180))*
            Matrix3x2.CreateScale(zoom)*Matrix3x2.CreateTranslation(640,360);
    }
    public Vector2 Project2(string id,Vector2 world)=>ScreenSpace(id)?world:Vector2.Transform(world,Camera2());
    public (double XMin,double XMax,double YMin,double YMax,double Width,double Height) GraphBounds(string id)
    {
        double x0=Property(id,"x_min"),x1=Property(id,"x_max"),y0=Property(id,"y_min"),y1=Property(id,"y_max");
        double w=Property(id,"width")-64,h=Property(id,"height")-48;
        if(x0>=x1||y0>=y1||w<=0||h<=0)throw new ArithmeticException("Invalid animated graph range");
        if(Property(id,"equal_axes")>.5)
        {
            double units=Math.Max((x1-x0)/w,(y1-y0)/h),cx=(x1+x0)/2,cy=(y1+y0)/2;
            x0=cx-units*w/2;x1=cx+units*w/2;y0=cy-units*h/2;y1=cy+units*h/2;
        }
        return(x0,x1,y0,y1,w,h);
    }
    public Vector2 GraphLocal(string id,double x,double y)
    {
        var b=GraphBounds(id);
        double px=(x-b.XMin)/(b.XMax-b.XMin)*b.Width-b.Width/2,py=(b.YMax-y)/(b.YMax-b.YMin)*b.Height-b.Height/2;
        if(!double.IsFinite(px)||!double.IsFinite(py)||Math.Abs(px)>1e7||Math.Abs(py)>1e7)throw new ArithmeticException("Graph point outside coordinate budget");
        return new((float)px,(float)py);
    }
    public Vector2? GraphPoint(string id,double u)
    {
        try
        {
            var g=Program.Graphs[id];double Lookup(string k)=>k=="u"?u:Get(k);
            return GraphLocal(id,g.X.Evaluate(Lookup,_budget),g.Y.Evaluate(Lookup,_budget));
        }
        catch(Exception ex) when(ex is ArithmeticException or InvalidOperationException or ArgumentException)
        {Report(Program.Objects[id].Line,"Graph sample: "+ex.Message);return null;}
    }
    public Vector2? MarkerWorld(string id)
    {
        var graph=Program.Objects[id].Text["graph"];var point=GraphPoint(graph,Property(id,"parameter"));
        if(!point.HasValue)return null;
        var b=GraphBounds(graph);
        if(Math.Abs(point.Value.X)>b.Width/2+.01||Math.Abs(point.Value.Y)>b.Height/2+.01)return null;
        var world=Vector2.Transform(point.Value,World2(graph));
        return float.IsFinite(world.X)&&float.IsFinite(world.Y)&&Math.Abs(world.X)<1e7&&Math.Abs(world.Y)<1e7?world:null;
    }
    public (Vector2 A,Vector2 B)? TangentLocal(string id)
    {
        var o=Program.Objects[id];string g=o.Text["graph"];double u=Property(id,"parameter");
        var point=GraphPoint(g,u);if(!point.HasValue)return null;
        Vector2 direction;
        if(o.Text["mode"]=="secant")
        {
            var second=GraphPoint(g,Property(id,"parameter2"));if(!second.HasValue)return null;
            direction=second.Value-point.Value;
        }
        else
        {
            double h=Math.Max(1e-6,Math.Abs(Property(g,"u_max")-Property(g,"u_min"))*1e-5);
            var a=GraphPoint(g,u-h);var b=GraphPoint(g,u+h);if(!a.HasValue||!b.HasValue)return null;
            direction=b.Value-a.Value;
        }
        if(direction.LengthSquared()<1e-12f)return null;
        // A mathematical normal must account for unequal x/y pixel scales.
        if(o.Text["mode"]=="normal")
        {
            var bounds=GraphBounds(g);
            double sx=bounds.Width/(bounds.XMax-bounds.XMin),sy=bounds.Height/(bounds.YMax-bounds.YMin);
            direction=new Vector2((float)(-direction.Y/sy*sx),(float)(direction.X/sx*sy));
        }
        Vector2 delta=Vector2.Normalize(direction)*(float)Property(id,"length")/2;
        return(point.Value-delta,point.Value+delta);
    }
    public Vector2?[] GraphSamples(string id)
    {
        if(_graphs.TryGetValue(id,out var cached))return cached;
        int count=(int)Property(id,"samples");double start=Property(id,"u_min"),end=Property(id,"u_max");
        var samples=new Vector2?[count];
        if(!ReserveVisualSamples(id,count))return samples;
        if(start>=end){Report(Program.Objects[id].Line,"Invalid animated sampling domain");return samples;}
        for(int i=0;i<count;i++)samples[i]=GraphPoint(id,start+(end-start)*i/(count-1));
        _graphs[id]=samples;return samples;
    }
    public double[]? EvaluateParametric(string id,double u,double v=0,double index=0)
    {
        try
        {
            double Read(string key)=>key switch{"u"=>u,"v"=>v,"i"=>index,_=>Get(key)};
            var values=Program.Parametric[id].Select(e=>e.Evaluate(Read,_budget)).ToArray();
            if(values.Any(n=>Math.Abs(n)>100000))throw new ArithmeticException("Parametric sample exceeds coordinate budget");
            return values;
        }
        catch(Exception ex) when(ex is ArithmeticException or ArgumentException or InvalidOperationException)
        {Report(Program.Objects[id].Line,id+": "+ex.Message);return null;}
    }
    public Vector2?[] CurveSamples(string id)
    {
        int count=(int)Property(id,"samples");double start=Property(id,"u_min"),end=Property(id,"u_max");
        var result=new Vector2?[count];if(!ReserveVisualSamples(id,count))return result;if(start>=end){Report(Program.Objects[id].Line,"Invalid curve domain");return result;}
        for(int i=0;i<count;i++)
        {
            var p=EvaluateParametric(id,start+(end-start)*i/(count-1));
            if(p!=null)result[i]=new Vector2((float)p[0],(float)p[1]);
        }
        return result;
    }
    public ProceduralGeometry.MeshData? DeformedMesh(string id)
    {
        if(_deformed.TryGetValue(id,out var cached))return cached;
        var original=Program.Geometry[id];
        if(!Program.Deformations.TryGetValue(id,out var expressions))return original;
        try
        {
            var vertices=new Vector3[original.Vertices.Length];
            for(int i=0;i<vertices.Length;i++)
            {
                var p=original.Vertices[i];
                double Read(string key)=>key switch{"x"=>p.X,"y"=>p.Y,"z"=>p.Z,_=>Get(key)};
                double Eval(int axis)
                {
                    double n=expressions[axis].Evaluate(Read,_budget);
                    if(Math.Abs(n)>10000)throw new ArithmeticException("Deformed vertex exceeds coordinate budget");
                    return n;
                }
                vertices[i]=new((float)Eval(0),(float)Eval(1),(float)Eval(2));
            }
            return _deformed[id]=new(vertices,original.Triangles);
        }
        catch(Exception ex) when(ex is ArithmeticException or ArgumentException or InvalidOperationException)
        {Report(Program.Objects[id].Line,id+": "+ex.Message);return _deformed[id]=null;}
    }
    public Vector2[] ConnectionPath(string id)
    {
        var o=Program.Objects[id];Vector2 a=WorldOrigin(o.Text["from"]),b=WorldOrigin(o.Text["to"]);
        return o.Text["routing"] switch
        {
            "horizontal"=>new[]{a,new Vector2(b.X,a.Y),b},
            "vertical"=>new[]{a,new Vector2(a.X,b.Y),b},
            _=>new[]{a,b}
        };
    }
    public static double PolylineLength(Vector2[] points)
    {
        double length=0;for(int i=1;i<points.Length;i++)length+=Vector2.Distance(points[i-1],points[i]);return length;
    }
    public static Vector2 PointAlong(Vector2[] points,double phase)
    {
        double distance=PolylineLength(points)*(phase-Math.Floor(phase));
        for(int i=1;i<points.Length;i++)
        {
            double length=Vector2.Distance(points[i-1],points[i]);
            if(length>1e-8&&distance<=length)return Vector2.Lerp(points[i-1],points[i],(float)(distance/length));
            distance-=length;
        }
        return points[^1];
    }
    public NetworkResult? NetworkRoute(string id)
    {
        if(_routes.TryGetValue(id,out var cached))return cached;
        var query=Program.Objects[id];string from=query.Text["from"],to=query.Text["to"];
        if(!Visibility(from).Visible||!Visibility(to).Visible||ScreenSpace(from)!=ScreenSpace(to))return _routes[id]=null;
        var adjacency=new Dictionary<string,List<(string Target,RouteEdge Edge,double Weight)>>(StringComparer.Ordinal);
        void Add(string a,string b,RouteEdge edge,double weight)
        {
            if(!adjacency.TryGetValue(a,out var list))adjacency[a]=list=new();
            list.Add((b,edge,weight));
        }
        foreach(var o in Program.Objects.Values.Where(o=>o.Kind=="connection").OrderBy(o=>o.Id,StringComparer.Ordinal))
        {
            string a=o.Text["from"],b=o.Text["to"];
            if(!Visibility(o.Id).Visible||!Visibility(a).Visible||!Visibility(b).Visible||ScreenSpace(a)!=ScreenSpace(from)||ScreenSpace(b)!=ScreenSpace(from))continue;
            double weight=Property(o.Id,"weight");Add(a,b,new(o.Id,false),weight);
            if(Property(o.Id,"directed")<.5)Add(b,a,new(o.Id,true),weight);
        }
        var distance=new Dictionary<string,double>(StringComparer.Ordinal){{from,0}};
        var previous=new Dictionary<string,(string Parent,RouteEdge Edge)>(StringComparer.Ordinal);
        var queue=new PriorityQueue<string,(double Cost,int Sequence)>();int sequence=0;
        queue.Enqueue(from,(0,sequence++));
        while(queue.TryDequeue(out string? node,out var priority))
        {
            if(priority.Cost!=distance[node])continue;
            if(node==to)break;
            if(!adjacency.TryGetValue(node,out var links))continue;
            foreach(var link in links)
            {
                double cost=priority.Cost+link.Weight;
                if(distance.TryGetValue(link.Target,out double prior)&&prior<=cost)continue;
                distance[link.Target]=cost;previous[link.Target]=(node,link.Edge);
                queue.Enqueue(link.Target,(cost,sequence++));
            }
        }
        if(!distance.TryGetValue(to,out double total))return _routes[id]=null;
        var edges=new List<RouteEdge>();string current=to;double physical=0;
        while(current!=from)
        {
            var prev=previous[current];edges.Add(prev.Edge);physical+=PolylineLength(ConnectionPath(prev.Edge.Id));current=prev.Parent;
        }
        edges.Reverse();
        return _routes[id]=new(edges.ToArray(),total,physical);
    }
    public Vector2[] Path(string id)=>_paths[id].Points;
    public Vector2 PathPoint(string id,double fraction,bool closed)
    {
        var (pts,dist)=_paths[id];double total=dist[^1],closing=closed?Vector2.Distance(pts[^1],pts[0]):0;
        double f=closed?fraction-Math.Floor(fraction):Math.Clamp(fraction,0,1);
        double at=f*(total+closing);
        if(at>total&&closing>1e-9)return Vector2.Lerp(pts[^1],pts[0],(float)((at-total)/closing));
        if(total<1e-9)return pts[0];
        int index=Array.BinarySearch(dist,at);if(index>=0)return pts[index];
        index=Math.Clamp(~index,1,pts.Length-1);double span=dist[index]-dist[index-1];
        return Vector2.Lerp(pts[index-1],pts[index],span>1e-9?(float)((at-dist[index-1])/span):0);
    }
    public Vector2 Particle(string id,int index)
    {
        double count=Math.Max(1,(int)Property(id,"count"));
        // rate is a frequency parameter for this analytical phase model;
        // bind phase directly for integrated time-varying velocity.
        double phase=index/count+Property(id,"phase")+Time*Property(id,"rate");
        bool closed=Property(id,"closed")>.5;
        if(!closed)phase-=Math.Floor(phase);
        return PathPoint(id,phase,closed);
    }
}
